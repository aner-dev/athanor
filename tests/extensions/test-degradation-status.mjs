#!/usr/bin/env node
/**
 * test-degradation-status.mjs — offline suite for extensions/degradation-status.ts.
 *
 * Run: node --test tests/extensions/test-degradation-status.mjs
 *
 * The real extension file is imported directly (the host node, v22.23.5, strips
 * TypeScript types natively, no flag). That is only possible because the file
 * uses `import type { ExtensionAPI }`, whose statement node erases completely;
 * the inline `import { type ExtensionAPI }` form is erased to `import {} from
 * "..."` and would still resolve the SDK package, so this suite proves the
 * "dependency-free" contract rather than assuming it.
 *
 * The harness is stubbed end to end: `pi` only records the handlers, `ctx.ui`
 * only records calls, and every file lives under a per-test mkdtemp sandbox in
 * the system temp dir (never in the worktree). Poll cadence is compressed with
 * DEGRADATION_STATUS_POLL_MS so no case waits five seconds.
 */

import assert from "node:assert/strict";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import test from "node:test";

const mod = await import(new URL("../../extensions/degradation-status.ts", import.meta.url).href);

const POLL_MS = "25";

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

async function waitFor(predicate, { timeout = 3000, step = 15 } = {}) {
  const deadline = Date.now() + timeout;
  while (Date.now() < deadline) {
    if (predicate()) return true;
    await sleep(step);
  }
  return predicate();
}

function sandbox(t) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "degradation-status-"));
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  const sink = path.join(dir, "degradation.jsonl");
  return { dir, sink };
}

/** Set env for one test and restore it afterwards. */
function withEnv(t, values) {
  const previous = new Map();
  for (const [key, value] of Object.entries(values)) {
    previous.set(key, process.env[key]);
    process.env[key] = value;
  }
  t.after(() => {
    for (const [key, value] of previous) {
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
  });
}

/** Stub `pi` + `ctx`: capture handlers, footer writes and notifications. */
function harness() {
  const handlers = new Map();
  const statuses = [];
  const notifies = [];
  const pi = {
    on(name, handler) {
      handlers.set(name, handler);
    },
  };
  const ctx = {
    ui: {
      setStatus: (key, value) => statuses.push([key, value]),
      notify: (text, level) => notifies.push([text, level]),
    },
  };
  const emit = (name, event) => handlers.get(name)(event, ctx);
  return { pi, ctx, handlers, statuses, notifies, emit };
}

const event = (overrides = {}) => ({
  ts: "2026-01-01T00:00:00.000Z",
  producer: "fetch",
  from: "L4",
  to: "L3",
  reason: "429",
  latency_ms: 812,
  exit: 0,
  ...overrides,
});

/** Boot the extension on an empty sink and return the live harness. */
async function boot(t, { sink, content = "" }) {
  fs.mkdirSync(path.dirname(sink), { recursive: true });
  fs.writeFileSync(sink, content);
  withEnv(t, { FETCH_EVENTS_SINK: sink, DEGRADATION_STATUS_POLL_MS: POLL_MS });
  const h = harness();
  mod.default(h.pi);
  await h.emit("session_start", {});
  return h;
}

test("sink path resolution honours FETCH_EVENTS_SINK, then XDG_STATE_HOME, then the home default", () => {
  assert.equal(mod.resolveSinkPath({ FETCH_EVENTS_SINK: "/tmp/explicit.jsonl" }), "/tmp/explicit.jsonl");
  assert.equal(
    mod.resolveSinkPath({ XDG_STATE_HOME: "/tmp/state" }),
    "/tmp/state/agent-events/degradation.jsonl",
  );
  assert.equal(
    mod.resolveSinkPath({}),
    path.join(os.homedir(), ".local", "state", "agent-events", "degradation.jsonl"),
  );
});

test("a new sink line updates the footer and notifies exactly once", async (t) => {
  const { sink } = sandbox(t);
  const h = await boot(t, { sink });

  fs.appendFileSync(sink, `${JSON.stringify(event())}\n`);

  assert.ok(await waitFor(() => h.notifies.length > 0), "expected one notification for the new line");
  await sleep(POLL_MS * 4); // several further ticks must not ring the bell again

  assert.equal(h.notifies.length, 1);
  assert.deepEqual(h.notifies[0], ["fetch: downgrade L4->L3 (429) 812ms", "warning"]);
  assert.equal(h.statuses.length, 1);
  assert.deepEqual(h.statuses[0], ["degradation", "fetch: downgrade L4->L3 (429)"]);
});

test("the 5-minute throttle suppresses a second notification for the same reason", async (t) => {
  const { sink } = sandbox(t);
  const h = await boot(t, { sink });

  fs.appendFileSync(sink, `${JSON.stringify(event())}\n`);
  assert.ok(await waitFor(() => h.notifies.length === 1));
  fs.appendFileSync(sink, `${JSON.stringify(event({ from: "L3", to: "L2", latency_ms: 940 }))}\n`);

  assert.ok(await waitFor(() => h.statuses.length === 2), "the footer must keep tracking sustained degradation");
  await sleep(POLL_MS * 4);

  assert.equal(h.notifies.length, 1, "second notify within the window must be throttled");
  assert.deepEqual(h.statuses.at(-1), ["degradation", "fetch: downgrade L3->L2 (429)"]);
});

test("malformed sink lines are skipped without throwing and do not disturb valid ones", async (t) => {
  const { sink } = sandbox(t);
  const h = await boot(t, {
    sink,
    content: [
      "not json at all",
      '{"from":"L4"}',
      "[1,2,3]",
      "",
      '{"producer":"fetch","from":"L4","to":"L3","reason":"429","latency_ms":10,"exit":0}',
      '{"to":"L1"}',
      "",
    ].join("\n"),
  });

  assert.deepEqual(h.statuses, [["degradation", "fetch: downgrade L4->L3 (429)"]]);
  assert.equal(h.notifies.length, 0, "priming must never notify about historic events");

  fs.appendFileSync(sink, '}{oops\nstill not json\n');
  await sleep(POLL_MS * 4);

  assert.deepEqual(h.statuses, [["degradation", "fetch: downgrade L4->L3 (429)"]]);
  assert.equal(h.notifies.length, 0);
});

test("web_search observer notifies on a 429 marker only, throttled per reason", async (t) => {
  const { sink } = sandbox(t);
  const h = await boot(t, { sink });

  const result = await h.emit("tool_execution_end", { toolName: "bash", result: "Error: 429 Too Many Requests" });
  assert.equal(result, undefined, "the observer must return nothing");
  assert.equal(h.notifies.length, 0, "non-web_search tools are ignored");

  await h.emit("tool_execution_end", {
    toolName: "web_search",
    result: { content: [{ type: "text", text: '{"results":[{"title":"clean"}]}' }] },
  });
  assert.equal(h.notifies.length, 0, "a clean web_search result must not notify");

  await h.emit("tool_execution_end", { name: "web_search", output: "Exa API error: 429 Too Many Requests" });
  assert.deepEqual(h.notifies, [["web_search degraded (429)", "warning"]]);

  await h.emit("tool_execution_end", { tool: { name: "web-search" }, result: "cooldown active for this key" });
  assert.equal(h.notifies.length, 1, "a second hit inside the window is throttled");

  assert.equal(h.statuses.length, 0, "the observer never touches the footer");
});

test("a missing sink never throws and never notifies", async (t) => {
  const { dir } = sandbox(t);
  withEnv(t, {
    FETCH_EVENTS_SINK: path.join(dir, "absent", "degradation.jsonl"),
    DEGRADATION_STATUS_POLL_MS: POLL_MS,
  });
  const h = harness();
  mod.default(h.pi);

  await assert.doesNotReject(() => h.emit("session_start", {}));
  await sleep(POLL_MS * 4); // let the poller hit the missing path repeatedly

  assert.equal(h.notifies.length, 0);
  assert.equal(h.statuses.length, 0);
  assert.equal(await h.emit("tool_execution_end", { toolName: "web_search", result: "429" }), undefined);
});

test("session_start adopts a non-empty sink silently and truncates what it surfaces", async (t) => {
  const { sink } = sandbox(t);
  const longReason = `rate-limited-${"x".repeat(400)}`;
  const h = await boot(t, { sink, content: `${JSON.stringify(event({ reason: longReason }))}\n` });

  assert.equal(h.notifies.length, 0);
  assert.equal(h.statuses.length, 1);
  const [key, text] = h.statuses[0];
  assert.equal(key, "degradation");
  assert.ok(text.length <= 160, `surfaced text must be truncated, got ${text.length} chars`);
  assert.ok(text.startsWith("fetch: downgrade L4->L3 (rate-limited-"));
  assert.ok(text.endsWith("~"));
});
