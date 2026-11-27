/**
 * Tests for the review driver's pure parts: event -> PR context resolution,
 * comment-command matching, and ocr argument construction. No network, no
 * subprocesses — main() itself is exercised end-to-end by the live pilot.
 */

import { describe, expect, test } from "bun:test";
import {
  buildExtraBody,
  buildOcrArgs,
  isReviewCommand,
  lookupPr,
  resolvePrContextFromEvent,
  sessionIdFor,
  splitRepository,
  type PrContext,
} from "./run-review";
import type { Requester } from "./post-review";

const REPO = "Evobug/website";

function prEvent(overrides: any = {}) {
  return {
    pull_request: {
      number: 7,
      title: "feat(auth): add OAuth2 support",
      base: { ref: "main" },
      head: { sha: "a".repeat(40) },
      ...overrides,
    },
  };
}

describe("splitRepository", () => {
  test("splits owner and repo", () => {
    expect(splitRepository("Evobug/website")).toEqual({ owner: "Evobug", repo: "website" });
  });

  test("rejects a malformed value", () => {
    expect(() => splitRepository("website")).toThrow(/malformed/);
    expect(() => splitRepository("")).toThrow(/malformed/);
  });
});

describe("resolvePrContextFromEvent", () => {
  test("reads everything it needs from a pull_request event", () => {
    const ctx = resolvePrContextFromEvent("pull_request", prEvent(), REPO) as PrContext;
    expect(ctx).toEqual({
      owner: "Evobug",
      repo: "website",
      index: 7,
      baseRef: "main",
      headSha: "a".repeat(40),
      title: "feat(auth): add OAuth2 support",
    });
  });

  test("handles pull_request_target identically", () => {
    const ctx = resolvePrContextFromEvent("pull_request_target", prEvent(), REPO) as PrContext;
    expect(ctx.index).toBe(7);
  });

  test("returns null when the payload is incomplete", () => {
    expect(resolvePrContextFromEvent("pull_request", { pull_request: {} }, REPO)).toBeNull();
    expect(resolvePrContextFromEvent("pull_request", {}, REPO)).toBeNull();
    expect(
      resolvePrContextFromEvent("pull_request", prEvent({ head: {} }), REPO),
    ).toBeNull();
  });

  test("defers to an API lookup for a comment on a PR", () => {
    const out = resolvePrContextFromEvent(
      "issue_comment",
      { issue: { number: 12, pull_request: {} } },
      REPO,
    );
    expect(out).toEqual({ needsLookup: 12 });
  });

  test("ignores comments on plain issues", () => {
    expect(
      resolvePrContextFromEvent("issue_comment", { issue: { number: 12 } }, REPO),
    ).toBeNull();
  });

  test("ignores unrelated events", () => {
    expect(resolvePrContextFromEvent("push", {}, REPO)).toBeNull();
    expect(resolvePrContextFromEvent("", {}, REPO)).toBeNull();
  });
});

describe("isReviewCommand", () => {
  test("matches the supported command prefixes", () => {
    expect(isReviewCommand("/ocr")).toBe(true);
    expect(isReviewCommand("  /ocr  ")).toBe(true);
    expect(isReviewCommand("/ocr please look again")).toBe(true);
    expect(isReviewCommand("/OCR")).toBe(true);
    expect(isReviewCommand("/open-code-review")).toBe(true);
    expect(isReviewCommand("@ocr")).toBe(true);
  });

  test("ignores ordinary conversation", () => {
    expect(isReviewCommand("looks good to me")).toBe(false);
    expect(isReviewCommand("this is not /ocr")).toBe(false);
    expect(isReviewCommand("/ocrfoo")).toBe(false);
    expect(isReviewCommand("")).toBe(false);
    expect(isReviewCommand(undefined)).toBe(false);
    expect(isReviewCommand(null)).toBe(false);
  });
});

describe("lookupPr", () => {
  test("fills base and head from the API", async () => {
    const request: Requester = async (_m, path) => {
      expect(path).toBe("/repos/Evobug/website/pulls/12");
      return {
        status: 200,
        data: { base: { ref: "develop" }, head: { sha: "b".repeat(40) }, title: "fix: thing" },
      };
    };
    const ctx = await lookupPr(request, "Evobug", "website", 12);
    expect(ctx).toEqual({
      owner: "Evobug",
      repo: "website",
      index: 12,
      baseRef: "develop",
      headSha: "b".repeat(40),
      title: "fix: thing",
    });
  });

  test("throws when the PR cannot be loaded", async () => {
    const request: Requester = async () => ({ status: 404, data: null });
    await expect(lookupPr(request, "Evobug", "website", 99)).rejects.toThrow(/could not load/);
  });
});

describe("buildOcrArgs", () => {
  const ctx: PrContext = {
    owner: "Evobug",
    repo: "website",
    index: 7,
    baseRef: "main",
    headSha: "c".repeat(40),
    title: "feat: add thing",
  };

  test("diffs the base branch against the head SHA in agent JSON mode", () => {
    expect(buildOcrArgs(ctx, {})).toEqual([
      "review",
      "--from",
      "origin/main",
      "--to",
      "c".repeat(40),
      "--format",
      "json",
      "--audience",
      "agent",
      "--background",
      "feat: add thing",
    ]);
  });

  test("omits background when the PR has no title", () => {
    expect(buildOcrArgs({ ...ctx, title: "" }, {})).not.toContain("--background");
  });

  test("passes through concurrency and extra args", () => {
    const args = buildOcrArgs(ctx, { OCR_CONCURRENCY: "5", OCR_EXTRA_ARGS: "--rule ./r.json" });
    expect(args).toContain("--concurrency");
    expect(args).toContain("5");
    expect(args).toContain("--rule");
    expect(args).toContain("./r.json");
  });

  test("ignores empty extra args rather than passing a blank argument", () => {
    expect(buildOcrArgs(ctx, { OCR_EXTRA_ARGS: "   " })).not.toContain("");
  });
});

// --------------------------------------------------------------------------- //
// OpenRouter session grouping
// --------------------------------------------------------------------------- //

const CTX: PrContext = {
  owner: "Evobug",
  repo: "SpaceJanitorCE",
  index: 156,
  baseRef: "main",
  headSha: "d".repeat(40),
  title: "fix: thing",
};

const OR = "https://openrouter.ai/api/v1";

describe("sessionIdFor", () => {
  test("scopes the key by repo, since PR numbers collide across them", () => {
    expect(sessionIdFor(CTX)).toBe("evobug-spacejanitorce-pr-156");
    expect(sessionIdFor({ ...CTX, repo: "website" })).toBe("evobug-website-pr-156");
  });

  test("reduces characters a dashboard label would not tolerate", () => {
    expect(sessionIdFor({ ...CTX, repo: "my repo//weird!" })).toBe(
      "evobug-my-repo-weird-pr-156",
    );
  });
});

describe("buildExtraBody", () => {
  test("derives a session id when the endpoint is OpenRouter", () => {
    const out = JSON.parse(buildExtraBody({ OCR_LLM_URL: OR }, CTX)!);
    expect(out).toEqual({ session_id: "evobug-spacejanitorce-pr-156" });
  });

  test("merges the session id alongside existing options", () => {
    const out = JSON.parse(
      buildExtraBody(
        {
          OCR_LLM_URL: OR,
          OCR_LLM_EXTRA_BODY: '{"provider":{"order":["openai/flex"]},"reasoning":{"effort":"high"}}',
        },
        CTX,
      )!,
    );
    expect(out.provider).toEqual({ order: ["openai/flex"] });
    expect(out.reasoning).toEqual({ effort: "high" });
    expect(out.session_id).toBe("evobug-spacejanitorce-pr-156");
  });

  test("never injects on a non-OpenRouter endpoint", () => {
    // extra_body keys become top-level request fields, and the Anthropic API
    // rejects unknown ones — injecting here would 400 every direct run.
    expect(buildExtraBody({}, CTX)).toBeUndefined();
    expect(buildExtraBody({ OCR_LLM_URL: "https://api.anthropic.com/v1" }, CTX)).toBeUndefined();
    const out = JSON.parse(
      buildExtraBody(
        { OCR_LLM_URL: "https://api.anthropic.com/v1", OCR_LLM_EXTRA_BODY: '{"a":1}' },
        CTX,
      )!,
    );
    expect(out.session_id).toBeUndefined();
  });

  test("is not fooled by a lookalike host", () => {
    expect(buildExtraBody({ OCR_LLM_URL: "https://openrouter.ai.evil.test/v1" }, CTX)).toBeUndefined();
  });

  test("OCR_SESSION_ID overrides the derived value", () => {
    const out = JSON.parse(buildExtraBody({ OCR_LLM_URL: OR, OCR_SESSION_ID: "custom-42" }, CTX)!);
    expect(out.session_id).toBe("custom-42");
  });

  test("empty OCR_SESSION_ID opts out", () => {
    expect(buildExtraBody({ OCR_LLM_URL: OR, OCR_SESSION_ID: "" }, CTX)).toBeUndefined();
  });

  test("an explicit session_id in extra_body wins over the derived one", () => {
    const out = JSON.parse(
      buildExtraBody({ OCR_LLM_URL: OR, OCR_LLM_EXTRA_BODY: '{"session_id":"mine"}' }, CTX)!,
    );
    expect(out.session_id).toBe("mine");
  });

  test("rejects malformed extra_body rather than silently dropping options", () => {
    expect(() => buildExtraBody({ OCR_LLM_EXTRA_BODY: "{not json" }, CTX)).toThrow(/valid JSON/);
    expect(() => buildExtraBody({ OCR_LLM_EXTRA_BODY: "[1,2]" }, CTX)).toThrow(/JSON object/);
    expect(() => buildExtraBody({ OCR_LLM_EXTRA_BODY: "null" }, CTX)).toThrow(/JSON object/);
  });
});


describe("sessionIdFor — per model", () => {
  test("separates two models reviewing the same PR", () => {
    const a = sessionIdFor(CTX, "openai/gpt-5.6-luna");
    const b = sessionIdFor(CTX, "deepseek/deepseek-v4-flash-0731");
    expect(a).not.toBe(b);
    expect(a).toBe("evobug-spacejanitorce-pr-156-openai-gpt-5.6-luna");
  });

  test("omits the suffix when no model is given", () => {
    expect(sessionIdFor(CTX)).toBe("evobug-spacejanitorce-pr-156");
  });

  test("buildExtraBody derives the model-scoped session", () => {
    const out = JSON.parse(
      buildExtraBody({ OCR_LLM_URL: OR, OCR_LLM_MODEL: "openai/gpt-5.6-luna" }, CTX)!,
    );
    expect(out.session_id).toBe("evobug-spacejanitorce-pr-156-openai-gpt-5.6-luna");
  });
});
