# Provenance — vendored TRaSH Custom Formats for the HD Bluray + WEB profile

What this directory is: the Custom Format **definitions** and the profile **spec**
that Athanor applies to Radarr with `mise run radarr:profiles` (ODD
`odd/tasks/radarr-deployment.md` S9: vendored JSON + apply script, because
Recyclarr fetches its templates over HTTPS and would be dead under the current
FQDN egress defect).

- `cf/<file>.json` — **TRaSH artifacts, vendored verbatim.** Byte-identical to
  upstream: no reformatting, no key reordering, no edits to specifications.
  Re-fetch and compare against the `sha256` column before trusting them again.
- `hd-bluray-web.spec.json` — **our** file, not a TRaSH artifact: the enabled
  qualities and their order, the profile thresholds, and the name→score table.
- This file — where each byte and each number came from.

## What was read, and when

| thing | value |
| --- | --- |
| Upstream repo | `TRaSH-Guides/Guides` |
| Commit read | `fa08c05a7471111ab4451280d6a727d1ae83b8af` (committed 2026-11-15T05:24:04Z) |
| Retrieval date | **2026-11-16** (host local time 12:04 −03; 15:04Z) |
| CF source URL prefix | `https://raw.githubusercontent.com/TRaSH-Guides/Guides/fa08c05a7471111ab4451280d6a727d1ae83b8af/docs/json/radarr/` |
| Browsable prefix | `https://github.com/TRaSH-Guides/Guides/blob/fa08c05a7471111ab4451280d6a727d1ae83b8af/docs/json/radarr/` |
| Profile page | <https://trash-guides.info/Radarr/radarr-setup-quality-profiles/#hd-bluray-web> |
| Profile page source | `docs/Radarr/radarr-setup-quality-profiles.md` @ the same commit |
| Profile machine-readable | `docs/json/radarr/quality-profiles/hd-bluray-web.json` @ the same commit |
| Vendored CFs | **36** (the page's *required* set for this profile) |
| Parse check | `jq empty` on all 36 — clean |
| Byte check | all 36 re-fetched from the pinned commit and compared `sha256`: 36/36 identical |

Every row's `source` column is a path relative to the CF source URL prefix
above: `cf/br-disk.json` means
`https://raw.githubusercontent.com/TRaSH-Guides/Guides/fa08c05a7471111ab4451280d6a727d1ae83b8af/docs/json/radarr/cf/br-disk.json`.

## Where the scores live (read this before editing any number)

**A Custom Format JSON is a matcher, not an opinion.** It carries what the
release title/mediainfo must look like; it does not carry "the score for the HD
Bluray + WEB profile". The score for this profile lives in the **profile**
(table below + `hd-bluray-web.spec.json`), which is why two profiles can use the
same CF at different weights and why a CF applied twice at two scores is not a
thing.

The JSON files do carry a `trash_scores` map (TRaSH bookkeeping keyed by
*profile name*, e.g. `{"default": 1800, "sqp-1-1080p": 1100, …}`). When this
profile's table renders `trash_scores.default`, that is the number recorded here
— the table is the authority, the map is the source it reads. Where a CF has no
`trash_scores` at all (14 of the streaming rows), the table hardcodes `0`; that
literal is what this spec encodes. `PLAY` carries a score only for `sqp-4-ma-hybrid`
(1040) and none for this profile, so its row here is `0` — from the table, not
from the map.

## Vendored files

Page order: HQ release groups → miscellaneous (required) → unwanted → streaming
services. `score` is the value TRaSH assigns **for this profile**; `score_source`
is the include that publishes it.

| # | file (`cf/<file>.json`) | name | `trash_id` | `sha256` | score | score source |
| --: | --- | --- | --- | --- | --: | --- |
| 1 | `hd-bluray-tier-01.json` | HD Bluray Tier 01 | `ed27ebfef2f323e964fb1f61391bcb35` | `26de4a9ba8e730f4eb1f59635d64e26eb64537024d039bf342950518a30f0ad3` | 1800 | `includes/cf/radarr-cf-hd-bluray-web-scoring.md` |
| 2 | `hd-bluray-tier-02.json` | HD Bluray Tier 02 | `c20c8647f2746a1f4c4262b0fbbeeeae` | `e1b701f088e3eaab9d46d3de26a4d0a6e544e1f2d6e9bf388d326a2fd10dd48d` | 1750 | `includes/cf/radarr-cf-hd-bluray-web-scoring.md` |
| 3 | `hd-bluray-tier-03.json` | HD Bluray Tier 03 | `5608c71bcebba0a5e666223bae8c9227` | `84722f1816602d5a5290c89d1edd463cb707731e634c9dbb804fb6e92100d8a3` | 1700 | `includes/cf/radarr-cf-hd-bluray-web-scoring.md` |
| 4 | `web-tier-01.json` | WEB Tier 01 | `c20f169ef63c5f40c2def54abaf4438e` | `f0ad922eddf23e8062952025b479328419e8a551d94673adaa87328c7945b358` | 1700 | `includes/cf/radarr-cf-hd-bluray-web-scoring.md` |
| 5 | `web-tier-02.json` | WEB Tier 02 | `403816d65392c79236dcb6dd591aeda4` | `fa5e026f83e03fd6983af25fd5277008d71b076ebe8b112362a75bc5ccecebf1` | 1650 | `includes/cf/radarr-cf-hd-bluray-web-scoring.md` |
| 6 | `web-tier-03.json` | WEB Tier 03 | `af94e0fe497124d1f9ce732069ec8c3b` | `531a3ca1f1282fb395c2a9a2890c775ef8fec724b62f72ed1af54e5aca862b37` | 1600 | `includes/cf/radarr-cf-hd-bluray-web-scoring.md` |
| 7 | `repack-proper.json` | Repack/Proper | `e7718d7a3ce595f289bfee26adc178f5` | `fd83fb80c118b984d0b63fb3b4bbaabe2725f935a205b67451f2fe4ee2a1bda3` | 5 | `includes/cf/radarr-misc-required.md` |
| 8 | `repack2.json` | Repack2 | `ae43b294509409a6a13919dedd4764c4` | `b8ecdc37eb89909c298724fc97b7986d721a01bb7a598368b1da08375a724e5e` | 6 | `includes/cf/radarr-misc-required.md` |
| 9 | `repack3.json` | Repack3 | `5caaaa1c08c1742aa4342d8c4cc463f2` | `bf49b6323cf5a2cff7fea6a1f7d8d39a0824040851e5b511ef5abf9b0dbff960` | 7 | `includes/cf/radarr-misc-required.md` |
| 10 | `br-disk.json` | BR-DISK | `ed38b889b31be83fda192888e2286d83` | `bd946256749a3162f570d6e401f4cb234211d11b2c61f2e4843ba3de6fdc1494` | -10000 | `includes/cf/radarr-unwanted.md` |
| 11 | `generated-dynamic-hdr.json` | Generated Dynamic HDR | `e6886871085226c3da1830830146846c` | `3ce8b940e7a6a61403a3ebb149e9ae3ff53e0d6b0682c3d853bf8fd582bf1709` | -10000 | `includes/cf/radarr-unwanted.md` |
| 12 | `lq.json` | LQ | `90a6f9a284dff5103f6346090e6280c8` | `6e0b4f1cf20989ac1edd71259f1031bc7101258e5fcfabbf2bb119d3d2afdacd` | -10000 | `includes/cf/radarr-unwanted.md` |
| 13 | `lq-release-title.json` | LQ (Release Title) | `e204b80c87be9497a8a6eaff48f72905` | `06249e4ee510276e90f0644369dfc16b2a1e29477588a64958c3851d0cececd4` | -10000 | `includes/cf/radarr-unwanted.md` |
| 14 | `x265-hd.json` | x265 (HD) | `dc98083864ea246d05a42df0d05f81cc` | `7d9c11724c929abab4b65e5e0abf7434d80e15df4b007e4a156a5f199be4f748` | -10000 | `includes/cf/radarr-unwanted.md` |
| 15 | `3d.json` | 3D | `b8cd450cbfa689c0259a01d9e29ba3d6` | `79c4588107ed08d14c7a4674238eb31cbde411f8b80a1865a4fc57f96b817dba` | -10000 | `includes/cf/radarr-unwanted.md` |
| 16 | `extras.json` | Extras | `0a3f082873eb454bde444150b70253cc` | `3e9f15066048f859138d16c7cc33509558d3b3ff6bb21c123dc5a3a7824f8528` | -10000 | `includes/cf/radarr-unwanted.md` |
| 17 | `sing-along-versions.json` | Sing-Along Versions | `712d74cd88bceb883ee32f773656b1f5` | `1f51d0e124ff42ca99b6959bc227992030eb523d08828c3c06a3d71168fe6278` | -10000 | `includes/cf/radarr-unwanted.md` |
| 18 | `av1.json` | AV1 | `cae4ca30163749b891686f95532519bd` | `8e531908820fe282a6021d0e73b299e4388a9fb55fe10aed267951347793bcda` | -10000 | `includes/cf/radarr-unwanted.md` |
| 19 | `amzn.json` | AMZN | `b3b3a6ac74ecbd56bcdbefa4799fb9df` | `ed9ca25f18870d1511233daa9b049cde58b4d70f0c82367cfc14659b1d19baec` | 0 | `includes/cf/radarr-streaming-services.md` (table literal) |
| 20 | `atv.json` | ATV | `df13ed57843877b21ad969184ab6888f` | `ebe3254db81774fe19adb7c344ffd96a4f5a071a92ad03fea2cc1d037ad17ff0` | 0 | `includes/cf/radarr-streaming-services.md` (table literal) |
| 21 | `atvp.json` | ATVP | `40e9380490e748672c2522eaaeb692f7` | `ec4620d30f39ea734d381a888a083ab2d49ec61130aadc4d82b427e895cb737f` | 0 | `includes/cf/radarr-streaming-services.md` (table literal) |
| 22 | `bcore.json` | BCORE | `cc5e51a9e85a6296ceefe097a77f12f4` | `28c3fca500fcb440679e08a7ec5f982264785f13ccc8e2c5f7aa5efca1143656` | 15 | `includes/cf/radarr-streaming-services.md` |
| 23 | `crit.json` | CRiT | `16622a6911d1ab5d5b8b713d5b0036d4` | `8528fcb2f0ac1d531ed014128990c4176319379524aa5d88caccfd7c36021f3c` | 20 | `includes/cf/radarr-streaming-services.md` |
| 24 | `dsnp.json` | DSNP | `84272245b2988854bfb76a16e60baea5` | `82db6a20fd148e97b84a2ddad7e1d9253569741ea495577a3f7a77be0215347b` | 0 | `includes/cf/radarr-streaming-services.md` (table literal) |
| 25 | `hbo.json` | HBO | `509e5f41146e278f9eab1ddaceb34515` | `b84ce4c49d44821ab384054236be26a5194d9f97f72dbb7e83b179022ec7a2e6` | 0 | `includes/cf/radarr-streaming-services.md` (table literal) |
| 26 | `hmax.json` | HMAX | `5763d1b0ce84aff3b21038eea8e9b8ad` | `3d8f6855192bca64ff21fc1230cc5f79ec4e31dd43fe42e7e1d3dabbc489c680` | 0 | `includes/cf/radarr-streaming-services.md` (table literal) |
| 27 | `hulu.json` | Hulu | `526d445d4c16214309f0fd2b3be18a89` | `1d8b6aa0f254e6299db264b7850716866a57647d9cfd08e32489d0d5eed1311d` | 0 | `includes/cf/radarr-streaming-services.md` (table literal) |
| 28 | `it.json` | iT | `e0ec9672be6cac914ffad34a6b077209` | `ffaf84264373fe94198be9e06ebd9c00ae89090c69e21dd9ade5eecf20b85603` | 0 | `includes/cf/radarr-streaming-services.md` (table literal) |
| 29 | `max.json` | MAX | `6a061313d22e51e0f25b7cd4dc065233` | `630ee04e53f7579ef334c31a76cc0644b96853dc4f1db8a6ad9c7cd342d1760a` | 0 | `includes/cf/radarr-streaming-services.md` (table literal) |
| 30 | `ma.json` | MA | `2a6039655313bf5dab1e43523b62c374` | `5bcf8d23f75c6148ba08d1566d67f96264177b266cdb265be4f9c641bd9f8b9e` | 20 | `includes/cf/radarr-streaming-services.md` |
| 31 | `nf.json` | NF | `170b1d363bd8516fbf3a3eb05d4faff6` | `d878424cac67195c42cba1f23f8cb38dd432c3782bf9a2fa2d5f07c6df792f6b` | 0 | `includes/cf/radarr-streaming-services.md` (table literal) |
| 32 | `pmtp.json` | PMTP | `e36a0ba1bc902b26ee40818a1d59b8bd` | `4848fc9796838462c8a30e1ffb6c2e16ba59efb7e3cbafdc572a97c1142c13cf` | 0 | `includes/cf/radarr-streaming-services.md` (table literal) |
| 33 | `pcok.json` | PCOK | `c9fd353f8f5f1baf56dc601c4cb29920` | `cce2b8a6c3a60ca0f85643c0ef3f84c75775d6d308d33f6af3f1a2921f7a4e1a` | 0 | `includes/cf/radarr-streaming-services.md` (table literal) |
| 34 | `play.json` | PLAY | `350e9170619683a55cb9191d0b1ababa` | `b03b6d2b07a52e79d861f949996d8fa8adfa39f2ba0762110aeca8ba6aacb024` | 0 | `includes/cf/radarr-streaming-services.md` (table literal) |
| 35 | `roku.json` | ROKU | `44c2b54d7c81c1a442a8b2cabeaef54f` | `e3afcb88c82f7ceb3a1b760317f0d092068df8a59ee5c0f8da686bcb8b4f5bee` | 0 | `includes/cf/radarr-streaming-services.md` (table literal) |
| 36 | `stan.json` | STAN | `c2863d2a50c9acad1fb50e53ece60817` | `091199aa4130444baf871ef5e6b79b51a4d7c692890463c3ad06acf3eea19199` | 0 | `includes/cf/radarr-streaming-services.md` (table literal) |

## Named in the guide, deliberately not vendored

The page also lists two **optional** groups (`radarr-misc-optional.md`,
`radarr-movie-versions-imaxe-noremux.md`, 14 Custom Formats). They are not part
of the required set, so they are not vendored and not applied; each one is
recorded in `hd-bluray-web.spec.json` under `not_vendored:` with its TRaSH
`trash_id` and default score, so enabling one later is a spec edit plus a
re-fetch of that single file — not a rediscovery.

The `Audio Formats` group is explicitly *not* used by this profile ("HD Bluray
Encodes do not often come with HD audio") and the `HDR Formats` group belongs to
the UHD profiles; neither has a score for this profile in the guide, so neither
appears anywhere but in the spec's `notes:`.

## How to re-verify and how to refresh

```sh
# every vendored definition still parses as JSON
jq empty apps/media/radarr/profiles/cf/*.json

# each file still matches the sha256 recorded above (column 5)
cd apps/media/radarr/profiles/cf && sha256sum *.json

# is upstream newer than the commit recorded here?
#   compare TRaSH-Guides/Guides HEAD against fa08c05a7 and re-read the diff of
#   docs/json/radarr/cf/ before bumping: a CF silently changing its
#   specifications changes what Radarr grabs, so a bump is a reviewed change,
#   never a refresh.
```

The apply side of this directory is `mise/tasks/radarr/profiles`
(`mise run radarr:profiles --dry-run` prints every payload and touches no
network). The operating procedure is `docs/guides/radarr-library-procedure.md`.
