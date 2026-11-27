# ROMarr source policy — operator-owned catalog

Status: Active (T4, S4–S6). Schema consumer: T5's title selector. SSOT for
enablement: this document plus the machine-readable
[catalog](../../config/arr-stack/romarr/source-allowlist.json). Research in
[romarr-torrent-sources](../research/romarr-torrent-sources.md) is evidence,
not authority: it describes what the mechanism can represent, never what this
homelab admits.

## 1. Classes are representable; enablement is an operator decision

The catalog carries the full class surface: `own_media`, `purchase`,
`author_license`, `public_domain`, `magnet`, `torrent`, `usenet`, and
`plugin-id`. Representing a class is not admitting a source. Every endpoint is
class-level (`class://<class>`), or the `repo@ref` placeholder for a ROM Hub
plugin; no concrete provider, domain, or locator is registered by the agent.

**Enabling a concrete source is an operator decision recorded in this document
and reflected in the catalog.** The record needs the class, the concrete
endpoint or pinned `repo@ref`, the reason, and the date. For
`torrent-provider` candidates the operator also applies the five gates in
`docs/guides/torrent-provider-criteria.md`; the agent presents the filter and
fills no row.

For Resident Evil 1 (RE1, PS1, commercial), the only enabled classes are
`own_media` (owned disc plus reader and DAT) and `purchase` (storefront).
Magnet/Torrenting remains visible in the selector as a representable option but
stays disabled until the operator records a decision here. A locator is not a
grant: it identifies bytes, not who may distribute them. When the operator
enables a provider, the seed-obligation and domain enumeration are separate
operational costs, not side effects of a field flip.

## 2. Seccomp is mandatory

Third-party plugin code runs with the permissions of the ROMarr process. The
catalog sets `seccomp_required: true` and `allow_unsandboxed_plugins: false`
for every source; Linux seccomp must be operative. Setting
`ROMARR_ALLOW_UNSANDBOXED_PLUGINS=1` runs plugins without confinement — it is
**prohibited in production** and is not a filesystem allowlist. A plugin that
cannot run under seccomp stays disabled; the confinement is not relaxed to
make a source work.

## 3. FlareSolverr is a separate decision

`flaresolverr: "separate_decision"` means installing a plugin never implies a
bot-check solver. URL, cookies, and lifecycle are their own operator decision;
plugin subprocesses do not receive solver cookies or URLs. Re-enabling a source
does not enable FlareSolverr, and enabling FlareSolverr does not admit a source.

## 4. ROM Hub plugins, credentials, and verification boundaries

ROMarr installation and plugin installation are separate steps. A plugin adds
a source or a capability: only enabled plugins declaring `search` participate,
and only with a configured ROM Hub client. A metadata-only plugin is not game
search. Results pass through download client → import → DAT verification;
login to a remote catalogue does not open files restricted by their owners,
and every upstream can change, disappear, or restrict individual files.

Plugin credentials live in **ROM Hub** (external key store or keyring), never
in ROMarr settings, the plugin config, or git. A session login is not a
distribution grant.

DAT verification proves identity — size and CRC32 against the manifest — not
authorization. An immaculately verified copy can still be unauthorized; that
question is answered by the class and the operator's recorded decision, not by
the DAT result.

## 5. Single writer and the `verified/` boundary

This policy changes no byte path. ROMarr is a design reference for
[SDRL](../conventions/acquisition-sdrl.md) §5, never a dependency of the
acquisition path. ADR-129 names the DAT manager as the sole writer of
`media/games`; SDRL leaves admitted, verified artifacts in `verified/` and the
DAT manager publishes them from there. No catalog entry authorizes a second
writer or a direct write to `media/games`.

## 6. References

- [Catalog](../../config/arr-stack/romarr/source-allowlist.json) — consumed by T5.
- [ROMarr torrent-source research](../research/romarr-torrent-sources.md) — evidence only.
- [SDRL acquisition contract](../conventions/acquisition-sdrl.md) §5 — reference, never dependency.
- [ADR-129](../adr/129-arr-stack-games-leg.md) — single writer and `verified/` boundary.
