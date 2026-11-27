# conmon without journald + journald default = total CI red

2026-11-27. Symptom: every Forgejo CI job dying ~1s after `docker run`
with `failed to start container: Error response from daemon: conmon
failed: exit status 1` (runs 1700-1714). User containers (crw, searxng)
kept running — the host looked half-fine.

Root cause chain (all measured, in order):

1. Host conmon 2.2.1 is built WITHOUT journald support. Tell: running a
   container via CLI prints `[conmon:e]: Include journald in compilation
   path to log to systemd journal` right before `conmon failed`.
2. Podman's effective default log driver on this host is `journald`
   (`podman info --format '{{.Host.LogDriver}}'`).
3. Any container created with the default driver fails at start. Proven by
   elimination, each via the podman socket API from the runner sampler pod:
   fresh daemon, `--network=none`, `seccomp=unconfined`, runc instead of
   crun, libseccomp 2.6.0 downgrade, glib2 2.90.1 downgrade — all failed
   identically. `--log-driver=none` started fine.
4. crw/searxng survived because their compose files set `k8s-file`
   explicitly (`podman inspect --format '{{.HostConfig.LogConfig.Type}}'`).

Fix (repo-side, durable): pin the driver in the runner config so every
job container carries it —
`apps/forgejo-runner/base/helm-release.yaml`,
`container.options: "--dns=... --log-driver=k8s-file"` (PR #1034).
Host-side `/home/aner/.config/containers/containers.conf` also got
`log_driver = "k8s-file"`, but the daemon ignores it (unknown why —
do NOT rely on it; the runner option is the fix).

Why months green, then sudden red: the daemon that served CI for months
was started long before the Nov-26 podman 6.2.1 upgrade and the Nov-27
08:50 reboot. The reboot launched the new binary, which took the
journald default; every default-driver start failed from 09:55 on.
History: podman 6.0.2 (Aug) → 6.1.x → 6.2.0 (Nov 19) → 6.2.1 (Nov 26).

Diagnosis playbook (rootless podman via socket, no host shell needed):

- `GET /v1.40/system/df` — daemon alive? storage state?
- `POST create` + `POST start` with candidate drivers — binary search the
  failure (`none` first; if green, driver plane confirmed).
- CLI as the daemon user (`runuser -u aner`) prints the libpod error
  chain, which the API swallows.
- `kubectl debug node/<n> --profile=sysadmin` for real host root
  (default profile is userns-mapped; `--profile=sysadmin` gives uid 0).
  Read-only first: `/proc/<pid>/maps` `(deleted)` entries prove a
  stale-daemon/lib mismatch (here: disproven — fresh daemon failed too).
- `podman inspect --format '{{.HostConfig.LogConfig.Type}}'` on
  survivors vs victims splits driver plane from runtime plane instantly.
