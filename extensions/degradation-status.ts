/**
 * degradation-status — Tier 2 delivery for the degradation event bus (S1, S5).
 *
 * Reads the agnostic JSONL sink (`$FETCH_EVENTS_SINK`, else
 * `$XDG_STATE_HOME/agent-events/degradation.jsonl`, else
 * `~/.local/state/agent-events/degradation.jsonl`) and surfaces each new
 * `{ts, producer, from, to, reason, latency_ms, exit}` event in the TUI footer
 * (`ui.setStatus`) plus one throttled warning (`ui.notify`, at most 1 per
 * reason per 5 min — the bell must not ring per call).
 *
 * It also observes `tool_execution_end` for `web_search` and surfaces a
 * rate-limit / cooldown marker found in the finalized result. Read-only by
 * construction: no handler returns a value, mutates the event, or throws.
 *
 * Dependency-free by contract: `import type` of the SDK is erased at runtime,
 * and every other import is a node builtin. Use `import type { ... }` (not the
 * inline `import { type ... }` form) — the inline form is erased to an empty
 * `import {} from "..."` and still resolves the package, which breaks any host
 * that loads this file without the SDK present (e.g. `node --test`).
 *
 * Every surfaced string is truncated to 160 chars. The contract for the sink is
 * codes/hashes only, but truncation keeps a misbehaving producer from pushing
 * prompt text or PII into the footer.
 */

import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import * as fs from "node:fs";
import * as os from "node:os";
import * as path from "node:path";

const STATUS_KEY = "degradation";
const NOTIFY_THROTTLE_MS = 5 * 60 * 1000;
const MAX_SURFACED_CHARS = 160;
const SCAN_CAP_CHARS = 4096;
const DEFAULT_POLL_MS = 5000;
const MIN_POLL_MS = 16;
const WEB_SEARCH_RE = /^web[-_]?search$/i;
const MARKER_RE = /429|rate.?limit|cooldown|providers used/i;

/** One sink event (S1 schema), normalized: only the fields we surface. */
export interface DegradationEvent {
  producer: string;
  from: string;
  to: string;
  reason: string;
  latencyMs?: number;
}

/** The slice of `ExtensionContext` this extension touches. */
interface UiLike {
  setStatus?: (key: string, text?: string) => void;
  notify?: (text: string, level?: string) => void;
}

interface CtxLike {
  ui?: UiLike;
}

interface SinkScanState {
  path?: string;
  offset: number;
  mtimeMs: number;
}

/** Truncate any string that reaches the TUI. */
export function trunc(value: unknown, max = MAX_SURFACED_CHARS): string {
  const str = typeof value === "string" ? value : String(value ?? "");
  return str.length > max ? `${str.slice(0, max - 1)}~` : str;
}

/** Resolve the sink path from env, never throwing. */
export function resolveSinkPath(env: Record<string, string | undefined> = process.env): string {
  const explicit = (env.FETCH_EVENTS_SINK ?? "").trim();
  if (explicit) return explicit;
  const stateHome = (env.XDG_STATE_HOME ?? "").trim();
  const base = stateHome || path.join(os.homedir(), ".local", "state");
  return path.join(base, "agent-events", "degradation.jsonl");
}

/** Poll cadence; `DEGRADATION_STATUS_POLL_MS` exists so tests need not wait 5s. */
export function pollIntervalMs(env: Record<string, string | undefined> = process.env): number {
  const raw = Number.parseInt(String(env.DEGRADATION_STATUS_POLL_MS ?? ""), 10);
  return Number.isFinite(raw) && raw >= MIN_POLL_MS ? raw : DEFAULT_POLL_MS;
}

/** Parse one sink line, returning null for anything malformed (never throws). */
export function parseSinkEvent(line: unknown): DegradationEvent | null {
  if (typeof line !== "string") return null;
  const trimmed = line.trim();
  if (!trimmed) return null;
  let raw: unknown;
  try {
    raw = JSON.parse(trimmed);
  } catch {
    return null;
  }
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) return null;
  const rec = raw as Record<string, unknown>;
  const from = typeof rec.from === "string" ? rec.from.trim() : "";
  const to = typeof rec.to === "string" ? rec.to.trim() : "";
  if (!from || !to) return null;
  const reason = typeof rec.reason === "string" && rec.reason.trim() ? rec.reason.trim() : "unknown";
  const producer = typeof rec.producer === "string" && rec.producer.trim() ? rec.producer.trim() : "fetch";
  const latencyMs =
    typeof rec.latency_ms === "number" && Number.isFinite(rec.latency_ms) ? rec.latency_ms : undefined;
  return { producer, from, to, reason, latencyMs };
}

/** The one human line used by both the footer and the notification. */
export function formatEventLine(event: DegradationEvent): string {
  return trunc(`${event.producer}: downgrade ${event.from}->${event.to} (${event.reason})`);
}

/** Footer line plus measured latency (the reason to look at the clock). */
export function formatNotifyLine(event: DegradationEvent): string {
  const base = formatEventLine(event);
  if (typeof event.latencyMs !== "number") return base;
  return trunc(`${base} ${Math.round(event.latencyMs)}ms`);
}

/** First rate-limit marker in a bounded scan of `text`, or null. */
export function firstMarker(text: unknown): string | null {
  if (typeof text !== "string" || !text) return null;
  const match = MARKER_RE.exec(text.slice(0, SCAN_CAP_CHARS));
  return match ? trunc(match[0].toLowerCase()) : null;
}

/** Best-effort tool name across the event shapes the harness may send. */
export function toolNameOf(event: unknown): string {
  if (!event || typeof event !== "object") return "";
  const rec = event as Record<string, unknown>;
  for (const key of ["toolName", "tool_name", "name", "tool"]) {
    const value = rec[key];
    if (typeof value === "string" && value.trim()) return value.trim();
    if (value && typeof value === "object") {
      const nested = (value as Record<string, unknown>).name;
      if (typeof nested === "string" && nested.trim()) return nested.trim();
    }
  }
  return "";
}

/**
 * Collect candidate result text from a finalized tool event. Deliberately
 * whitelists result-bearing keys only: arguments/inputs (prompt text, search
 * queries) are never scanned, let alone surfaced.
 */
const RESULT_KEYS = ["result", "output", "content", "text", "stdout", "stderr", "error", "message"];
export function resultTextOf(event: unknown, depth = 0): string {
  if (typeof event === "string") return event.slice(0, SCAN_CAP_CHARS);
  if (depth > 4) return "";
  if (Array.isArray(event)) {
    let out = "";
    for (const item of event) {
      out += resultTextOf(item, depth + 1);
      if (out.length >= SCAN_CAP_CHARS) break;
    }
    return out.slice(0, SCAN_CAP_CHARS);
  }
  if (!event || typeof event !== "object") return "";
  const rec = event as Record<string, unknown>;
  let out = "";
  for (const key of RESULT_KEYS) {
    if (!(key in rec)) continue;
    out += resultTextOf(rec[key], depth + 1);
    if (out.length >= SCAN_CAP_CHARS) break;
  }
  return out.slice(0, SCAN_CAP_CHARS);
}

/** Read the not-yet-consumed, complete lines of the sink. Never throws. */
export function readNewSinkLines(sinkPath: string, state: SinkScanState): string[] {
  let stat: fs.Stats;
  try {
    stat = fs.statSync(sinkPath);
  } catch {
    return [];
  }
  if (!stat.isFile()) return [];
  if (stat.size === state.offset && stat.mtimeMs === state.mtimeMs) return [];
  if (stat.size < state.offset) state.offset = 0; // truncated or rotated
  state.mtimeMs = stat.mtimeMs;
  const length = stat.size - state.offset;
  if (length <= 0) {
    state.offset = Math.max(0, stat.size);
    return [];
  }
  const buffer = Buffer.allocUnsafe(length);
  let read = 0;
  try {
    const fd = fs.openSync(sinkPath, "r");
    try {
      read = fs.readSync(fd, buffer, 0, length, state.offset);
    } finally {
      fs.closeSync(fd);
    }
  } catch {
    return [];
  }
  const chunk = buffer.subarray(0, read).toString("utf8");
  const lastNewline = chunk.lastIndexOf("\n");
  if (lastNewline < 0) return []; // partial line mid-append: wait for the newline
  const complete = chunk.slice(0, lastNewline);
  state.offset += Buffer.byteLength(complete, "utf8") + 1;
  return complete.split("\n");
}

export default function degradationStatus(pi: ExtensionAPI): void {
  if (!pi || typeof pi.on !== "function") return;

  const state: SinkScanState = { offset: 0, mtimeMs: -1 };
  const notifyTimes = new Map<string, number>();
  const ctxRef: { current: CtxLike | undefined } = { current: undefined };
  let timer: ReturnType<typeof setInterval> | undefined;

  const setStatus = (ctx: CtxLike | undefined, text: string): void => {
    try {
      ctx?.ui?.setStatus?.(STATUS_KEY, trunc(text));
    } catch {
      /* a footer that cannot update must never break a session */
    }
  };

  const shouldNotify = (reason: string): boolean => {
    const now = Date.now();
    const previous = notifyTimes.get(reason) ?? 0;
    if (previous && now - previous < NOTIFY_THROTTLE_MS) return false;
    notifyTimes.set(reason, now);
    return true;
  };

  const notify = (ctx: CtxLike | undefined, text: string, reason: string): void => {
    try {
      if (!shouldNotify(reason)) return;
      ctx?.ui?.notify?.(trunc(text), "warning");
    } catch {
      /* notification is best-effort */
    }
  };

  /** Baseline: adopt existing content silently, surface only its last event. */
  const prime = (ctx: CtxLike | undefined): void => {
    try {
      state.path = resolveSinkPath();
      state.offset = 0;
      state.mtimeMs = -1;
      const lines = readNewSinkLines(state.path, state);
      const events: DegradationEvent[] = [];
      for (const line of lines) {
        const event = parseSinkEvent(line);
        if (event) events.push(event);
      }
      const last = events[events.length - 1];
      if (last) setStatus(ctx, formatEventLine(last));
      // Drain whatever still sits past the last newline so the poller starts clean.
      try {
        const stat = fs.statSync(state.path);
        state.offset = stat.size;
        state.mtimeMs = stat.mtimeMs;
      } catch {
        /* sink disappeared between reads: keep the drained offset */
      }
    } catch {
      /* an unreadable sink must never break session start */
    }
  };

  const poll = (): void => {
    const ctx = ctxRef.current;
    if (!ctx) return;
    try {
      state.path = state.path ?? resolveSinkPath();
      const lines = readNewSinkLines(state.path, state);
      for (const line of lines) {
        const event = parseSinkEvent(line);
        if (!event) continue;
        setStatus(ctx, formatEventLine(event));
        notify(ctx, formatNotifyLine(event), event.reason);
      }
    } catch {
      /* polling is a pure observer: one bad tick must not kill the timer */
    }
  };

  const startPoller = (): void => {
    if (timer) clearInterval(timer);
    try {
      timer = setInterval(poll, pollIntervalMs());
      // Do not hold the process open on the poller alone (matters for hosts and tests).
      (timer as unknown as { unref?: () => void }).unref?.();
    } catch {
      /* no timers in this host: the extension degrades to session_start only */
    }
  };

  pi.on("session_start", async (_event: unknown, ctx: unknown) => {
    try {
      ctxRef.current = (ctx ?? undefined) as CtxLike | undefined;
      prime(ctxRef.current);
      startPoller();
    } catch {
      /* never let the observer break session start */
    }
  });

  pi.on("tool_execution_end", async (event: unknown, ctx: unknown) => {
    try {
      ctxRef.current = ((ctx ?? ctxRef.current) ?? undefined) as CtxLike | undefined;
      const name = toolNameOf(event);
      if (!name || !WEB_SEARCH_RE.test(name)) return;
      const marker = firstMarker(resultTextOf(event));
      if (!marker) return;
      notify(ctxRef.current, `web_search degraded (${marker})`, "web_search");
    } catch {
      /* pure observer: never throws, never returns a value, never mutates */
    }
  });
}
