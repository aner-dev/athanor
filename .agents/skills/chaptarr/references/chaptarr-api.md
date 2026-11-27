# Chaptarr API reference (pin v0.9.1000)

Facts verified at upstream tag `v0.9.1000`. Controllers are mounted at `api/v1/[controller]`; `/ping` is the anonymous readiness exception. Release builds have no Swagger UI; OpenAPI JSON exists only when `BuildInfo.IsDebug` at `/docs/v1/openapi.json`. There is no config-digest endpoint and no single "import whole corpus" endpoint.

## Auth and key safety

- The key is a GUID in the `ApiKey` XML field of `/config/config.xml`. Never print it, echo it, set `-x`, or write it to a file.
- `/api/v1/*` accepts the key via `X-Api-Key`, `Authorization: Bearer`, or legacy `?apikey=`. Use `X-Api-Key` from inside the pod. Never use the query-string form: URLs leak into logs and history.
- **Never call** `GET /api/v1/config/host` or `GET /initialize.json`: both return the key. No helper, fallback, or troubleshooting step may substitute either one.
- `/ping` is anonymous and needs no header.

## Key-safe in-pod curl pattern

Run curl inside the pod and derive the key in the same shell. The header goes to curl over stdin via `--config -`, so the key appears neither in the transcript nor in curl's argv.

```zsh
# Read-only example; swap the final URL for any GET in the table.
kubectl -n media exec deploy/chaptarr -c chaptarr -- sh -c '
  set -eu
  key=$(sed -n "s|.*<ApiKey>\([^<]*\)</ApiKey>.*|\1|p" /config/config.xml | head -n 1)
  [ -n "$key" ] || { echo "missing ApiKey in /config/config.xml" >&2; exit 1; }
  printf "header = \"X-Api-Key: %s\"\n" "$key" |
    curl -fsS --config - "$@"
' chaptarr-api http://127.0.0.1:8789/api/v1/system/status
```

For a gated mutation, keep the same key derivation and add the method and JSON body to the same curl call, e.g. `-X POST -H "Content-Type: application/json" --data "$body"` before the URL. Body placeholders must be filled from the human's choice, never guessed. If the key cannot be derived, stop; do not retry from outside the pod.

Live-image fallback (measured 2026-11-22): the running `chaptarr/chaptarr:0.9.1000` image has no `curl`. `wget` exists but putting the key in `--header` exposes it in the in-pod process argv. Use `bash` and `/dev/tcp/127.0.0.1/8789` instead: derive the key in the same bash process, write a raw HTTP request with `X-Api-Key` to the socket, and read the response. The response is chunked; dechunk before parsing. This keeps the key out of the transcript, argv and log files.

## Endpoint table

| Method | Path | Use / observable | Caveat |
|---|---|---|---|
| GET | `/ping` | Anonymous readiness (200, or 500 with `Status: Error`) | Not an API-key check; W4 evidence only |
| GET | `/api/v1/system/status` | App status | No config digest; cannot prove W3 |
| POST | `/api/v1/system/restart` | Restarts the app process | Not a pod delete; never substitutes for W3 |
| POST | `/api/v1/command` | Queues known commands (`RescanFolders`, RefreshAuthor, BulkRefreshAuthor) | Live mutation; human gate + Log entry |
| GET | `/api/v1/command` | Command status/result/exception | Poll after a queued command |
| POST | `/api/v1/author/import` | Author import | Human selects the author/corpus; no whole-corpus endpoint |
| GET | `/api/v1/pendingauthorimport` | `OverallStatus`, `AttemptCount`, `MaxAttempts`, `LastError` | W7 #119 signal, not a leak proof |
| GET | `/api/v1/log` | Log data | Use for literal counts; window matters |
| GET | `/api/v1/log/file` | Log file data | Same interpretation caveat |
| GET | `/api/v1/manualimport?folder=…` | Preview candidates for a folder | Preview only; URL-encode the human-supplied folder with `--data-urlencode` |
| POST | `/api/v1/manualimport` | Import chosen candidates | Human choice; live mutation |
| GET | `/api/v1/book` | Book list | W8 evidence, not a verdict |
| GET | `/api/v1/bookfile?bookId=…` | `path`, `BookId`, `Tags`, `MatchProvenance` | W8 evidence; no "belongs to another title" field |
| POST | `/api/v1/matchinglog/preview` | Matching preview data | Explain a match, does not decide it |
| GET | `/api/v1/author/{id}` | Author detail | W9 follow-up evidence |
| GET | `/api/v1/system/proxy/debug` | Proxy configuration | Proves config, **not** packet traversal through gost |
| GET | `/docs/v1/openapi.json` | OpenAPI JSON | Only when `BuildInfo.IsDebug`; no Swagger UI in release builds |

## Caveats by work item

- W3: no API trigger and no config digest. Keep the `sha256sum /config/config.xml` before/after and the human-executed `kubectl delete pod` ceremony.
- W7: there is no "import whole corpus" call. UI import or the human-gated author/command endpoints change only who presses the button; `0` matches means "literal absent in that log window", not "no leak".
- W8: book, bookfile, manual-import preview and matching-log data are inputs to the human comparison; the semantic verdict is never machine-decided.
- W9: RefreshAuthor is a real API trigger, but a green proxy debug is config evidence only. PASS still requires no `407` plus the operator's dated metadata attestation.
- All POSTs and any pod delete are live mutations: post-merge, single-writer, recorded human authorization in `## Log` before execution; the agent then executes and records the observed result. The human chooses corpus/author. Read-only GETs still require the post-merge writer check.

## Local pointers

- Evidence contract and exact W3/W7/W8/W9 commands: `docs/guides/chaptarr-live-attestation-runbook.md`.
- Assertions and verdict rules: `odd/literature-realm/testing-plan.md`.
- Skill entrypoint: `../SKILL.md`.
