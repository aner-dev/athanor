# ADR-141: Miniflux Domain Profiles via One User and Hidden Categories

- **Status:** Proposed
- **Date:** 2026-11-23
- **Deciders:** Aner (operator decision recorded in `odd/tasks/rss-intelligence-program.md` L2)
- **Technical Domain:** Applications / Knowledge
- **Related ADRs:** ADR-071, ADR-119, ADR-126

## Context

Miniflux is the house RSS reader. After native Authelia OIDC was implemented, the remaining design question was how to support several reading domains without turning the default unread view into a mixed feed of politics, macroeconomics, cryptography, anime and manga. The operator wants global politics and economics as the default, with an anime/manga mode visited deliberately on some days.

Three implementation shapes were considered: multiple Miniflux instances, multiple Miniflux users inside one instance, and multiple categories inside one user. Miniflux has one global `BASE_URL`, one application instance, per-user feeds/categories and category-level `hide_globally`. It has no host-bound profile concept and no native WebSocket feed push. Authelia currently has one human identity (`authelia`) with the `admins` group; additional users would require editing the users payload in OpenBao and managing more identity state.

The decision concerns *reading domains*, not tenant separation. There is one operator, one brain, one browser session and one Miniflux database. Security isolation between different humans is not a requirement.

## Decision

Use **one Miniflux user and one Miniflux instance**. Model domains as categories in the config-as-code feed registry, and mark non-default domains with `hide_globally: true`.

1. The default user is the existing Authelia-backed Miniflux identity. Do not create extra Miniflux or Authelia users for reading domains.
2. Domain names are categories: `politics_diplomacy`, `macro_data_cb`, `crypto_digital_assets`, `security_advisories`, `anime_manga`, and future domains similarly.
3. `politics_diplomacy` and `macro_data_cb` are visible in the default view. `anime_manga` and other deliberate-reading domains use `hide_globally: true` so they do not pollute default unread.
4. The feed list is configuration: a versioned YAML registry in the homelab repo reconciled through the Miniflux API. The UI is for reading, starring and history review, not for owning the subscription list.
5. Starred/read/unread state remains user data in Miniflux and is never declared in the feed registry.
6. This ADR does not create a new ntfy topic or a standing agent publisher. Security advisory routing reuses ADR-071's existing topics: `athanor-system` for ordinary security/infrastructure advisories, `athanor-critical` for page-worthy ones, and `athanor-services` for app-specific ones. A standing agent publisher would require a separate architecture record under ADR-071/ADR-126.

## Considered Options

| Option | Verdict | Reason |
| --- | --- | --- |
| One user + categories + hidden non-default domains | **Accepted** | Highest functional value for one operator: separate reading domains without identity switching, duplicate feeds or duplicate state. Lowest maintenance and no new failure domain. |
| Multiple users in one instance | Rejected | Same application and DB, but adds Authelia users, per-user API keys, duplicated feeds/categories and login switching. No security boundary is gained because one human owns all domains. Hidden categories provide the needed separation with less state. |
| Multiple Miniflux instances, one per domain | Rejected | Operator explicitly does not want it. It duplicates `BASE_URL`, DB, OPML, OIDC client, proxy/ingress and backup surface for a reading-preference problem. Separation is real but operationally disproportionate. |
| Categories without `hide_globally` | Rejected | Anime/manga and other deliberate domains would appear in the default unread stream, defeating the requested decoupled experience. |
| Upstream host-bound profiles in Miniflux | Deferred | Attractive if one instance could bind hostname to profile/categories/theme, but the feature does not exist. It should be revisited via a new ADR/feature request only if hidden categories prove insufficient. |

## Consequences

### Positive

- The default unread view stays focused on politics and macroeconomics.
- Anime/manga and future deliberate domains are one click away without another login.
- One Authelia identity, one API key, one feed registry and one database remain authoritative.
- Reconciliation has a single writer: the repo; UI drift is detectable.
- No new alert topic or ADR is needed for ordinary advisory detection.

### Negative / Trade-offs

- Category hiding is a view-level boundary, not an authentication or storage boundary.
- Starred/read state is shared across domains because there is one user.
- A future requirement for different people or per-domain retention policies would invalidate this decision and require a new ADR.
- The operator cannot have a different `BASE_URL` or theme per domain inside one instance; that would require the deferred upstream feature or multiple instances.

## Related ADRs

- **ADR-119** — one Authelia identity plane; this ADR does not add another IdP or a second user class.
- **ADR-071** — alerts/notifications pipeline record; existing topics cover advisory routing.
- **ADR-126** — agent consumer legitimacy; a standing agent publisher would need a new architecture record before being allowed to post alerts.
