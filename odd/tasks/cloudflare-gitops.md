# Cloudflare GitOps (tofu) — import-only slice

Worktree goal: Cloudflare control-plane as code (CLI/files/API), zero UI-click mutations.
This slice is IMPORT-ONLY: adopt existing objects into state, prove no-op with `plan`.
No `apply` in this slice.

## Specs

- S1: `tofu/cloudflare/{base,production}` follows repo pattern
  (`flux-bootstrap`: base resources, production module call, `versions.tf` pins).
- S2: Tunnel object imported by ID (`3201f5f1-1b71-406c-bd80-912c018748f1`,
  recovered read-only from cloudflared logs), NEVER created
  (create = new run-token = outage until ESO rotates).
- S3: Ingress rules stay in `apps/portfolio-site/base/cloudflared-config.yaml`
  (locally-managed data-plane); tofu does NOT manage the tunnel config resource.
- S4: DNS CNAME `portfolio.athanor.fyi` imported by ID; any `plan` diff = STOP, no apply.
- S5: Credential line: scaffold + `validate` run without secrets; `plan`
  needs `CLOUDFLARE_API_TOKEN` in env — via repo-sanctioned `teller run`
  (broken: libssl, see #37) or direct `read -s` + export bypass
  (proven 2026-10-27, no history/prints). Token values never in git.
  Resolved with a NEW single-purpose token (`tofu-cloudflare-athanor-fyi`,
  Tunnel Edit + DNS Edit/Zone Read) in `secret/k8s/cloudflare/tofu-token` —
  the cert-manager token was NOT widened (least privilege).

## Tasks

- [x] T1: scaffold base + production + README (this slice)
- [x] T2: `tofu init -backend=false` + `tofu validate` clean (no creds, both worktrees)
- [x] T3: IDs resolved — account from ZeroTrust URL, zone + record via read-only API
- [x] T4: plan executed 2026-10-27 (agent-run, Vault token via env):
      `2 to import, 0 to add, 0 to change, 0 to destroy` — pure no-op with
      `config_src = "cloudflare"` pinned. Auth chain proven end-to-end
      (Vault v1 record -> env -> Cloudflare API refresh of both objects).
      Apply is a separate authorized slice, not this one.
- Landed on `feat/cloudflare-gitops` (fresh tip, unpushed — see `git log`).
  Repo note: worktrunk commit hook compares against `origin/main`
  (codeberg mirror, ~972 commits stale) — slice warning is mirror-lag
  noise; canonical base is `forgejo/main` (0 behind, 1 ahead).

## Findings (plan 2026-10-27)

- Auth chain proven: Vault record v1 -> env -> API (tunnel refresh + DNS refresh OK).
- API says tunnel is remotely-managed (`config_src=cloudflare`, `remote_config=true`)
  AND dashboard shows 1 route, yet live cloudflared demonstrably serves the local
  ConfigMap ingress. Reading: local ingress wins when defined; dashboard route vestigial.
- Do NOT apply the unpinned plan: it would flip ingress-resolution authority.

## Stop-lines (hard)

- No `cloudflare_zero_trust_tunnel_cloudflared_config` resource (fights the ConfigMap).
- No tunnel recreation, no token handling, no secret values in shell history.
- Path-touching changes wait for portfolio 200 (T11 open, mem `portfolio-t11-verify`).
