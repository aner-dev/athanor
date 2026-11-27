# Runner git zombies were our PID 1 override, not an upstream bug

## Context

On 2026-11-23 the host showed 446–474 `[git] <defunct>` processes (count
oscillating 474 → 450 in 10 s), all parented by one PID: the `forgejo-runner
daemon` inside namespace `forgejo-runner`. The pod was `13.2.0` — already past
the upstream v13 fixes for git process groups and dumb-init — so "old runner"
was not the explanation. Cilium was at 77m CPU and the sum of all pod CPU was
739m; the runner zombies were the only process-level leak on the box.

## Root cause

The official v13 image ships `dumb-init`, but our chart overrides the image
entrypoint:

```yaml
command:
  - sh
  - -ec
args:
  - |
    export GIT_SSL_CAINFO=...
    exec forgejo-runner daemon ...
```

`exec` replaces `sh` with the runner, and because the image entrypoint was
bypassed, `forgejo-runner` becomes **PID 1 in its own namespace**. Measured:

```
NSpid: 13630 1
kubectl exec ... -c main -- sh -c 'command -v dumb-init; cat /proc/1/comm'
/usr/bin/dumb-init
forgejo-runner
```

In Unix a child that exits becomes a zombie until its parent calls `wait()`.
If the parent exits first, the child is reparented to PID 1, which must reap it.
A Go daemon does not automatically adopt and reap arbitrary orphaned children;
PID 1 needs an init. Upstream added exactly that in runner v13
(PR #1625) and put git subprocesses in process groups in PR #1623. Our chart
silently disabled the first fix while keeping the version that contains it.

## Why it was not upstream-worthy (yet)

Matching upstream reports exist: runner #911 (2025, host executor), feature
request #50, and open issue #1665 (v12.13.1, Docker mode, daemon as PID 1,
~1,278 defunct git). But those are for images/configs without the v13 init.
Here `dumb-init` is installed in the image and unused because of our override.
File upstream only if zombies keep accumulating after the fix below.

## Fix

Make dumb-init PID 1 and leave the runner as its child:

```yaml
command:
  - /usr/bin/dumb-init
  - --
args:
  - sh
  - -ec
  - |
    export GIT_SSL_CAINFO=/etc/trust-manager/bundles/athanor-homelab-root-ca/ca.crt
    exec forgejo-runner daemon \
      --config=/prefix/etc/runner/config.yaml \
      --url=http://10.43.122.247:3000/ \
      --uuid="$(cat /secrets/RUNNER_UUID)" \
      --token-url=file:///secrets/RUNNER_TOKEN
```

The existing `exec` is still correct: it makes the runner the direct child of
dumb-init instead of leaving a stray `sh`. Keep the GIT_SSL_CAINFO export and
the ClusterIP `--url` coupling untouched.

## Verification

After rollout: `kubectl exec ... -c main -- cat /proc/1/comm` must answer
`dumb-init`, and `ps -eo stat=,comm= | awk '$1 ~ /Z/ && $2=="git"'` must trend
to zero instead of accumulating. A watcher on zombie count >100 would have
caught this days earlier; add it to the CI observability rules.
