#!/usr/bin/env bun
/**
 * Post an OpenCodeReview result onto a Forgejo pull request.
 *
 * This is the CI-layer "glue" for Forgejo, mirroring upstream's
 * examples/gitlab_ci and examples/gerrit_ci: it keeps platform-specific
 * publishing out of the `ocr` binary and lives entirely in the pipeline. It
 * reads the JSON emitted by `ocr review --format json` and publishes it as a
 * single Forgejo pull request review:
 *
 *   - one inline review comment per finding that maps onto the diff,
 *   - optional fail-open category/severity routing (OCR_ROUTE_SEVERITY_BELOW,
 *     OCR_ROUTE_CATEGORIES) that moves matching findings into the summary,
 *   - the summary body collects findings with no line info, findings routed by
 *     policy, and findings whose inline post was rejected by Forgejo.
 *
 * Publishing is ONE call: POST /pulls/{index}/reviews with {event: "COMMENT",
 * body, comments[]}.
 *
 * It must stay one call. The pending flow (create PENDING -> add comments one
 * by one -> submit) looks appealing for per-comment error isolation, but each
 * of those writes a `type=22` review row into the PR timeline, so the create
 * and the submit render as TWO separate reviews on the PR — the first showing
 * "No description provided", because Forgejo rejects an empty PENDING body and
 * the placeholder we must send is an HTML comment that renders as nothing.
 * Confirmed in the DB: comments 1809 and 1812 both carried review_id 187.
 *
 * The isolation the pending flow bought is no longer needed anyway: Forgejo
 * does not reject bad anchors (see below), so there is no per-comment failure
 * to isolate — anchors are filtered client-side before we post.
 *
 * IMPORTANT — positions are validated here, not by Forgejo. Forgejo accepts a
 * comment on a line outside the diff, and even on a file the PR never touched,
 * with HTTP 200. It then marks the comment invalidated and it never appears in
 * the diff view. Verified against Forgejo 16.0.2: new_position 9999 and a
 * nonexistent path both returned 200. So a server-side error is NOT a usable
 * signal, and any finding whose anchor is not in the diff must be filtered out
 * *before* posting (see parseDiffPositions) or it silently disappears — the
 * exact failure mode fail-open exists to prevent.
 *
 * The transport-agnostic `publish()` is separated from the Forgejo REST
 * transport `makeRequester()`, so the full flow — routing, retry/backoff,
 * rate-limit handling, and inline->summary demotion — is unit-testable with no
 * network access and no wall-clock sleep cost. See post-review.test.ts.
 */

// --------------------------------------------------------------------------- //
// Types — mirror of upstream's jsonOutput (cmd/opencodereview/output.go)
// --------------------------------------------------------------------------- //

export interface OcrComment {
  path: string;
  content: string;
  suggestion_code?: string;
  existing_code?: string;
  start_line: number;
  end_line: number;
  thinking?: string;
  category?: string;
  severity?: string;
}

export interface OcrResult {
  status?: string;
  message?: string;
  comments?: OcrComment[];
  llm?: { provider?: string; model?: string };
  summary?: {
    files_reviewed?: number;
    comments?: number;
    total_tokens?: number;
    input_tokens?: number;
    output_tokens?: number;
    cache_read_tokens?: number;
    cache_write_tokens?: number;
    elapsed?: string;
    budget_exceeded?: boolean;
  };
}

/** Minimal transport contract, so tests can drive publish() without a network. */
export type Requester = (
  method: "GET" | "POST",
  path: string,
  body?: unknown,
) => Promise<{ status: number; data: any }>;

export type Logger = (msg: string) => void;

// --------------------------------------------------------------------------- //
// Routing policy (fail-open) — never drops a finding, only relocates it
// --------------------------------------------------------------------------- //

/** Enumerations from the LLM output schema (internal/config/toolsconfig/tools.json). */
export const CATEGORIES = [
  "bug",
  "security",
  "performance",
  "maintainability",
  "test",
  "style",
  "documentation",
  "other",
] as const;

export const SEVERITIES = ["critical", "high", "medium", "low"] as const;

const SEVERITY_RANK: Record<string, number> = Object.fromEntries(
  SEVERITIES.map((s, i) => [s, SEVERITIES.length - i]),
);

export const NO_LINE_REASON = "No line information provided";

/** Marker embedded in the summary so a re-run can detect a prior review. */
export const REVIEW_MARKER = "<!-- open-code-review -->";

/**
 * Per-model marker, so two models reviewing the same PR do not mistake each
 * other's review for their own.
 *
 * Without this the second model to run sees the first one's marker, concludes
 * the PR is already reviewed, and silently skips — you would get one review and
 * no indication the other model never ran.
 *
 * Note the variants are deliberately NOT substrings of each other: matching
 * `model="a"` must not match `model="ab"`, and the bare marker (pre-multi-model
 * reviews) is its own distinct case.
 */
export function markerFor(model?: string | null): string {
  const slug = (model ?? "").trim();
  return slug ? `<!-- open-code-review model="${slug}" -->` : REVIEW_MARKER;
}

export interface Policy {
  routeBySeverity: boolean;
  severityRank: number;
  routeByCategory: boolean;
  categories: Set<string>;
}

export const NO_ROUTING: Policy = {
  routeBySeverity: false,
  severityRank: -1,
  routeByCategory: false,
  categories: new Set(),
};

/** Strip C0/C1 control characters from a metadata value. */
export function sanitizeMetadata(value: unknown): string {
  const text = value === null || value === undefined ? "" : String(value);
  return [...text]
    .filter((ch) => !(ch <= "\x1f" || (ch >= "\x7f" && ch <= "\x9f")))
    .join("");
}

/** Build the `[category · severity]` badge prefix for a finding. */
export function buildBadge(comment: Partial<OcrComment> | null | undefined): string {
  const category = sanitizeMetadata(comment?.category);
  const severity = sanitizeMetadata(comment?.severity);
  if (category && severity) return `[${category} · ${severity}]`;
  if (category) return `[${category}]`;
  if (severity) return `[${severity}]`;
  return "";
}

/**
 * Parse the fail-open publication policy from raw opt-in inputs.
 * Unknown or empty values disable that half of the policy rather than erroring.
 */
export function buildPolicy(
  severityThreshold?: string | null,
  categories?: string | null,
): Policy {
  let routeBySeverity = false;
  let severityRank = -1;
  if (severityThreshold !== null && severityThreshold !== undefined) {
    const norm = String(severityThreshold).trim().toLowerCase();
    if (norm in SEVERITY_RANK) {
      routeBySeverity = true;
      severityRank = SEVERITY_RANK[norm]!;
    }
  }

  let routeByCategory = false;
  const categorySet = new Set<string>();
  if (categories !== null && categories !== undefined) {
    for (const raw of String(categories).split(",")) {
      const token = raw.trim().toLowerCase();
      if (token && (CATEGORIES as readonly string[]).includes(token)) {
        categorySet.add(token);
      }
    }
    if (categorySet.size > 0) routeByCategory = true;
  }

  if (!routeBySeverity && !routeByCategory) return NO_ROUTING;
  return { routeBySeverity, severityRank, routeByCategory, categories: categorySet };
}

/** Decide whether a finding routes to the summary instead of inline. */
export function routeComment(
  comment: OcrComment,
  policy: Policy,
): { routed: boolean; reason: string } {
  if (policy.routeByCategory) {
    const category = sanitizeMetadata(comment.category).toLowerCase();
    if (category && policy.categories.has(category)) {
      return { routed: true, reason: `Category '${category}' routed to summary by policy` };
    }
  }
  if (policy.routeBySeverity) {
    const severity = sanitizeMetadata(comment.severity).toLowerCase();
    const rank = SEVERITY_RANK[severity];
    if (rank !== undefined && rank <= policy.severityRank) {
      return { routed: true, reason: `Severity '${severity}' at or below threshold` };
    }
  }
  return { routed: false, reason: "" };
}

// --------------------------------------------------------------------------- //
// Rendering
// --------------------------------------------------------------------------- //

/**
 * Render one finding as Forgejo markdown.
 *
 * When the LLM proposes replacement code we emit a ```suggestion block, which
 * Forgejo renders as an applyable suggestion in the PR diff view.
 */
export function renderCommentBody(comment: OcrComment): string {
  const badge = buildBadge(comment);
  const parts: string[] = [];
  parts.push(badge ? `**${badge}** ${comment.content}` : comment.content);

  if (comment.suggestion_code) {
    parts.push("", "```suggestion", comment.suggestion_code.replace(/\n$/, ""), "```");
  }
  return parts.join("\n");
}

/** Render a finding as a bullet for the summary body (used when not inline). */
export function renderSummaryItem(comment: OcrComment, reason: string): string {
  const badge = buildBadge(comment);
  const loc = comment.path
    ? `\`${comment.path}\`` +
      (comment.start_line ? `:${comment.start_line}` : "")
    : "_(no file)_";
  const head = badge ? `**${badge}** ${loc}` : loc;
  return `- ${head} — ${comment.content}\n  _(${reason})_`;
}

export interface SummaryCounts {
  total: number;
  inline: number;
  noLine: number;
  routed: number;
  failed: number;
}

/** Build the review summary body, including the idempotency marker. */
export function renderSummary(
  counts: SummaryCounts,
  sections: { title: string; items: string[] }[],
  result: OcrResult,
): string {
  const model = result.llm?.model;
  // Per-model marker and heading: with two models reviewing the same PR, the
  // reader needs to know which one is speaking, and the next run of THIS model
  // needs to recognise its own prior review rather than the other's.
  const lines: string[] = [markerFor(model), ""];
  const label = model ? ` (\`${model}\`)` : "";

  if (counts.total === 0) {
    lines.push(
      `### OpenCodeReview`,
      "",
      result.message || "No comments generated. Looks good to me.",
    );
  } else {
    lines.push(
      `### OpenCodeReview${label} — ${counts.total} finding${counts.total === 1 ? "" : "s"}`,
    );
    lines.push("");
    lines.push(
      `${counts.inline} posted inline` +
        (counts.noLine ? `, ${counts.noLine} without line info` : "") +
        (counts.routed ? `, ${counts.routed} routed by policy` : "") +
        (counts.failed ? `, ${counts.failed} could not be posted inline` : "") +
        ".",
    );
    for (const section of sections) {
      if (section.items.length === 0) continue;
      lines.push("", `#### ${section.title}`, "", ...section.items);
    }
  }

  const meta: string[] = [];
  if (model) meta.push(`model \`${model}\``);
  if (result.summary?.files_reviewed !== undefined) {
    meta.push(`${result.summary.files_reviewed} file(s) reviewed`);
  }
  // Report the in/out split and cache reads, not just the total. Output tokens
  // (which include reasoning) are priced 6-10x input, and a cache read is ~10x
  // cheaper than fresh input — so the total alone says nothing about what a
  // review cost. The cached share is also the number that decides whether an
  // incremental re-review would save anything over what caching already does.
  const {
    total_tokens: total,
    input_tokens: input,
    output_tokens: output,
    cache_read_tokens: cached,
  } = result.summary ?? {};
  if (total) {
    const n = (v: number) => v.toLocaleString("en-US");
    if (input !== undefined && output !== undefined) {
      const parts = [`${n(input)} in`, `${n(output)} out`];
      if (cached) parts.push(`${n(cached)} cached — ${Math.round((cached / input) * 100)}% of input`);
      meta.push(`${n(total)} tokens (${parts.join(" / ")})`);
    } else {
      meta.push(`${n(total)} tokens`);
    }
  }
  if (result.summary?.elapsed) meta.push(result.summary.elapsed);
  if (meta.length) lines.push("", "---", "", `<sub>${meta.join(" · ")}</sub>`);

  if (result.summary?.budget_exceeded) {
    lines.push(
      "",
      "> ⚠️ The token budget was exhausted before every file was reviewed — this review is incomplete.",
    );
  }

  return lines.join("\n");
}

// --------------------------------------------------------------------------- //
// Diff position map — which (file, new-file line) pairs Forgejo will render
// --------------------------------------------------------------------------- //

/** Line numbers in the new file that a hunk covers, keyed by path. */
export type DiffPositions = Map<string, Set<number>>;

/**
 * Parse a unified diff into the set of new-file line numbers per path.
 *
 * Only lines inside a hunk's new-side range are commentable in Forgejo's diff
 * view; anything else produces an invalidated (invisible) comment. Generate the
 * input with a non-zero context (`git diff -U3`) so context lines — which are
 * visible and commentable — are included too.
 *
 * Renames are handled via the `+++ b/<path>` header, which always names the new
 * path. Deleted files (`+++ /dev/null`) contribute nothing, since there is no
 * new-side line to anchor to.
 */
export function parseDiffPositions(diff: string): DiffPositions {
  const positions: DiffPositions = new Map();
  let path: string | null = null;

  for (const line of diff.split("\n")) {
    if (line.startsWith("+++ ")) {
      const target = line.slice(4).trim();
      if (target === "/dev/null") {
        path = null;
      } else {
        // Strip the "b/" prefix git adds, but tolerate its absence.
        path = target.startsWith("b/") ? target.slice(2) : target;
        if (!positions.has(path)) positions.set(path, new Set());
      }
      continue;
    }

    if (line.startsWith("@@") && path) {
      // @@ -oldStart,oldCount +newStart,newCount @@ optional heading
      const match = /^@@ -\d+(?:,\d+)? \+(\d+)(?:,(\d+))? @@/.exec(line);
      if (!match) continue;
      const start = Number(match[1]);
      const count = match[2] === undefined ? 1 : Number(match[2]);
      const set = positions.get(path)!;
      for (let n = start; n < start + count; n += 1) set.add(n);
    }
  }

  return positions;
}

/** Whether a finding's anchor line will actually render in the diff view. */
export function isPositionVisible(
  positions: DiffPositions | undefined,
  path: string,
  line: number,
): boolean {
  if (!positions) return true; // no map supplied -> caller opted out of checking
  return positions.get(path)?.has(line) ?? false;
}

// --------------------------------------------------------------------------- //
// Publication — transport-agnostic, driven by an injectable requester
// --------------------------------------------------------------------------- //

export interface PublishOptions {
  result: OcrResult;
  request: Requester;
  owner: string;
  repo: string;
  index: string | number;
  commitId?: string;
  policy?: Policy;
  log?: Logger;
  /**
   * Commentable positions from the PR diff. Findings anchored outside this map
   * are demoted to the summary. Omit only to deliberately skip the check —
   * Forgejo will not catch a bad anchor for you.
   */
  positions?: DiffPositions;
}

export interface PublishOutcome extends SummaryCounts {
  reviewId?: number;
  submitted: boolean;
}

export const OUT_OF_DIFF_REASON = "Anchor line is not part of this diff";

/**
 * Publish an OCR result onto a Forgejo PR.
 *
 * Fail-open by construction: any finding that cannot be posted inline is moved
 * into the summary body, and the pending review is always submitted (even when
 * every inline post failed) so the bot never leaves a dangling pending review
 * on the PR.
 */
export async function publish(opts: PublishOptions): Promise<PublishOutcome> {
  const { result, request, owner, repo, index, commitId } = opts;
  const policy = opts.policy ?? NO_ROUTING;
  const log: Logger = opts.log ?? (() => {});

  const comments = result.comments ?? [];
  const base = `/repos/${owner}/${repo}/pulls/${index}/reviews`;

  const noLine: string[] = [];
  const routed: string[] = [];
  const failed: string[] = [];
  const inlineComments: Record<string, unknown>[] = [];

  // 1. Partition every finding up front. Nothing is posted in this loop — the
  //    whole review goes out in one request below, so the PR gets exactly one
  //    timeline entry.
  for (const comment of comments) {
    if (!comment.path || !comment.start_line) {
      noLine.push(renderSummaryItem(comment, NO_LINE_REASON));
      continue;
    }

    const route = routeComment(comment, policy);
    if (route.routed) {
      routed.push(renderSummaryItem(comment, route.reason));
      continue;
    }

    // OCR reports lines in the NEW file. Forgejo anchors on new_position, with
    // extra_lines_count extending the anchor downward (0 = single line).
    const startLine = comment.start_line;
    const endLine = Math.max(comment.end_line || startLine, startLine);

    // Forgejo would accept a bad anchor with a 200 and then hide the comment,
    // losing the finding entirely — so the check has to happen here.
    if (!isPositionVisible(opts.positions, comment.path, startLine)) {
      log(`  ${comment.path}:${startLine} is outside the diff — moving to summary`);
      failed.push(renderSummaryItem(comment, OUT_OF_DIFF_REASON));
      continue;
    }

    inlineComments.push({
      path: comment.path,
      body: renderCommentBody(comment),
      new_position: startLine,
      extra_lines_count: endLine - startLine,
    });
  }

  const counts: SummaryCounts = {
    total: comments.length,
    inline: inlineComments.length,
    noLine: noLine.length,
    routed: routed.length,
    failed: failed.length,
  };

  const body = renderSummary(
    counts,
    [
      { title: "Findings without line information", items: noLine },
      { title: "Routed to summary by policy", items: routed },
      { title: "Could not be posted inline", items: failed },
    ],
    result,
  );

  // 2. One request: body and every inline comment together. Splitting this into
  //    create-then-submit is what produced two review entries per run.
  const posted = await request("POST", base, {
    event: "COMMENT",
    body,
    ...(commitId ? { commit_id: commitId } : {}),
    ...(inlineComments.length > 0 ? { comments: inlineComments } : {}),
  });
  if (posted.status >= 300) {
    throw new Error(
      `failed to post review (HTTP ${posted.status}): ${JSON.stringify(posted.data)}`,
    );
  }

  const reviewId = posted.data?.id as number | undefined;
  log(
    `Posted review ${reviewId ?? "?"} on ${owner}/${repo}#${index}: ` +
      `${counts.inline}/${counts.total} inline, ${counts.noLine} without line info, ` +
      `${counts.routed} routed, ${counts.failed} outside the diff.`,
  );

  return { ...counts, reviewId, submitted: true };
}

/**
 * Report whether this PR already carries a review from `botLogin` bearing our
 * marker. Used to skip re-review on every push without burning LLM tokens.
 */
export async function hasExistingReview(
  request: Requester,
  owner: string,
  repo: string,
  index: string | number,
  botLogin: string,
  marker: string = REVIEW_MARKER,
): Promise<boolean> {
  const res = await request(
    "GET",
    `/repos/${owner}/${repo}/pulls/${index}/reviews?limit=100`,
  );
  if (res.status >= 300 || !Array.isArray(res.data)) return false;
  return res.data.some(
    (review: any) =>
      review?.user?.login === botLogin &&
      typeof review?.body === "string" &&
      review.body.includes(marker),
  );
}

// --------------------------------------------------------------------------- //
// Forgejo REST transport — retry, backoff, rate-limit handling
// --------------------------------------------------------------------------- //

export interface RequesterOptions {
  baseUrl: string;
  token: string;
  maxRetries?: number;
  baseDelayMs?: number;
  maxDelayMs?: number;
  /** Injectable so tests run without wall-clock cost. */
  sleep?: (ms: number) => Promise<void>;
  fetchImpl?: typeof fetch;
  log?: Logger;
}

const defaultSleep = (ms: number) => new Promise<void>((r) => setTimeout(r, ms));

/** Build a Requester that speaks to a Forgejo instance's /api/v1. */
export function makeRequester(opts: RequesterOptions): Requester {
  const {
    baseUrl,
    token,
    maxRetries = 3,
    baseDelayMs = 1000,
    maxDelayMs = 30000,
    sleep = defaultSleep,
    fetchImpl = fetch,
    log = () => {},
  } = opts;

  const root = baseUrl.replace(/\/+$/, "");

  return async function request(method, path, body) {
    let attempt = 0;
    // Retries cover transport errors, 429, and 5xx. 4xx other than 429 is a
    // decision by the server — retrying it just burns time.
    for (;;) {
      let status = 0;
      let data: any = null;
      let retryAfterMs: number | null = null;

      try {
        const res = await fetchImpl(`${root}${path}`, {
          method,
          headers: {
            Authorization: `token ${token}`,
            "Content-Type": "application/json",
            Accept: "application/json",
          },
          ...(body === undefined ? {} : { body: JSON.stringify(body) }),
        });
        status = res.status;
        const text = await res.text();
        try {
          data = text ? JSON.parse(text) : null;
        } catch {
          data = text;
        }
        const retryAfter = res.headers.get("retry-after");
        if (retryAfter) {
          const secs = Number(retryAfter);
          if (Number.isFinite(secs)) retryAfterMs = secs * 1000;
        }
      } catch (err) {
        status = 0;
        data = { message: String(err) };
      }

      const retryable = status === 0 || status === 429 || status >= 500;
      if (!retryable || attempt >= maxRetries) {
        return { status, data };
      }

      // Exponential backoff with jitter, capped, honouring Retry-After.
      const backoff = Math.min(baseDelayMs * 2 ** attempt, maxDelayMs);
      const jitter = Math.floor(Math.random() * (baseDelayMs / 2));
      const delay = Math.min(retryAfterMs ?? backoff + jitter, maxDelayMs);
      attempt += 1;
      log(`  ${method} ${path} -> ${status}; retry ${attempt}/${maxRetries} in ${delay}ms`);
      await sleep(delay);
    }
  };
}

// --------------------------------------------------------------------------- //
// CLI entrypoint
// --------------------------------------------------------------------------- //

function requireEnv(name: string): string {
  const value = process.env[name];
  if (!value) {
    console.error(`ERROR: ${name} is required but not set.`);
    process.exit(1);
  }
  return value;
}

export async function main(argv: string[]): Promise<number> {
  const resultPath = argv[0];
  if (!resultPath) {
    console.error("usage: post-review.ts <ocr-result.json>");
    return 2;
  }

  const log: Logger = (msg) => console.error(msg);

  const apiUrl = requireEnv("FORGEJO_API_URL"); // e.g. http://forgejo:3000/api/v1
  const token = requireEnv("FORGEJO_TOKEN");
  const owner = requireEnv("OCR_REPO_OWNER");
  const repo = requireEnv("OCR_REPO_NAME");
  const index = requireEnv("OCR_PR_INDEX");
  const commitId = process.env.OCR_HEAD_SHA || undefined;

  let result: OcrResult;
  try {
    result = JSON.parse(await Bun.file(resultPath).text());
  } catch (err) {
    console.error(`ERROR: could not read OCR result from ${resultPath}: ${err}`);
    return 1;
  }

  const policy = buildPolicy(
    process.env.OCR_ROUTE_SEVERITY_BELOW,
    process.env.OCR_ROUTE_CATEGORIES,
  );

  // Without a diff, every anchor is trusted — and Forgejo silently swallows bad
  // ones. Pass OCR_DIFF_FILE (git diff -U3 of the reviewed range) to check.
  let positions: DiffPositions | undefined;
  const diffFile = process.env.OCR_DIFF_FILE;
  if (diffFile) {
    positions = parseDiffPositions(await Bun.file(diffFile).text());
  } else {
    log("WARNING: OCR_DIFF_FILE not set — anchors are unchecked and bad ones will be dropped by Forgejo.");
  }

  const request = makeRequester({
    baseUrl: apiUrl,
    token,
    maxRetries: Number(process.env.OCR_MAX_RETRIES ?? 3),
    baseDelayMs: Number(process.env.OCR_RETRY_BASE_DELAY ?? 1000),
    maxDelayMs: Number(process.env.OCR_MAX_RETRY_DELAY ?? 30000),
    log,
  });

  try {
    const outcome = await publish({
      result,
      request,
      owner,
      repo,
      index,
      commitId,
      policy,
      positions,
      log,
    });
    // Posting is advisory: a review that published is a success even when some
    // findings had to be demoted to the summary.
    return outcome.submitted ? 0 : 1;
  } catch (err) {
    console.error(`ERROR: ${err instanceof Error ? err.message : String(err)}`);
    return 1;
  }
}

if (import.meta.main) {
  process.exit(await main(Bun.argv.slice(2)));
}
