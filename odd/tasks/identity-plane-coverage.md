# Identity plane coverage — executable contract for every internal UI

Feature: turn ADR-119's per-route ext-auth doctrine into a contract in git plus a gate that fails
when a route lands without it. Owner lane: `feat/authelia`. Base: `forgejo/main`.

## Specs

- **S1** — Every hostname in the identity plane appears in one contract table with **mandatory
  columns**: `hostname`, `class`, `policy`, `attach`, `reason`. The `policy` column is mandatory
  and takes exactly one of `one-factor`, `two-factor`, `n/a (app-login)`, `bypass`, `public`.
- **S2** — Class vocabulary is fixed: `edge` (Authelia `externalAuth` on the route), `oidc`
  (Authelia OIDC client), `app-login` (app's own credentials, recorded as migration debt),
  `bypass` (ADR-119 §7 excluded), `public` (intentionally unauthenticated).
- **S3** — `two-factor` is reserved for surfaces that manage privileged state (volumes, secrets,
  identity, network). `longhorn.athanor.local` is `two-factor`: "tambien, longhoorn con
  two-factor".
- **S4** — `bypass` and `public` entries require a reason each and must correspond to an explicit
  `access_control` rule or an ADR-119 §7 sentence. An entry without a reason is a contract breach.
- **S5** — Enforcement is executable: a script fails on (a) an internal hostname not in the table,
  (b) a table entry that no longer exists, (c) an `edge` entry whose route lacks the filter, (d) a
  filter pointing anywhere other than `authelia-authelia:9091` + `/api/authz/ext-authz/`, (e) a
  `two-factor`/`bypass` policy with no matching `access_control` rule.
- **S6** — Evidence of effect is a probe, not a grep: every `edge` hostname must answer an
  anonymous request with `302` to `https://auth.athanor.local`. YAML proves intent; the probe
  proves the control.
- **S7** — An audit skill exists: "crea un 'oauth and/or OIDC audit' SKILL.md o contract e incluí
  todas esas preguntas y las demas necesarias para un audit tal".
- **S8** — Authelia offers TOTP as a second factor and the operator can enrol without any hardware:
  "habilita TOTP".
- **S9** — A Forgejo login through Authelia resolves to the **operator's own Forgejo account**, not
  to a newly created one: "el 'log in with authelia' de forgejo me logueá en 'authelia' user, pero
  mi user es forgejo_admin! ... deberia estar able para entrar en cualquiera de los 3 users".
- **S10** — The second-factor rationale is a committed guide, and the scratch draft is removed:
  "crea el .md y wipeá el borrador /tmp".
- **S11** — Grafana's OIDC login resolves through the in-cluster TLS bridge, so its token and userinfo
  legs reach the issuer with the right scheme: "ejecutá grafana en paralelo con sub-agente".

## Tasks

| ID | Specs | Route | Commit |
|----|-------|-------|--------|
| T1 | S1-S4 | contract file `docs/conventions/identity-plane-coverage.md` with the measured census | — |
| T2 | S7 | skill `.agents/skills/identity-plane-audit/SKILL.md` | — |
| T3 | S5 | `tests/scripts/test-identity-plane-coverage.sh`, proven RED before any fix | — |
| T4 | S3 | attach `longhorn` + `vmagent` filters; `two-factor` rule for longhorn | — |
| T5 | S2 | classify and attach the remaining `app-login` surfaces (media, headplane) | — |
| T6 | S5 | wire the script as GATE in `pr-gate.yaml` only once green in CI mode | — |
| T7 | S3 | ADR-119 amendment: Longhorn in the classification, §4 points at the gate | — |
| T8 | S8 | enable `totp` in the Authelia HelmRelease (no policy change) | — |
| T9 | S9 | Forgejo `[oauth2_client]`: `USERNAME = preferred_username`, `ACCOUNT_LINKING = auto`; report the stray account, never delete a user | — |
| T10 | S10 | `docs/guides/identity-plane-second-factor.md` from the scratch draft, then remove the draft | — |
| T12 | S11 | Grafana: `hostAliases` to the bridge, `token_url`/`api_url` on `https://auth.athanor.local`, CA trust from the namespace label, then the four checks | — |

## Log

- **L1** (user, verbatim) — "ok, columna policy obligatoria, impelmentos. 2: tambien, longhoorn con
  two-factor. Pero como? se relaciona aegis authenticator o un software 2FA analogo a esto? deberia
  usar keepassxc? 3: esas 4 preguntas son buenas, crea un 'oauth and/or OIDC audit' SKILL.md o
  contract e incluí todas esas preguntas y las demas necesarias para un audit tal."
- **L2** (measured, 2026-11-16) — only `flux`, `hubble`, `vmui` carry the `ExternalAuth` filter;
  `vmagent` (named in ADR-119 §8.3) and all media UIs answer unauthenticated; `longhorn` answers
  `200` with no filter and is not classified anywhere in ADR-119.
- **L3** (decision) — the standard already exists (ADR-119 §4/§7/§8); the gap is enforcement plus
  two execution gaps plus one decision gap (Longhorn), so this feature adds a gate, a contract and
  an ADR amendment — not a second ADR.
- **L4** (user, verbatim) — "acabo de detectar un problema! el 'log in with authelia' de forgejo me
  logueá en 'authelia' user, pero mi user es forgejo_admin! y al mismo tiempo, deberia estar able
  para entrar en cualquiera de los 3 users que tengo en forgejo UI, asi que la implementacion
  requiere fixing. 2: habilita TOTP, y ejecuta el fix de forgejo y todo lo demas, empecemos a
  ejecutar. 3: crea el .md y wipeá el borrador /tmp"
- **L5** (constraint) — one Authelia identity maps to at most one Forgejo account by email. "Cualquiera
  de los 3 users" therefore needs three distinct Authelia users whose emails match the three Forgejo
  accounts, or manual linking (`ACCOUNT_LINKING = login`) per account.
