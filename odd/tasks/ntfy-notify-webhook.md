# ntfy notify webhook — test OpenRouter → ntfy integration and configure alert

**Parent:** odd/tasks/ntfy-feat.md (T0‑T2 of the ntfy feat)

**Goal:** Verify that the ntfy topic is reachable and set up an OpenRouter webhook to send usage alerts to the ntfy topic, enabling automated spend notifications.

**Steps:**
1. Confirm the ntfy pod is Running and the topic <TU_TOPIC> exists (replace with actual topic name, e.g. homelab-alerts).
2. Test the endpoint: `curl -s -d "🧪 Test OpenRouter→ntfy" https://ntfy.sh/<TU_TOPIC>` should return 200 and deliver the message to your ntfy client.
3. In OpenRouter UI → Settings → Notifications → Add webhook with URL `https://ntfy.sh/<TU_TOPIC>` and select events `usage_limit_reached` and `daily_spend_limit_reached`.
4. Save and verify that a test alert (if available) is received.
5. Document the chosen topic in `docs/conventions/llm-usage-tracking.md` under the Notification Integration section.

**Verification:**
- After configuring, trigger a dummy alert (e.g., temporarily lower the spend limit) and confirm receipt via ntfy.
- No manifest changes required; this is a runtime configuration task.

**Notes:**
- This task is dependent on the ntfy pod being Ready (feat/ntfy worktree merged and deployed).
- If the topic does not exist, create it first in ntfy.sh (visiting the URL creates it).

**Links:**
- Spec: ntfy-feat (overall ntfy feature adoption)
- Related: odd/tasks/ntfy-fix.md (alerting receiver setup)
