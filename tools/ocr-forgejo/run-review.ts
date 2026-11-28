#!/usr/bin/env bun
/**
 * Drive an OpenCodeReview run against a Forgejo pull request.
 *
 * This is the single entrypoint a consumer workflow calls. It resolves the PR
 * context from the Actions event payload, runs `ocr review` over the PR's diff,
 * and hands the result to post-review.ts for publishing.
 *
 * Keeping the driver here — rather than spread across YAML — means the context
 * resolution is unit-tested (see run-review.test.ts) and a consumer workflow
 * stays about ten lines regardless of how the triggering event is shaped.
 *
 * Required environment (all supplied by Forgejo Actions except the two secrets):
 *   GITHUB_EVENT_NAME, GITHUB_EVENT_PATH, GITHUB_REPOSITORY, GITHUB_API_URL
 *   FORGEJO_TOKEN       PAT of the review bot (org secret)
 *   OCR_LLM_TOKEN       LLM API key (org secret)
 *   OCR_LLM_MODEL       model id, e.g. claude-opus-5
 *
 * Optional:
 *   OCR_LLM_URL, OCR_USE_ANTHROPIC, OCR_BOT_LOGIN, OCR_SKIP_IF_REVIEWED,
 *   OCR_ROUTE_SEVERITY_BELOW, OCR_ROUTE_CATEGORIES, OCR_CONCURRENCY,
 *   OCR_EXTRA_ARGS
 */

import {
  buildPolicy,
  hasExistingReview,
  makeRequester,
  markerFor,
  parseDiffPositions,
  publish,
  type DiffPositions,
  type Logger,
  type OcrResult,
  type Requester,
} from "./post-review";

export interface PrContext {
  owner: string;
  repo: string;
  index: number;
  baseRef: string;
  headSha: string;
  title: string;
}

const log: Logger = (msg) => console.error(msg);

/** Split "owner/repo" as provided by GITHUB_REPOSITORY. */
export function splitRepository(repository: string): { owner: string; repo: string } {
  const [owner, repo] = repository.split("/");
  if (!owner || !repo) throw new Error(`malformed GITHUB_REPOSITORY: ${repository}`);
  return { owner, repo };
}

/**
 * Resolve the PR context directly from the event payload where possible.
 *
 * `pull_request` events carry everything we need. `issue_comment` events carry
 * only the issue number, so they return null here and the caller fills in the
 * rest from the API — that keeps the network call out of the pure function.
 */
export function resolvePrContextFromEvent(
  eventName: string,
  event: any,
  repository: string,
): PrContext | { needsLookup: number } | null {
  const { owner, repo } = splitRepository(repository);

  if (eventName === "pull_request" || eventName === "pull_request_target") {
    const pr = event?.pull_request;
    if (!pr?.number || !pr?.base?.ref || !pr?.head?.sha) return null;
    return {
      owner,
      repo,
      index: pr.number,
      baseRef: pr.base.ref,
      headSha: pr.head.sha,
      title: pr.title ?? "",
    };
  }

  if (eventName === "issue_comment") {
    // Only comments on pull requests are actionable; plain issues are not.
    if (!event?.issue?.pull_request) return null;
    const index = event.issue.number;
    if (!index) return null;
    return { needsLookup: index };
  }

  return null;
}

/** Decide whether a comment body is an explicit review request. */
export function isReviewCommand(body: string | undefined | null): boolean {
  if (!body) return false;
  const first = body.trim().split(/\s+/)[0]?.toLowerCase() ?? "";
  return first === "/ocr" || first === "/open-code-review" || first === "@ocr";
}

/** Fill in base/head for a comment-triggered run by asking the API. */
export async function lookupPr(
  request: Requester,
  owner: string,
  repo: string,
  index: number,
): Promise<PrContext> {
  const res = await request("GET", `/repos/${owner}/${repo}/pulls/${index}`);
  if (res.status >= 300 || !res.data) {
    throw new Error(`could not load ${owner}/${repo}#${index} (HTTP ${res.status})`);
  }
  return {
    owner,
    repo,
    index,
    baseRef: res.data.base?.ref,
    headSha: res.data.head?.sha,
    title: res.data.title ?? "",
  };
}

/** Build the `ocr review` argument vector for a PR. */
export function buildOcrArgs(ctx: PrContext, env: Record<string, string | undefined>): string[] {
  const args = [
    "review",
    "--from",
    `origin/${ctx.baseRef}`,
    "--to",
    ctx.headSha,
    "--format",
    "json",
    "--audience",
    "agent",
  ];
  if (ctx.title) args.push("--background", ctx.title);
  if (env.OCR_CONCURRENCY) args.push("--concurrency", env.OCR_CONCURRENCY);
  if (env.OCR_EXTRA_ARGS) args.push(...env.OCR_EXTRA_ARGS.split(/\s+/).filter(Boolean));
  return args;
}

async function run(cmd: string[], opts: { cwd?: string } = {}): Promise<{ code: number; stdout: string }> {
  const proc = Bun.spawn(cmd, {
    cwd: opts.cwd,
    stdout: "pipe",
    stderr: "inherit",
    env: process.env as Record<string, string>,
  });
  const stdout = await new Response(proc.stdout).text();
  const code = await proc.exited;
  return { code, stdout };
}

/**
 * Stable session key for one PR: `<owner>-<repo>-pr-<n>`, lowercased and
 * reduced to characters a URL and a dashboard label both tolerate.
 *
 * Scoped by repo because PR numbers collide across them — `PR-156` exists in
 * several Evobug repos at once, and by model, so two models reviewing one PR
 * are costed separately rather than pooled into one indistinguishable session.
 * Re-reviews by the same model deliberately share a session, so the dashboard
 * shows that model's full history for the PR in one place.
 */
export function sessionIdFor(ctx: PrContext, model?: string | null): string {
  const suffix = model ? `-${model}` : "";
  return `${ctx.owner}-${ctx.repo}-pr-${ctx.index}${suffix}`
    .toLowerCase()
    .replace(/[^a-z0-9._-]+/g, "-")
    .replace(/-{2,}/g, "-")
    .replace(/^-+|-+$/g, "");
}

/**
 * Assemble `llm.extra_body`, adding OpenRouter's `session_id` when applicable.
 *
 * One review is dozens of per-file completions; without a session they arrive
 * on the OpenRouter dashboard as unattributable noise. `session_id` groups them
 * so a review can be costed and debugged as a unit.
 *
 * Only injected when the endpoint is OpenRouter: `extra_body` keys are merged
 * as *top-level* request fields, and the Anthropic API rejects unknown ones —
 * so adding this unconditionally would 400 every Anthropic-direct run. Set
 * OCR_SESSION_ID to override the value, or to the empty string to opt out.
 */
export function buildExtraBody(
  env: Record<string, string | undefined>,
  ctx: PrContext,
): string | undefined {
  let extra: Record<string, unknown> = {};
  if (env.OCR_LLM_EXTRA_BODY) {
    try {
      extra = JSON.parse(env.OCR_LLM_EXTRA_BODY);
    } catch {
      throw new Error("OCR_LLM_EXTRA_BODY must be valid JSON");
    }
    if (extra === null || typeof extra !== "object" || Array.isArray(extra)) {
      throw new Error("OCR_LLM_EXTRA_BODY must be a JSON object");
    }
  }

  const explicit = env.OCR_SESSION_ID;
  const isOpenRouter = /(^|\/\/|\.)openrouter\.ai(\/|$|:)/i.test(env.OCR_LLM_URL ?? "");
  const wanted =
    explicit !== undefined ? explicit : isOpenRouter ? sessionIdFor(ctx, env.OCR_LLM_MODEL) : "";
  // An explicit value in OCR_LLM_EXTRA_BODY always wins over the derived one.
  if (wanted && extra.session_id === undefined) extra.session_id = wanted;

  return Object.keys(extra).length > 0 ? JSON.stringify(extra) : undefined;
}

/**
 * Point ocr at the configured LLM. Mirrors the upstream CI examples.
 *
 * ocr reads OCR_LLM_URL / _TOKEN / _MODEL / _PROTOCOL / _EXTRA_HEADERS and
 * OCR_USE_ANTHROPIC from the environment itself; writing them to the config
 * file too is harmless and keeps `ocr config get` honest when debugging a job.
 * `llm.extra_body` is the exception — it has no env var upstream, so a
 * provider that needs body-level options can only be configured here.
 */
async function configureOcr(ctx: PrContext): Promise<void> {
  const model = process.env.OCR_LLM_MODEL;
  const token = process.env.OCR_LLM_TOKEN;
  if (!model) throw new Error("OCR_LLM_MODEL is required");
  if (!token) throw new Error("OCR_LLM_TOKEN is required");

  // ocr v1.14+ resolves endpoints via `provider` + `custom_providers.<name>`
  // (protocol-scoped). The legacy flat `llm.url` is interpreted as an
  // Anthropic endpoint and gets `/v1/messages` appended — a 404 on any
  // OpenAI-compatible gateway. Write the provider-scoped config instead.
  const provider = "job-gateway";
  const settings: [string, string][] = [
    ["provider", provider],
    ["model", model],
    [`providers.${provider}.api_key`, token],
  ];
  if (process.env.OCR_LLM_URL) settings.push([`providers.${provider}.url`, process.env.OCR_LLM_URL]);
  const protocol = process.env.OCR_LLM_PROTOCOL
    || (process.env.OCR_USE_ANTHROPIC === "false" ? "openai" : "anthropic");
  settings.push([`providers.${provider}.protocol`, protocol]);

  // Vendor-specific request-body fields — provider routing, reasoning effort,
  // and the OpenRouter session id that ties one review's many calls together.
  const extraBody = buildExtraBody(process.env as Record<string, string | undefined>, ctx);
  if (extraBody) settings.push(["llm.extra_body", extraBody]);

  for (const [key, value] of settings) {
    const { code } = await run(["ocr", "config", "set", key, value]);
    if (code !== 0) throw new Error(`ocr config set ${key} failed`);
  }
}

export async function main(): Promise<number> {
  const eventName = process.env.GITHUB_EVENT_NAME ?? "";
  const eventPath = process.env.GITHUB_EVENT_PATH ?? "";
  const repository = process.env.GITHUB_REPOSITORY ?? "";
  const apiUrl = process.env.FORGEJO_API_URL || `${process.env.GITHUB_API_URL ?? ""}`;
  const token = process.env.FORGEJO_TOKEN ?? "";

  if (!eventPath || !repository || !apiUrl || !token) {
    log("ERROR: GITHUB_EVENT_PATH, GITHUB_REPOSITORY, an API URL and FORGEJO_TOKEN are all required.");
    return 1;
  }

  const event = JSON.parse(await Bun.file(eventPath).text());

  // An explicit /ocr comment is the only actionable comment shape.
  if (eventName === "issue_comment" && !isReviewCommand(event?.comment?.body)) {
    log("Comment is not a review command; nothing to do.");
    return 0;
  }

  const request = makeRequester({ baseUrl: apiUrl, token, log });

  const resolved = resolvePrContextFromEvent(eventName, event, repository);
  if (!resolved) {
    log(`Event ${eventName} does not describe a reviewable pull request; nothing to do.`);
    return 0;
  }

  const { owner, repo } = splitRepository(repository);
  const ctx =
    "needsLookup" in resolved ? await lookupPr(request, owner, repo, resolved.needsLookup) : resolved;

  if (!ctx.baseRef || !ctx.headSha) {
    log(`ERROR: incomplete PR context for ${owner}/${repo}#${ctx.index}.`);
    return 1;
  }
  log(`Reviewing ${owner}/${repo}#${ctx.index} (${ctx.baseRef}...${ctx.headSha.slice(0, 12)}).`);

  // Skip re-review on pushes unless explicitly asked again by comment. This is
  // the difference between one LLM bill per PR and one per push.
  const botLogin = process.env.OCR_BOT_LOGIN || "ocr-bot";
  const skipIfReviewed = (process.env.OCR_SKIP_IF_REVIEWED ?? "true") === "true";
  if (skipIfReviewed && eventName !== "issue_comment") {
    const marker = markerFor(process.env.OCR_LLM_MODEL);
    if (await hasExistingReview(request, owner, repo, ctx.index, botLogin, marker)) {
      log(`${botLogin} has already reviewed this PR with ${process.env.OCR_LLM_MODEL} — skipping to save tokens.`);
      log("Comment /ocr on the PR to request a fresh review.");
      return 0;
    }
  }

  // ocr diffs against origin/<base>; a shallow or partial clone breaks merge-base.
  const fetched = await run(["git", "fetch", "--no-tags", "origin", `+${ctx.baseRef}:refs/remotes/origin/${ctx.baseRef}`]);
  if (fetched.code !== 0) {
    log(`ERROR: could not fetch base branch ${ctx.baseRef}. Is fetch-depth: 0 set on checkout?`);
    return 1;
  }

  await configureOcr(ctx);

  const args = buildOcrArgs(ctx, process.env as Record<string, string | undefined>);
  log(`Running: ocr ${args.join(" ")}`);
  const review = await run(["ocr", ...args]);

  let result: OcrResult;
  try {
    result = JSON.parse(review.stdout);
  } catch {
    log(`ERROR: ocr produced no parseable JSON (exit ${review.code}).`);
    return 1;
  }
  // ocr exits non-zero only on a run-level failure; partial coverage still
  // publishes, so a usable manifest is worth posting even on a bad exit code.
  if (review.code !== 0 && !result.comments) {
    log(`ERROR: ocr review failed (exit ${review.code}).`);
    return 1;
  }

  const policy = buildPolicy(
    process.env.OCR_ROUTE_SEVERITY_BELOW,
    process.env.OCR_ROUTE_CATEGORIES,
  );

  // Anchors must be checked against the real diff before posting: Forgejo
  // accepts an out-of-diff anchor with a 200 and then hides the comment.
  let positions: DiffPositions | undefined;
  const diff = await run([
    "git",
    "diff",
    "-U3",
    "--no-color",
    `origin/${ctx.baseRef}...${ctx.headSha}`,
  ]);
  if (diff.code === 0) {
    positions = parseDiffPositions(diff.stdout);
    const lines = [...positions.values()].reduce((n, set) => n + set.size, 0);
    log(`Diff covers ${positions.size} file(s), ${lines} commentable line(s).`);
  } else {
    log("WARNING: could not compute the diff — anchors will not be validated.");
  }

  try {
    await publish({
      result,
      request,
      owner,
      repo,
      index: ctx.index,
      commitId: ctx.headSha,
      policy,
      positions,
      log,
    });
    return 0;
  } catch (err) {
    log(`ERROR: ${err instanceof Error ? err.message : String(err)}`);
    return 1;
  }
}

if (import.meta.main) {
  process.exit(await main());
}
