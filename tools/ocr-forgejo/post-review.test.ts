/**
 * Tests for the Forgejo posting glue.
 *
 * Everything here runs with no network access and no wall-clock sleep cost:
 * publish() takes an injectable Requester, and makeRequester() takes an
 * injectable fetch + sleep. That mirrors upstream's post_review_test.py, whose
 * whole point is that the retry/backoff/routing flow stays testable.
 */

import { describe, expect, test } from "bun:test";
import {
  buildBadge,
  buildPolicy,
  hasExistingReview,
  isPositionVisible,
  makeRequester,
  markerFor,
  NO_ROUTING,
  OUT_OF_DIFF_REASON,
  parseDiffPositions,
  publish,
  renderCommentBody,
  renderSummary,
  REVIEW_MARKER,
  routeComment,
  sanitizeMetadata,
  type OcrComment,
  type OcrResult,
  type Requester,
} from "./post-review";

// --------------------------------------------------------------------------- //
// Helpers
// --------------------------------------------------------------------------- //

function comment(overrides: Partial<OcrComment> = {}): OcrComment {
  return {
    path: "src/index.ts",
    content: "Possible null dereference.",
    start_line: 10,
    end_line: 10,
    category: "bug",
    severity: "high",
    ...overrides,
  };
}

interface RecordedCall {
  method: string;
  path: string;
  body?: any;
}

/**
 * Build a fake Requester plus the log of calls made against it.
 * `handler` returns the response for a given call; default is 200/created.
 */
function fakeRequester(
  handler?: (call: RecordedCall, n: number) => { status: number; data: any } | undefined,
): { request: Requester; calls: RecordedCall[] } {
  const calls: RecordedCall[] = [];
  let n = 0;
  const request: Requester = async (method, path, body) => {
    const call = { method, path, body };
    calls.push(call);
    n += 1;
    const custom = handler?.(call, n);
    if (custom) return custom;
    if (method === "POST" && /\/reviews$/.test(path)) {
      return { status: 200, data: { id: 42 } };
    }
    return { status: 200, data: {} };
  };
  return { request, calls };
}

const baseArgs = { owner: "Evobug", repo: "website", index: 7 };

// --------------------------------------------------------------------------- //
// Metadata / badge
// --------------------------------------------------------------------------- //

describe("sanitizeMetadata", () => {
  test("strips C0 and C1 control characters", () => {
    expect(sanitizeMetadata("bu\x00g\x1f\x7f\x9f")).toBe("bug");
  });

  test("renders null and undefined as empty", () => {
    expect(sanitizeMetadata(null)).toBe("");
    expect(sanitizeMetadata(undefined)).toBe("");
  });
});

describe("buildBadge", () => {
  test("combines category and severity", () => {
    expect(buildBadge({ category: "bug", severity: "high" })).toBe("[bug · high]");
  });

  test("falls back to whichever half is present", () => {
    expect(buildBadge({ category: "bug" })).toBe("[bug]");
    expect(buildBadge({ severity: "low" })).toBe("[low]");
    expect(buildBadge({})).toBe("");
    expect(buildBadge(null)).toBe("");
  });
});

// --------------------------------------------------------------------------- //
// Routing policy — fail-open
// --------------------------------------------------------------------------- //

describe("buildPolicy", () => {
  test("no inputs disables routing entirely", () => {
    expect(buildPolicy(undefined, undefined)).toBe(NO_ROUTING);
    expect(buildPolicy("", "")).toBe(NO_ROUTING);
  });

  test("unknown tokens are ignored rather than fatal", () => {
    expect(buildPolicy("catastrophic", "nonsense")).toBe(NO_ROUTING);
  });

  test("parses a severity threshold", () => {
    const p = buildPolicy("medium", null);
    expect(p.routeBySeverity).toBe(true);
    expect(p.routeByCategory).toBe(false);
  });

  test("parses and filters a category list", () => {
    const p = buildPolicy(null, "style, documentation, bogus");
    expect(p.routeByCategory).toBe(true);
    expect([...p.categories].sort()).toEqual(["documentation", "style"]);
  });
});

describe("routeComment", () => {
  test("routes at or below the severity threshold", () => {
    const p = buildPolicy("medium", null);
    expect(routeComment(comment({ severity: "low" }), p).routed).toBe(true);
    expect(routeComment(comment({ severity: "medium" }), p).routed).toBe(true);
    expect(routeComment(comment({ severity: "high" }), p).routed).toBe(false);
    expect(routeComment(comment({ severity: "critical" }), p).routed).toBe(false);
  });

  test("routes matching categories", () => {
    const p = buildPolicy(null, "style");
    expect(routeComment(comment({ category: "style" }), p).routed).toBe(true);
    expect(routeComment(comment({ category: "bug" }), p).routed).toBe(false);
  });

  test("either condition routes when both are configured", () => {
    const p = buildPolicy("low", "style");
    expect(routeComment(comment({ category: "style", severity: "critical" }), p).routed).toBe(true);
    expect(routeComment(comment({ category: "bug", severity: "low" }), p).routed).toBe(true);
    expect(routeComment(comment({ category: "bug", severity: "high" }), p).routed).toBe(false);
  });

  test("unknown severity on a finding never routes", () => {
    const p = buildPolicy("critical", null);
    expect(routeComment(comment({ severity: "" }), p).routed).toBe(false);
    expect(routeComment(comment({ severity: "spicy" }), p).routed).toBe(false);
  });
});

// --------------------------------------------------------------------------- //
// Rendering
// --------------------------------------------------------------------------- //

describe("renderCommentBody", () => {
  test("prefixes the badge", () => {
    expect(renderCommentBody(comment())).toBe("**[bug · high]** Possible null dereference.");
  });

  test("emits an applyable suggestion block", () => {
    const body = renderCommentBody(comment({ suggestion_code: "const x = 1;\n" }));
    expect(body).toContain("```suggestion\nconst x = 1;\n```");
  });

  test("omits the suggestion block when there is no proposed code", () => {
    expect(renderCommentBody(comment())).not.toContain("```suggestion");
  });
});

describe("renderSummary", () => {
  test("always carries the idempotency marker", () => {
    const body = renderSummary(
      { total: 0, inline: 0, noLine: 0, routed: 0, failed: 0 },
      [],
      {},
    );
    expect(body).toContain(REVIEW_MARKER);
  });

  test("uses the clean-review message when there are no findings", () => {
    const body = renderSummary(
      { total: 0, inline: 0, noLine: 0, routed: 0, failed: 0 },
      [],
      { message: "No comments generated. Looks good to me." },
    );
    expect(body).toContain("Looks good to me.");
  });

  test("surfaces a truncated review", () => {
    const body = renderSummary(
      { total: 1, inline: 1, noLine: 0, routed: 0, failed: 0 },
      [],
      { summary: { budget_exceeded: true } },
    );
    expect(body).toContain("this review is incomplete");
  });

  test("reports model and token metadata when present", () => {
    const body = renderSummary(
      { total: 1, inline: 1, noLine: 0, routed: 0, failed: 0 },
      [],
      { llm: { model: "claude-opus-5" }, summary: { total_tokens: 12345, files_reviewed: 3 } },
    );
    expect(body).toContain("claude-opus-5");
    expect(body).toContain("12,345 tokens");
    expect(body).toContain("3 file(s) reviewed");
  });
});

// --------------------------------------------------------------------------- //
// Diff position map
// --------------------------------------------------------------------------- //

const SAMPLE_DIFF = `diff --git a/src/a.ts b/src/a.ts
index 1111111..2222222 100644
--- a/src/a.ts
+++ b/src/a.ts
@@ -10,7 +10,8 @@ export function a() {
 context
-removed
+added
 context
@@ -40,3 +41,3 @@ other hunk
 x
diff --git a/src/gone.ts b/src/gone.ts
deleted file mode 100644
--- a/src/gone.ts
+++ /dev/null
@@ -1,3 +0,0 @@
-all gone
`;

describe("parseDiffPositions", () => {
  test("collects new-side line numbers per hunk", () => {
    const positions = parseDiffPositions(SAMPLE_DIFF);
    const a = positions.get("src/a.ts")!;
    // First hunk: +10,8 -> lines 10..17. Second: +41,3 -> 41..43.
    expect([...a].sort((x, y) => x - y)).toEqual([10, 11, 12, 13, 14, 15, 16, 17, 41, 42, 43]);
  });

  test("ignores deleted files, which have no new-side anchor", () => {
    expect(parseDiffPositions(SAMPLE_DIFF).has("src/gone.ts")).toBe(false);
  });

  test("handles a single-line hunk with no explicit count", () => {
    const positions = parseDiffPositions(
      "--- a/f.ts\n+++ b/f.ts\n@@ -5 +5 @@\n-old\n+new\n",
    );
    expect([...positions.get("f.ts")!]).toEqual([5]);
  });

  test("tolerates a path with no b/ prefix", () => {
    const positions = parseDiffPositions("+++ f.ts\n@@ -1,1 +1,2 @@\n");
    expect(positions.has("f.ts")).toBe(true);
  });

  test("returns an empty map for an empty diff", () => {
    expect(parseDiffPositions("").size).toBe(0);
  });
});

describe("isPositionVisible", () => {
  const positions = parseDiffPositions(SAMPLE_DIFF);

  test("accepts a line inside a hunk", () => {
    expect(isPositionVisible(positions, "src/a.ts", 12)).toBe(true);
  });

  test("rejects a line outside every hunk", () => {
    expect(isPositionVisible(positions, "src/a.ts", 30)).toBe(false);
    expect(isPositionVisible(positions, "src/a.ts", 9999)).toBe(false);
  });

  test("rejects a file the PR never touched", () => {
    expect(isPositionVisible(positions, "src/untouched.ts", 1)).toBe(false);
  });

  test("accepts everything when no map is supplied (opt-out)", () => {
    expect(isPositionVisible(undefined, "anything.ts", 9999)).toBe(true);
  });
});

// --------------------------------------------------------------------------- //
// publish() — the pending-review flow
// --------------------------------------------------------------------------- //

describe("publish", () => {
  test("posts the whole review in exactly ONE request", async () => {
    // Regression: the pending flow (create -> add comments -> submit) wrote two
    // `type=22` rows into the PR timeline, so every run rendered as two reviews,
    // the first showing "No description provided".
    const { request, calls } = fakeRequester();
    const result: OcrResult = { comments: [comment(), comment({ start_line: 20, end_line: 22 })] };

    const outcome = await publish({ result, request, ...baseArgs });

    expect(calls).toHaveLength(1);
    expect(calls[0]!.method).toBe("POST");
    expect(calls[0]!.path).toBe("/repos/Evobug/website/pulls/7/reviews");
    expect(calls[0]!.body.event).toBe("COMMENT");
    expect(outcome.inline).toBe(2);
    expect(outcome.submitted).toBe(true);
  });

  test("never sends a PENDING review, which is what created the duplicate entry", async () => {
    const { request, calls } = fakeRequester();
    await publish({ result: { comments: [comment()] }, request, ...baseArgs });
    for (const call of calls) expect(call.body?.event).not.toBe("PENDING");
  });

  test("carries the body and every inline comment in the same payload", async () => {
    const { request, calls } = fakeRequester();
    const result: OcrResult = { comments: [comment(), comment({ start_line: 20, end_line: 22 })] };

    await publish({ result, request, ...baseArgs });

    const body = calls[0]!.body;
    expect(body.body).toContain("OpenCodeReview");
    expect(body.comments).toHaveLength(2);
    expect(body.comments[0]).toMatchObject({
      path: "src/index.ts",
      new_position: 10,
      extra_lines_count: 0,
    });
    // Multi-line finding maps onto Forgejo's anchor + extra_lines_count.
    expect(body.comments[1]).toMatchObject({ new_position: 20, extra_lines_count: 2 });
  });

  test("pins comments to the head commit when given one", async () => {
    const { request, calls } = fakeRequester();
    await publish({ result: { comments: [] }, request, ...baseArgs, commitId: "deadbeef" });
    expect(calls[0]!.body.commit_id).toBe("deadbeef");
  });

  test("omits the comments key entirely when there is nothing to place inline", async () => {
    const { request, calls } = fakeRequester();
    await publish({ result: { comments: [] }, request, ...baseArgs });
    expect(calls[0]!.body.comments).toBeUndefined();
  });

  test("routes findings with no line info to the summary, not inline", async () => {
    const { request, calls } = fakeRequester();
    const result: OcrResult = { comments: [comment({ start_line: 0, end_line: 0 })] };

    const outcome = await publish({ result, request, ...baseArgs });

    expect(outcome.noLine).toBe(1);
    expect(outcome.inline).toBe(0);
    expect(calls[0]!.body.comments).toBeUndefined();
    expect(calls[0]!.body.body).toContain("No line information provided");
  });

  test("policy-routed findings never become inline comments", async () => {
    const { request, calls } = fakeRequester();
    const result: OcrResult = {
      comments: [comment({ category: "style", severity: "low" }), comment()],
    };

    const outcome = await publish({
      result,
      request,
      ...baseArgs,
      policy: buildPolicy(null, "style"),
    });

    expect(outcome.routed).toBe(1);
    expect(outcome.inline).toBe(1);
    expect(calls[0]!.body.comments).toHaveLength(1);
    expect(calls[0]!.body.body).toContain("Routed to summary by policy");
  });

  test("demotes an out-of-diff anchor before it reaches Forgejo", async () => {
    // Forgejo would accept this with a 200 and then hide the comment, so the
    // check has to happen here or the finding is lost silently.
    const positions = parseDiffPositions("--- a/src/index.ts\n+++ b/src/index.ts\n@@ -1,2 +1,2 @@\n");
    const { request, calls } = fakeRequester();

    const outcome = await publish({
      result: { comments: [comment({ start_line: 9999, end_line: 9999 })] },
      request,
      ...baseArgs,
      positions,
    });

    expect(outcome.inline).toBe(0);
    expect(outcome.failed).toBe(1);
    expect(calls[0]!.body.comments).toBeUndefined();
    expect(calls[0]!.body.body).toContain(OUT_OF_DIFF_REASON);
    // Fail-open never drops content.
    expect(calls[0]!.body.body).toContain("Possible null dereference.");
  });

  test("keeps a finding whose anchor is inside the diff", async () => {
    const positions = parseDiffPositions(
      "--- a/src/index.ts\n+++ b/src/index.ts\n@@ -8,4 +8,4 @@\n",
    );
    const { request, calls } = fakeRequester();

    const outcome = await publish({
      result: { comments: [comment({ start_line: 10, end_line: 10 })] },
      request,
      ...baseArgs,
      positions,
    });

    expect(outcome.inline).toBe(1);
    expect(calls[0]!.body.comments).toHaveLength(1);
  });

  test("demotes a finding on a file the PR never touched", async () => {
    const positions = parseDiffPositions("--- a/other.ts\n+++ b/other.ts\n@@ -1,3 +1,3 @@\n");
    const { request } = fakeRequester();

    const outcome = await publish({
      result: { comments: [comment()] },
      request,
      ...baseArgs,
      positions,
    });

    expect(outcome.inline).toBe(0);
    expect(outcome.failed).toBe(1);
  });

  test("posts a clean review when there are no findings at all", async () => {
    const { request, calls } = fakeRequester();
    const outcome = await publish({
      result: { comments: [], message: "No comments generated. Looks good to me." },
      request,
      ...baseArgs,
    });

    expect(outcome.total).toBe(0);
    expect(outcome.submitted).toBe(true);
    expect(calls).toHaveLength(1);
    expect(calls[0]!.body.body).toContain("Looks good to me.");
  });

  test("throws when the review cannot be posted", async () => {
    const { request } = fakeRequester(() => ({ status: 422, data: { message: "nope" } }));
    await expect(
      publish({ result: { comments: [comment()] }, request, ...baseArgs }),
    ).rejects.toThrow(/failed to post review/);
  });
});

// --------------------------------------------------------------------------- //
// Idempotency check
// --------------------------------------------------------------------------- //

describe("hasExistingReview", () => {
  test("detects a prior review by the bot bearing our marker", async () => {
    const request: Requester = async () => ({
      status: 200,
      data: [{ user: { login: "ocr-bot" }, body: `${REVIEW_MARKER}\n### OpenCodeReview` }],
    });
    expect(await hasExistingReview(request, "Evobug", "website", 7, "ocr-bot")).toBe(true);
  });

  test("ignores reviews from other users and unmarked bodies", async () => {
    const request: Requester = async () => ({
      status: 200,
      data: [
        { user: { login: "sionzee" }, body: `${REVIEW_MARKER} looks good` },
        { user: { login: "ocr-bot" }, body: "a manual note" },
      ],
    });
    expect(await hasExistingReview(request, "Evobug", "website", 7, "ocr-bot")).toBe(false);
  });

  test("fails open to false when the API errors", async () => {
    const request: Requester = async () => ({ status: 500, data: null });
    expect(await hasExistingReview(request, "Evobug", "website", 7, "ocr-bot")).toBe(false);
  });
});

// --------------------------------------------------------------------------- //
// Transport — retry / backoff, with no real sleeping
// --------------------------------------------------------------------------- //

describe("makeRequester", () => {
  function harness(responses: Array<{ status: number; body?: string; headers?: Record<string, string> }>) {
    const slept: number[] = [];
    let i = 0;
    const fetchImpl = (async () => {
      const r = responses[Math.min(i++, responses.length - 1)]!;
      return new Response(r.body ?? "{}", { status: r.status, headers: r.headers });
    }) as unknown as typeof fetch;
    const request = makeRequester({
      baseUrl: "http://forgejo:3000/api/v1/",
      token: "t",
      sleep: async (ms) => {
        slept.push(ms);
      },
      fetchImpl,
    });
    return { request, slept, calls: () => i };
  }

  test("returns a 2xx without retrying", async () => {
    const h = harness([{ status: 200, body: '{"id":1}' }]);
    const res = await h.request("POST", "/x", {});
    expect(res.status).toBe(200);
    expect(res.data).toEqual({ id: 1 });
    expect(h.slept).toHaveLength(0);
  });

  test("retries 429 and honours Retry-After", async () => {
    const h = harness([
      { status: 429, headers: { "retry-after": "2" } },
      { status: 200, body: "{}" },
    ]);
    const res = await h.request("GET", "/x");
    expect(res.status).toBe(200);
    expect(h.slept).toEqual([2000]);
  });

  test("retries 5xx up to the cap then gives up", async () => {
    const h = harness([{ status: 500 }]);
    const res = await h.request("GET", "/x");
    expect(res.status).toBe(500);
    expect(h.slept).toHaveLength(3); // maxRetries default
    expect(h.calls()).toBe(4);
  });

  test("does not retry a 4xx decision", async () => {
    const h = harness([{ status: 422, body: '{"message":"line not in diff"}' }]);
    const res = await h.request("POST", "/x", {});
    expect(res.status).toBe(422);
    expect(res.data.message).toBe("line not in diff");
    expect(h.slept).toHaveLength(0);
  });

  test("retries a transport failure", async () => {
    let i = 0;
    const slept: number[] = [];
    const fetchImpl = (async () => {
      if (i++ === 0) throw new Error("ECONNRESET");
      return new Response("{}", { status: 200 });
    }) as unknown as typeof fetch;
    const request = makeRequester({
      baseUrl: "http://forgejo:3000/api/v1",
      token: "t",
      sleep: async (ms) => {
        slept.push(ms);
      },
      fetchImpl,
    });
    const res = await request("GET", "/x");
    expect(res.status).toBe(200);
    expect(slept).toHaveLength(1);
  });

  test("strips a trailing slash from the base URL", async () => {
    let seen = "";
    const fetchImpl = (async (url: string) => {
      seen = url;
      return new Response("{}", { status: 200 });
    }) as unknown as typeof fetch;
    const request = makeRequester({ baseUrl: "http://forgejo:3000/api/v1/", token: "t", fetchImpl });
    await request("GET", "/repos/a/b");
    expect(seen).toBe("http://forgejo:3000/api/v1/repos/a/b");
  });

  test("sends the Forgejo token auth header", async () => {
    let headers: any = null;
    const fetchImpl = (async (_url: string, init: any) => {
      headers = init.headers;
      return new Response("{}", { status: 200 });
    }) as unknown as typeof fetch;
    const request = makeRequester({ baseUrl: "http://x/api/v1", token: "secret", fetchImpl });
    await request("GET", "/y");
    expect(headers.Authorization).toBe("token secret");
  });
});

describe("renderSummary — cost visibility", () => {
  const counts = { total: 1, inline: 1, noLine: 0, routed: 0, failed: 0 };

  test("reports the cached share of input, which decides if incremental review would help", () => {
    const body = renderSummary(counts, [], {
      summary: { total_tokens: 100_000, input_tokens: 90_000, output_tokens: 10_000, cache_read_tokens: 45_000 },
    });
    expect(body).toContain("90,000 in");
    expect(body).toContain("10,000 out");
    expect(body).toContain("45,000 cached — 50% of input");
  });

  test("omits the cache clause when nothing was cached", () => {
    const body = renderSummary(counts, [], {
      summary: { total_tokens: 100_000, input_tokens: 90_000, output_tokens: 10_000, cache_read_tokens: 0 },
    });
    expect(body).toContain("90,000 in");
    expect(body).not.toContain("cached");
  });

  test("falls back to the bare total when the split is unavailable", () => {
    const body = renderSummary(counts, [], { summary: { total_tokens: 100_000 } });
    expect(body).toContain("100,000 tokens");
    expect(body).not.toContain(" in /");
  });
});


// --------------------------------------------------------------------------- //
// Multi-model: two models reviewing the same PR must not shadow each other
// --------------------------------------------------------------------------- //

describe("markerFor", () => {
  test("produces a distinct marker per model", () => {
    const a = markerFor("openai/gpt-5.6-luna");
    const b = markerFor("deepseek/deepseek-v4-flash-0731");
    expect(a).not.toBe(b);
    expect(a).toContain("openai/gpt-5.6-luna");
  });

  test("no model's marker is a substring of another's", () => {
    // `model="a"` must not match `model="ab"`, or the shorter-named model
    // would see the longer one's review as its own and skip.
    expect(markerFor("a").includes(markerFor("ab"))).toBe(false);
    expect(markerFor("ab").includes(markerFor("a"))).toBe(false);
  });

  test("falls back to the bare marker when no model is known", () => {
    expect(markerFor(undefined)).toBe(REVIEW_MARKER);
    expect(markerFor("  ")).toBe(REVIEW_MARKER);
  });
});

describe("renderSummary — model attribution", () => {
  const counts = { total: 1, inline: 1, noLine: 0, routed: 0, failed: 0 };

  test("stamps the running model's marker, not the generic one", () => {
    const body = renderSummary(counts, [], { llm: { model: "openai/gpt-5.6-luna" } });
    expect(body).toContain(markerFor("openai/gpt-5.6-luna"));
  });

  test("names the model in the heading so two reviews are tellable apart", () => {
    const body = renderSummary(counts, [], { llm: { model: "deepseek/deepseek-v4-flash-0731" } });
    expect(body).toContain("### OpenCodeReview (`deepseek/deepseek-v4-flash-0731`) — 1 finding");
  });

  test("still reads cleanly when the model is unknown", () => {
    const body = renderSummary(counts, [], {});
    expect(body).toContain("### OpenCodeReview — 1 finding");
    expect(body).toContain(REVIEW_MARKER);
  });
});

describe("hasExistingReview — per-model", () => {
  const reviewsFrom = (model: string): Requester => async () => ({
    status: 200,
    data: [{ user: { login: "ocr-bot" }, body: `${markerFor(model)}\n### OpenCodeReview` }],
  });

  test("recognises its own model's prior review", async () => {
    const r = reviewsFrom("openai/gpt-5.6-luna");
    expect(
      await hasExistingReview(r, "Evobug", "website", 7, "ocr-bot", markerFor("openai/gpt-5.6-luna")),
    ).toBe(true);
  });

  test("does NOT skip because the other model already reviewed", async () => {
    // The regression this guards: without per-model markers the second model
    // silently skips and you never learn it did not run.
    const r = reviewsFrom("openai/gpt-5.6-luna");
    expect(
      await hasExistingReview(r, "Evobug", "website", 7, "ocr-bot", markerFor("deepseek/deepseek-v4-flash-0731")),
    ).toBe(false);
  });
});
