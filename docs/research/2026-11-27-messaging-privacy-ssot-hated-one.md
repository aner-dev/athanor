# Messaging privacy, ranked — the LINDDUN source of truth and what it says about this homelab

We own a messaging relay. That makes an external ranking of messaging *providers* useful and
dangerous in equal measure: useful because it names the threats in a checkable way, dangerous
because it scores the thing a provider does to you, while here **we are the provider**. This
document transcribes the source, preserves its methodology, and then grades this homelab's pipeline
against it — including the places where the source's axes invert.

## 1. Source and how to reproduce the transcription

| Field | Value |
|---|---|
| Title | *What is the most private messenger? I ranked every messaging app!* |
| Channel | The Hated One |
| Length | 14:50 |
| URL | <https://www.youtube.com/watch?v=fkjY1usppkM> |

`fetch_content` cannot retrieve it without a Google session or `GEMINI_API_KEY`. The pipeline that
works here is `yt-dlp` with an explicit player client, because the default client fails the `n`
challenge:

```sh
yt-dlp --skip-download --write-auto-subs --sub-langs "en.*" --sub-format vtt \
  --extractor-args "youtube:player_client=android,web_safari,tv" \
  -o hated-one "https://www.youtube.com/watch?v=fkjY1usppkM"
```

Then strip the `WEBVTT` header, the timestamp lines and the duplicated rolling caption lines:
27.7 KiB of VTT collapses to **2,743 words**. A second language in the same run returned HTTP 429,
so the pipeline fetches one language per invocation.

**Grade of this source: E3** under `~/sysadmin/docs/conventions/anonymity-threat-model.md` — a
secondary source, useful for its *method*, not evidence for any provider's behaviour. Every claim
below is attributed to the video; nothing here is measured by us.

## 2. The methodology, which is the actual contribution

The video scores every messenger against **LINDDUN**, seven privacy threats:

**linkability · identifiability · non-repudiation · detectability · data disclosure · unawareness ·
non-compliance**

Each threat is subdivided into three vectors — **account** (credentials and authentication),
**usage** (metadata collected or exposed by the app), **service** (what the provider retains and
how it uses it) — and each messenger scores **+3** if it mitigates all three vectors, **−3** if it
introduces exposure.

This is a stronger frame than a feature checklist because it scores *properties*, not buttons. It is
also the frame that exposes the weakness of ranking providers when you are one.

## 3. The ranking, as the source states it

Bottom to top, with the source's own reasons.

| Rank | App | The source's reason |
|---|---|---|
| worst | SMS | "less secure and private in literally every category" |
| | iMessage | not E2EE by default; E2EE needs Advanced Data Protection *and* every correspondent to enable it |
| | Slack | "a workplace surveillance tool and nobody should treat it as private ever" |
| | Telegram | no default E2EE in 1:1, none at all in groups — "double strike" |
| | RCS | only improvement over SMS is default E2EE; fails every other threat |
| | Viber · WhatsApp · Facebook · Discord | E2EE present, but they "track you to serve you ads"; Discord encrypts calls but not chats |
| | Wire | "pretty good, but its function is mostly designed for enterprise use" |
| | Matrix | "Good for communities, not the best for private chats" |
| 6–5 | **Signal**, **Session** | "trade blows": Signal has mature advanced encryption; Session needs no phone number, so it resists identifiability and detectability better |
| 4 | Threema | paid only, no free option |
| 3 | **SimpleX** | "a category of no compromises… Encryption features are unparalleled, accounts are anonymous unless made identifiable with user consent. You can hide from almost anything except for the fact that you're using it." |
| 2–1 | **Briar**, **Cwtch** | Tor by default, no central servers, nothing to collect; Briar works over Bluetooth and Wi-Fi "even if you shut down the whole internet" |

## 4. The three findings that matter to us

**4.1 Decentralisation is what earns SimpleX its second linkability point.**

> "Simplex and Session are both sufficiently decentralized. They are therefore more resilient to
> metadata surveillance even if spies and hackers broke into their companies. So they'll each get
> two points."

The property credited is *resilience to a provider compromise*. Self-hosting is the strongest form
of that property available to an individual: there is no company to break into.

**4.2 Detectability is SimpleX's strike, and no design choice of ours removes it.**

> "by default, their traffic goes through the regular internet. So the fact that you're using them,
> when, where, how often, how long, and with whom is exposed out there for internet providers,
> hackers, and spies."

And the footnote that matters most here:

> "There is one caveat for both Session and SimpleX. They're both trying to obfuscate their metadata
> path with their own decentralized networks… Neither of these networks are as mature and well-audited
> as the Tor network. The fact that you use either of them is still detectable, and advanced
> adversaries could still perform correlation attacks quite easily on these young decentralized
> networks."

**4.3 The top of the ladder is Tor, not decentralisation.**

> "Only Briar and Cwtch get the perfect score on this. When you use them, only the fact that you're
> connected to the Tor network is revealed, but nothing else."

## 5. Applied to this homelab — where the axes invert

### 5.1 What our relay actually buys, in the source's terms

| LINDDUN threat | What our relay changes | Honest grade |
|---|---|---|
| Linkability (account) | nothing: addresses are anonymous by protocol, on any relay | unchanged from SimpleX's baseline |
| Linkability (service) | removes the provider compromise path entirely | **the strongest form** of the property in §4.1 |
| Data disclosure | we hold the ciphertext instead of a third party; client-side E2EE means we cannot read it | **E0** — verifiable by anyone, per R7 |
| Detectability | **worse**: one endpoint, one operator, one log store | the source's strike stands, and our design sharpens it |
| Non-repudiation | nothing | unchanged |
| Unawareness / non-compliance | there is no policy to read; there is an operator to ask | not gradeable, and that is the point |

### 5.2 The non-obvious trade: custody bought, metadata mixing sold

The source credits SimpleX's *public* network because traffic mixes across relay operators. **A
private single-node relay removes that mixing property and adds custody instead.** Anyone observing
the endpoint sees one operator; anyone asking sees us — not a provider with a policy and a lawyer.

So the correct claim is narrow and should be written exactly this way: *the relay improves control
and availability, and it makes a provider compromise impossible; it does not improve anonymity, and
against an observer with access to this host or its logs it is strictly worse than the public
network.*

### 5.3 Out of scope by construction — do not score it

The anonymity harness excludes services anchored to legal identity — a domain with billing, a host,
DNS. This relay is one. **No anonymity claim may be made for it in either direction**: not a pass,
and not a failure. Its register entry would be `unknown` on every threat by design, which is the
honest verdict and not a defect. Governed instead by ADR-003/013 and the host credential standard.

### 5.4 Where the source would change our plan

- **If anonymity of the friend link ever becomes a requirement**, the answer is the top of this
  ladder — Tor, i.e. the Briar/Cwtch class — and **not** either option we considered: public
  exposure makes the endpoint more visible, and a single-node tailnet concentrates it. Cwtch is the
  Go implementation with no servers; that would be a separate project with its own ADR.
- **Matrix stays undeployed for personal messaging.** The source's line — "good for communities, not
  the best for private chats" — independently matches what `odd/tasks/matrix-predeploy-audit.md`
  concluded before any of this.
- **Session is client-only, never infrastructure.** It ties with Signal at 5–6 and, unlike SimpleX,
  offers no self-hosting of transport. Using it costs an install and one more identity; it buys the
  onion-routed path the source values.
- **Signal remains the "normies" bridge** — the source's own suggested posture: keep the hardcore
  channel for people who will install it, and use a widely adopted app for everyone else. This
  matches `docs/til/2026-11-26-transport-per-job.md`: choose the transport per job.

### 5.6 The pipeline as a whole, graded the same way

Every layer we run, and what it contributes against the source's threats. "Custody" is ours; the
LINDDUN property is the one it improves or worsens.

| Layer | Component | What it is | LINDDUN property |
|---|---|---|---|
| Transport, store-and-forward | SimpleX SMP at `192.168.100.246` | our relay; holds every queue | **linkability-service ↑** (no provider to compromise), **custody ↑ (E0)** |
| File transport | SimpleX XFTP at `192.168.100.247` | our relay; 48 h retention, 5 GB quota | same, for bytes |
| Client | SimpleX phone profile + linked desktop | control-remote pair, same LAN | unchanged; the desktop adds no anonymity and no surface |
| Push | ntfy (`athanor-*`) | alerts and one-line text to the phone | detectability **unchanged**; it is a named service, reachable only on the tailnet |
| Reachability | headscale tailnet | the path friends would use | detectability **worse than public SimpleX**: one endpoint, one operator |
| Identity | Authelia | SSO for web UIs | out of the messaging path entirely |
| Clipboard and files, PC↔phone | KDE Connect (ADR-156) | host-plane bridge, no server | **not a messaging transport**; the source's model does not apply |
| Not deployed | Matrix (audited, never deployed), Session (client-only) | — | Matrix: "good for communities, not private chats"; Session: ties with Signal, no self-hosted transport |

The map's honest reading: **two layers improve custody, one worsens metadata mixing, and none
changes anonymity.** That is the shape of what we built, and it is why §5.2 says the claim must stay
narrow.

### 5.5 What not to copy from the source

It scores **providers**. Three of its axes lose meaning when you are the provider: "service" becomes
your own operational choice, "non-compliance" becomes your own conduct, and "unawareness" becomes
your own documentation. Reusing the table as if it graded us would be a category error — which is
why §5.1 asks what our relay *changes*, not what score it would get.

## 6. Declared unknowns

1. The video is a secondary source (E3). Its claims about SimpleX's and Session's networks are its
   assessment; none of them was measured here.
2. The ranking reflects the video's publication state (2026-06-08 by upload date). Any of these apps
   may have changed defaults since.
3. LINDDUN is applied here through the video's simplification (three vectors, ±3). The full LINDDUN
   pro methodology has finer categories that this document does not attempt.
4. Whether Tor-based messengers are usable as a daily driver at this operator's threat level is a
   separate question this document does not answer.

## References

- Source: <https://www.youtube.com/watch?v=fkjY1usppkM> (transcribed 2026-11-27, pipeline in §1).
- Threat frame and evidence grades: `~/sysadmin/docs/conventions/anonymity-threat-model.md`.
- The relay's own decision: `docs/adr/153-dedicated-per-service-ca-and-tailnet-static-vip.md`.
- Transport-per-job: `docs/til/2026-11-26-transport-per-job.md`.
- Bridge class and the clipboard separation: `docs/adr/156-workstation-phone-device-bridge-choice.md`.
- Exposure audit it feeds: `docs/research/simplex-relay-public-exposure-risk.md` (T2 of this lane).
