# Mobile data boundary — whitelist / blacklist for device facts

> **PROPOSED 2026-11-12, pending human approval — not yet normative.**
>
> Nothing on this page is a rule yet. It is a proposal from a mobile-analysis
> session, written down so it can be approved, narrowed or dropped as one
> object. Until the owner approves it, the binding text on publishing
> discipline is [publish-redaction-rules.md](publish-redaction-rules.md) and
> the privacy rule in
> [mobile-hardware-reference.md](../guides/mobile-hardware-reference.md)
> ("model + role + OS only"). This page is written as a proposal in every
> section; the only imperative text on it is inside the fenced *Proposed rule*
> block in §3, and even that block is a proposal.

## 0. Why this page is proposed, not decided

Two questions arrived from the same work and neither has a ruling today:

1. **What may leave the device at all?** The existing guidance is a one-line
   firewall ("model + role + OS only") that was enough while the phone was a
   notification sink. An edge executor holds more facts — ABI, SoC, ROM build,
   USB class IDs, host udev rules, adb state — and a one-liner cannot sort them.
2. **What may reach a model?** Every agent flow here sends repository text and
   command output to an inference endpoint. A "zero data retention" (ZDR)
   endpoint promises not to store the prompt; it cannot promise not to *log*,
   *route* or *process* it for the vendor's own safety purposes, and the
   promise is not something this homelab can verify from the outside.

The proposal answers both with one split (whitelist / blacklist) and two
consequences (§3). It is deliberately narrow: it governs **device facts**, not
credentials. Credentials are already covered unconditionally — no secret of
this homelab enters an LLM prompt, a doc, a commit or a device, and ZDR does
not change that.

## 1. Whitelist — facts that may be used, published and prompted

Shape, class and configuration. None of these identify *this unit* or reach it
over a network; all of them describe a product or a policy.

- Product identity: model code and brand (`WDY-LX3` / HONOR), marketing name.
- SoC and platform class: `mt6765` / MediaTek Helio G36, CPU architecture
  (`arm64-v8a`), GPU *class* (`no Adreno`, `Mali-class`, `Adreno`).
- OS shape: Android version, ROM family (MagicOS/OneUI/MIUI), API level.
- Host-side configuration text that contains no values: udev rule filenames
  (`51-honor.rules`), USB **vendor/class IDs**, `MODE` strings, adb server
  ports when they are defaults.
- Verdicts: `on`/`off`, `works`/`does not work`, `applied`/`failed`,
  `enumerated once then dropped`. A verdict is the deliverable; see §4.
- Anything already in a public product page or upstream repository the device
  vendor publishes.

## 2. Blacklist — facts that never reach an LLM, ZDR or not

These are per-unit identifiers or live-network values. The rule is not "redact
before sending"; it is **do not collect, do not paste, do not prompt**. A ZDR
endpoint is still a third party, and a value that was never sent cannot be
retained, logged or subpoenaed.

- Hardware/line identifiers: serial number, IMEI/MEID, ICCID, SIM or phone
  number, device fingerprint, build fingerprint string.
- Network identifiers: Wi-Fi/Bluetooth MAC addresses, tailnet IPs and node
  names, LAN IPs, the device's public address, DHCP leases, SSIDs of private
  networks.
- Authentication material of any kind: adb keys, tokens, cookies, session
  blobs, ntfy topic tokens, SSH private keys, backup passphrases. This is
  already unconditional elsewhere; it is restated here only because a phone is
  the easiest place in the homelab to leak a token by accident.
- Screenshots, screen recordings and dumps that contain any of the above, even
  partially — a screenshot is a transcript of the blacklist.
- Free-form files pulled off the device (`logcat`, `dumpsys`, backups). A file
  is not a fact you audited; it is a haystack that has to be read before it can
  be sorted, and the read is the leak.

## 3. The two consequences

### 3.1 ZDR is a boundary, not a setting

ZDR is worth having and worth nothing as a control: it is a vendor promise
about retention, verified by contract, not by anything this repo can measure.
So the proposal does not treat "the endpoint is ZDR" as permission to send
device facts — the wire is treated as public regardless. Practical reading:
sorting happens **before** the prompt (whitelist/blacklist), not inside it.

### 3.2 Publication is verdict-only

A doc, a commit, a PR body, a TIL or a task Log line publishes the **result**,
never the raw value: "USB enumerated once then dropped", not the identifier it
enumerated as. This keeps the research value (the finding) while leaving the
unit unidentifiable. It also means a reader can never reconstruct a blacklist
value from a published verdict plus one local command.

### Proposed rule (proposal only — not yet normative)

```text
PROPOSED RULE — mobile device facts (2026-11-12, pending approval)

W1  Device facts MUST be classified whitelist (§1) or blacklist (§2) before
    they are written to a doc, a commit, a PR body, a task Log or a prompt.
W2  Blacklist facts MUST NOT be sent to any LLM, including ZDR endpoints,
    and MUST NOT be committed to this repository in any form, including
    screenshots, logcat excerpts and summaries that carry them.
W3  Publication MUST carry verdicts only (on/off, works/does not work),
    never the raw identifier behind the verdict.
W4  When a needed fact is not classifiable, treat it as blacklist until the
    owner classifies it.
W5  This rule governs device facts only; credentials remain governed by the
    unconditional no-secret-in-prompt/no-secret-in-doc rule, which ZDR never
    relaxes.
```

## 4. How a verdict is written

| Instead of (blacklist) | Write (verdict) |
| --- | --- |
| the IMEI / serial the tool printed | "device identity present; not recorded" |
| the MAC or tailnet IP it connected from | "enumerated on the tailnet; address not recorded" |
| the `logcat` slice that showed the crash | "process died after screen-off; cause not measured" |
| the token value in the request | "request authenticated; token not printed" |
| the SSID of the network it was tested on | "tested on the private Wi-Fi; SSID not recorded" |

## 5. Relation to existing guidance (proposal does not replace it)

| Surface | Status |
| --- | --- |
| [publish-redaction-rules.md](publish-redaction-rules.md) | Binding. FORMA/MATERIAL split for cluster and secret material; this proposal extends the same *shape-not-value* reading to device facts and adds nothing contradicting it. |
| [mobile-hardware-reference.md](../guides/mobile-hardware-reference.md) | Binding. "Model + role + OS only" is the current privacy firewall; §1 of this proposal is that line, expanded into a sortable list. |
| [hardware-inventory.md](../guides/hardware-inventory.md) | Binding. Single owner of the measured device row; this proposal adds no facts to it. |
| `odd/tasks/waydroid.md` | Unaffected. Banking/fintech (BASIC-only, NOGO evasion) carries its own constraints; this proposal does not extend or relax them. |

## 6. Open questions before approval

1. **Where does the whitelist live once approved?** Options: this page stays the
   SSOT; or its §1/§2 fold into `publish-redaction-rules.md` (one redaction
   page, one split) and this file retires. Folding avoids a second list that
   can rot; keeping it separate keeps cluster material and device material
   apart. **Undecided.**
2. **Is a device fingerprint ever allowed in a private, uncommitted note?** The
   proposal says no — "private" is a property of intent, not of storage, and a
   note that exists can be pasted. **Undecided**; the current text is the
   stricter reading.
3. **Screenshots** are the common way to show a phone result. §2 proposes
   banning any that carry a blacklist value, which in practice bans almost all
   of them. Alternative: allow screenshots cropped to the app surface with the
   status bar removed. **Undecided**, and it is the question most likely to
   need a practical carve-out.
4. **Who approves** — whether this needs the same approval path as a convention
   (which would make it normative and require an ADR reference) or an owner
   "approved" line in the header is enough for a scope this narrow.
