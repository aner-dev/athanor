# Handoff T1 — mapping (scouts read-only)

Tres scouts `gentle-ai-explore` completos, cero ediciones. Evidencia `archivo:línea` completa en el Log L2 del plan.

- Harness: `mise.toml:92-95` default loopback heredado por todo; `tofu/openbao/production/variables.tf:4`, `pki.tf:75-76`, `.teller.yaml:10` mismo loopback; tareas `gh-agent:17-18`, `gt-agent:13-14`, `podman-login-forgejo:15-16,52`, `bao-verify:31`, `bao-auth` sin address handling; `die` que culpan al forward en `scripts/gh-harness.sh:376,457`, `scripts/gt-harness.sh:104,184`, `scripts/host-mint.sh:160,417`, `scripts/host-seed.sh:160`.
- Skills: único comando explícito `pki-rotation/SKILL.md:48`; asumen forward caído `gh-core:231`, runbook `:385` o callan (`bao-operator`, `vault-batch`); `host-credential-standard.md:59-69` sin columna address/route.
- Ruta declarativa: `route-http.yaml:11-31` (`bao.athanor.local` → `openbao-openbao:8200` vía `internal-gateway/websecure`), CNP `cnp-openbao-ui-gateway-ingress`, DNS wildcard `*.athanor.local → .241` (`dns-subdomains.md:19-20`), TLS `athanor-internal-wildcard-tls`; relay `:4245` sin `GRPCRoute`, CNP solo-`hubble-ui`.
