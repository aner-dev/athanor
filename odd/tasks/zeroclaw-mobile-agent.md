Objective: Phone-as-client agent loop (ntfy + gateway first, Matrix later) on always-on host with opencode Go provider. Branch: feat/zeroclaw-mobile-agent. Delivery: host-side config + convention rows + human ceremonies, phased.
Status: Active. Date: 2026-11-11 (last Status change).
Lane: none (no manifests at all, host config + docs + human phone steps only).

## Specs
S1: Phase 1 is ntfy + gateway. Phone stays a thin client; agent runs on the host. Constraint: no new accounts in phase 1 (ntfy already subscribed, gateway pairing over tailnet).
S2: Provider is opencode Go (first-class ZeroClaw slot, OpenAI-compatible). Same models as gentle-dot's defaultProvider; key stays in its existing home, referenced by name only, never printed or duplicated onto the phone.
S3: No Signal ("no confio tanto en signal, creo que no lo usare"). Matrix stays PENDING/deferred (operator may install Element); extension later is config-only (one more `[channels.*]` instance on the same daemon, no rebuild).
S4: Install is automated, not a manual clone: `yay -S zeroclaw-bin` (0.8.7 prebuilt, AUR; watch the zeroclawlabs rename in flight). The stale `~/zeroclaw` 0.1.7 clone retires once the package works. Config schema migrates 3→4.
S5: Gateway binds the tailnet interface (tunnel provider none; Headscale is the tunnel), pairing required, supervised autonomy + command policy; destructive phone-issued mutations wait for in-chat approval (no approver primitive exists yet — defining it is part of this work).
S6: Phone prerequisites are human lanes: Honor re-enroll on tailnet (last census offline), Doze proof, ntfy command-topic subscribe. Checks: evidence by effect per lane.
S7: A phone→host intake does not exist (phone is `ro` today; needs a new `wo` publisher user + command topic + host subscriber with registry rows per `ntfy-topics-and-auth.md` convention §4). Termux census/ROI stays pending and out of phase 1.

## Tasks
T1: Refresh install via yay + schema 3→4 + retire manual clone. Route: inline (single host pkg; writer trigger does not fire). Status: blocked — 0.8.7-1 built ok in ~/.cache/yay, `sudo` install interactive-blocked; `cron` section malformed confirms migrate pending; retire of ~/zeroclaw (0.1.7) deferred until 0.8.7 live.
T2: Provider opencode Go slot + verify model list against live endpoint. Route: inline (config names only). Status: in_progress — base `https://opencode.ai/zen/go/v1` + env `OPENCODE_API_KEY` confirmed (usage URL `.../zen/go/v1/usage`, provider family `opencode` w/ alias `opencode-zen`); slot `[providers.models.opencode.*]` + `uri` override pending `zeroclaw config migrate`.
T3: Gateway on tailnet + pairing + supervised policy. Route: inline. Status: pending (evidence: port 42617, host 127.0.0.1, allow_public_bind=false, pairing required; tailnet Honor offline 8d).
T4: Command topic + phone `wo` user + host subscriber + registry rows. Route: delegated-direct (writer). Status: pending.
T5: Phone lanes (re-enroll, Doze, subscribe) verified by effect. Route: inline-human. Status: pending.
T6: Matrix extension design (deferred; config-only when activated). Route: inline. Status: pending (deferred).

## Log
L1: "necesito un agente en mi celular, la `mobile -> gentle-shell agentic harness integration` seria algo INCREIBLE de setupear. analicemos como podemos hacerlo. mi mente: 'zeroclaw' es the way to go, tiene incluso termux integration (pero esta en beta). lanza scouters y explorá"
L2: "quiero usar opencode Go de provider"
L3: "no confio tanto en signal, creo que no lo usare, parece ser no optimo por ahora, matrix esta pending, aunque puedo instalarme element y/o algun matrix integration. es mejor empezar con ntfy + gateway y despues 'extenderlo' a matrix y/o demas es facil relativametne?"
L4: 2026-11-11 execution evidence — cargo zeroclaw 0.8.5 live, yay zeroclaw-bin 0.8.7-1 built-not-installed (sudo TTY block); config schema_version=3 + cron malformed → migrate required; gateway 42617/127.0.0.1/pairing-on; Honor X6a+ offline 8d; ntfy §4 runbook + both registry tables located (observability-stack.md:137-142, ntfy README:218-224).
