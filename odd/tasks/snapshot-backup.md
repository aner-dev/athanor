# fix/snapshot-backup — openbao-snapshot-backup jobs failing (BackoffLimitExceeded)

Status: Active.
Lane: live post-merge single-writer for PROD READS ONLY; any prod write
(CNP edits, Vault role/policy writes, CronJob edits, manual job triggers)
is a new explicit human order per incident. k3d disposable-full for repro
per skill k3d-local-dev.

## Objective

Restore the daily raft snapshot plane: `openbao-snapshot-backup`
(`0 10 * * *`, ns `openbao`) has 3 consecutive `Failed` jobs
(`BackoffLimitExceeded`), latest 4h57m old at lane opening. Decide between
(a) missing Vault k8s role `backup-executor` post-rebuild, (b) pod→headless
`openbao-openbao-internal:8200` no-route (CNP candidate like renovate's),
(c) S3/rustfs leg — and land the fix with green jobs.

## Specs

- S1 (failure, live 2026-11-09): jobs `openbao-snapshot-backup-29854860`
  (34d), `-29902380` (23h), `-29903820` (4h57m) all `Failed`,
  `reason: BackoffLimitExceeded`. Pods already reaped (TTL); `describe`
  shows no events.
- S2 (job shape, repo): `infrastructure/.../openbao/base/storage/openbao-cronjob-scheduled-backup.yaml`
  — init `snapshotter` (`openbao/openbao:2.6.2` pinned) does
  `bao write auth/kubernetes/login ... role=backup-executor` against
  `BAO_ADDR=http://openbao-openbao-internal.openbao.svc.cluster.local:8200`,
  then `bao operator raft snapshot save`; container `s3-uploader`
  (`amazon/aws-cli:2.27.33`) pushes to `s3://athanor-backups/openbao/` via
  `http://rustfs.rustfs.svc.cluster.local:9000`.
- S3 (k8s side healthy, live 2026-11-09): ES `rustfs-secrets` + `rustfs-credentials`
  `SecretSynced True` (25m); SA `openbao-backup-sa` exists (77d);
  `openbao-openbao-server-binding` (auth-delegator) present.
- S4 (VEREDICTO T1, 2026-11-09): el rol SI existe — `bound_service_account_names: [openbao-backup-sa]`, namespaces `[openbao]`, `token_policies: [backup-executor-policy]`, ttl 1h. Hipótesis (a) muerta.
- S6 (diagnóstico CNP, 2026-11-09, config-level, sin ladder de nodo):
  `ccnp-global-zero-trust-baseline` (`endpointSelector: {}`, allow solo
  `reserved:none`) = default-deny ingress+egress cluster-wide. Los pods del
  Job NO llevan `app.kubernetes.io/name: openbao` (el CronJob no pone labels)
  → `cnp-openbao-core` no los selecciona → su egress (vault:8200, rustfs:9000)
  denegado por el baseline sin excepción. Y del otro lado, el ingress del server
  (`cnp-openbao-core`, selector `name=openbao` verificado vivo en `openbao-openbao-0`)
  no lista job-pods en ningún `fromEndpoints` → doble bloqueo. El `no route to host`
  del checklist calza con egress denegado al headless `:8200`. Falta HCL de
  `backup-executor-policy` (humano: `bao read sys/policy/backup-executor-policy`)
  para descartar scope corto en `operator raft snapshot save`.
- S5 (scope): raft data volume stays on THIS CronJob (T3 decision in the
  manifest, ADR against Longhorn crash-consistent snapshots of live raft);
  `openbao-transit-pvc` (1Gi) explicitly out of scope here.

## Tasks

- [x] T1 Record Vault-side verdict: EXISTE (bound openbao-backup-sa/openbao, policy backup-executor-policy, ttl 1h — salida humana 2026-11-09, sin valores).
- [x] T2 CNP fix authored + reviewed (worker mw9ksu6w, design-cilium-policy): CronJob pod-template lleva `component=snapshot-backup` + `requires-s3=true`; regla 6 ingress en cnp-openbao-core (:8200 desde job pods); CNP nueva `cnp-openbao-snapshot-backup` (egress solo a server:8200; S3 vía contrato SSOT ccnp-rustfs-s3-access, DNS vía ccnp-global-dns-egress). Additive-only, 2 ficheros +71. L2/L3 scoped PASS (2/2, 10/10 schema-valid incl. 4 CNPs+CronJob), kubeconform 19 valid (1 error preexistente VMProbe sin schema), yamllint 0, taxonomy sin NEW. k3d NO corrido: cgroup sin delegación (requiere root humano, ver risks del worker). Sin commit del worker — revisado por coordinador en diff.
- [ ] T3 Verify: next scheduled run (10:00) or one human-triggered manual job
  `Complete` + object present in `s3://athanor-backups/openbao/` (key name only).
- [ ] T4 Push, PR (`type:bug`), green gates, fresh-session review, merge, close.

## Log

- L1 (2026-11-09, verbatim trigger): "abri el lane del snapshot".
- L2 evidence: `kubectl get jobs -n openbao` (3 Failed),
  `kubectl get job ... -o jsonpath='{.status.conditions}'`
  (`BackoffLimitExceeded`), ES/SA/Binding checks above.
- L4 (2026-11-09): policy HCL verificada suficiente; rol+policy OK → causa = red. Lado agente: mi shell no tiene BAO_TOKEN (el root vive en el shell humano tras su pop-up; probado `eval bao:auth` desde mi lado → 403). One-liners Vault-side = humanos.
- L5 (2026-11-09): T2 ejecutado de punta a punta hasta PR: worker authoring + revisión coordinador + static gates verdes; k3d bloqueado por host (cgroup, root humano); apply = merge vía Flux (live directo prohibido).
- L3 (2026-11-09): rol verificado EXISTE (humano); CNP: baseline default-deny +
  job pods sin labels → egress denegado + ingress del server sin allowlist.
  Fix = authoring CNP (skill `design-cilium-policy`), validación `k3d-local-dev`.
- S7 (policy HCL, salida humana 2026-11-09, sin valores): `path "sys/storage/raft/snapshot" { capabilities = ["read"] }`, v1 del 2026-11-08. Suficiente: el save es un GET que streamea y el login k8s no requiere policy. Lado Vault (rol S4 + policy S7) completo y correcto → el bloqueo es solo red (S6).
