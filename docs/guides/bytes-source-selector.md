# Bytes source selector — T5 (S4, S9)

The selector answers one question: for a given title, which byte-source **classes** exist and which
are enabled by the operator's policy? The observable output is that selection. It does not choose a
provider, produce a magnet URI, or prove that any source can supply the title. Spec:
[bytes-source-selector](../../odd/tasks/bytes-source-selector.md); model and limits:
[ROMarr magnet/torrent research](../research/romarr-torrent-sources.md).

`scripts/bytes_source_selector.py` is read-only and stdlib-only. It reads a T4 policy and prints a
report; it writes no file, opens no socket, and calls no ROMarr endpoint.

## Usage

```sh
python3 scripts/bytes_source_selector.py select --title "Resident Evil 1" --policy /tmp/re1-policy.json
python3 scripts/bytes_source_selector.py select --title "Resident Evil 1" --policy /tmp/re1-policy.json --class own_media --format text
```

Without `--policy` the CLI reads `config/arr-stack/romarr/`
`source-allowlist.json` — the T4 policy path. That file is not part of this lane, so an omitted
policy exits 2 here; tests and demos use a temp fixture instead.

## RE1 fixture (exact T4 schema)

Eight class entries, no concrete provider, domain or endpoint beyond the class namespace:

```json
{
  "version": 1,
  "description": "Synthetic policy fixture; no concrete sources",
  "policy": {
    "seccomp_required": true,
    "allow_unsandboxed_plugins": false,
    "flaresolverr": "separate_decision"
  },
  "titles": [
    {
      "id": "re1",
      "title": "Resident Evil 1",
      "platform": "PS1",
      "enabled_classes": ["own_media", "purchase"]
    }
  ],
  "sources": [
    {"id": "own-media", "class": "own_media", "enabled": true, "capability": "own-media dump ingest", "endpoint": "class://own_media", "reason": "operator-owned disc", "seccomp": true},
    {"id": "purchase", "class": "purchase", "enabled": true, "capability": "storefront purchase", "endpoint": "class://purchase", "reason": "operator purchase", "seccomp": true},
    {"id": "author-license", "class": "author_license", "enabled": false, "capability": "author distribution", "endpoint": "class://author_license", "reason": "no grant registered", "seccomp": true},
    {"id": "public-domain", "class": "public_domain", "enabled": false, "capability": "public-domain source", "endpoint": "class://public_domain", "reason": "no grant registered", "seccomp": true},
    {"id": "magnet", "class": "magnet", "enabled": false, "capability": "magnet locator", "endpoint": "class://magnet", "reason": "no operator decision", "seccomp": true},
    {"id": "torrent", "class": "torrent", "enabled": false, "capability": "torrent transport", "endpoint": "class://torrent", "reason": "no operator decision", "seccomp": true},
    {"id": "usenet", "class": "usenet", "enabled": false, "capability": "usenet retrieval", "endpoint": "class://usenet", "reason": "no operator decision", "seccomp": true},
    {"id": "plugin-id", "class": "plugin-id", "enabled": false, "capability": "ROM Hub plugin", "endpoint": "repo@ref", "reason": "no plugin registered", "seccomp": true}
  ]
}
```

`id` is an opaque operator policy identifier and need not equal `class`; the T4 catalog uses readable slugs such as `own-media` for class `own_media`. Only `class` is emitted in selector output.

## Class model

The eight classes are a closed model in the code: a policy missing any of them is rejected (exit 2),
so the selector cannot silently drop Magnet/Torrenting. `magnet` and `torrent` are separate,
representable classes; being representable is not authorization.

| Class | RE1 | Intended consumer / meaning |
|---|---|---|
| `own_media` | enabled | own disc dump; DuckStation after downstream verification |
| `purchase` | enabled | storefront purchase; Proton for a PC build after downstream verification |
| `author_license` | disabled | explicit grant from the rights holder |
| `public_domain` | disabled | public-domain publication |
| `magnet` | disabled | locator class for Magnet/Torrenting sources |
| `torrent` | disabled | transport class for Magnet/Torrenting sources |
| `usenet` | disabled | Usenet retrieval class |
| `plugin-id` | disabled | ROM Hub plugin, pinned as `repo@ref` in the policy |

Actual enabled flags always come from `sources[].enabled` plus the title's `enabled_classes`;
nothing is enabled by the selector itself. The `policy` block is validated for shape, but plugin
sandbox enforcement and FlareSolverr are separate T4 decisions, not actions taken here.

## Output contract

JSON (default) keys: `title`, `platform`, `enabled_classes`, `classes`, `selected_class`.
`classes` always lists all eight classes in the fixed model order, each as
`{"class": ..., "enabled": ...}`; `enabled_classes` is the title's admissible subset;
`selected_class` is `null` unless `--class` was given and enabled. Policy `endpoint`, `reason`,
`capability` and the `policy` block are deliberately never echoed, so no provider name, URL or
domain can leak through the report.

Text format prints `Title:`, `Platform:`, `Enabled classes:`, one `  <class>: enabled|disabled`
line per class, then `Selected class:`. Tests assert both formats are free of tracker names,
magnet URIs and domains.

## Exit codes

| Code | Meaning |
|---|---|
| 0 | report printed on stdout |
| 2 | missing/unreadable/bad policy, unknown title, unknown class, or bad CLI arguments; stdout empty |
| 3 | known class disabled for that title; stdout empty, no source recommendation |

## Gaps — explicitly not done here

- **No concrete source is registered.** The fixture has class placeholders only; no tracker,
  indexer, download client or domain is chosen by the agent. Enabling a provider is an operator
  decision under [the provider criteria](../guides/torrent-provider-criteria.md).
- **No bytes are acquired.** DAT verification via `scripts/sdrl_dats.py` and `Engine.promote` into
  `verified/` happen downstream in T3; this CLI never promotes anything.
- **ADR-129 single writer stays intact.** The DAT manager is the only writer of `media/games`
  ([ADR-129 §2](../adr/129-arr-stack-games-leg.md)); the selector publishes no bytes to the corpus.
- **No ROMarr API call.** The versioned `/api/v1/...` surface remains unmeasured
  ([ROMarr evaluation](../research/romarr-evaluation.md)); no live cluster or service was contacted.
- **No real copyrighted bytes.** Resident Evil 1 is a naming fixture for the selection contract;
  no ROM, magnet or download is produced or tested.
- **No live cluster validation.** This is an offline CLI with a synthetic temp policy; no Flux,
  Helm, Kubernetes or network state was exercised.

Tests: [test_bytes_source_selector.py](../../tests/scripts/test_bytes_source_selector.py), run with
`python3 -m unittest discover -s tests/scripts -v`.
