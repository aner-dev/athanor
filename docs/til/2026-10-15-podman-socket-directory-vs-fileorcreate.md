# Podman Socket: Directory Mount Beats FileOrCreate

## Context

Forgejo runner needs `unix:///run/user/1000/podman/podman.sock` from a rootless Podman user service (uid 1000). `apps/forgejo-runner/base/helm-release.yaml` mounts it via `app-template` persistence `hostPath`. A stale branch tried `FileOrCreate` on the socket file directly.

## Surprise

`hostPathType: FileOrCreate` on a socket is fail-open in the worst way: when the user service is down at kubelet time, kubelet creates an empty regular file as `root:root` at the socket path. That file masks the real socket forever, `DOCKER_HOST` dials an empty file (`not a socket`), and Podman cannot bind over it. It also goes stale on every Podman restart (file inode pinning) and uses the wrong `app-template 3.7.3` shape (`hostPath` map vs `hostPath` string + `hostPathType` string).

`hostPathType: Directory` on `/run/user/1000/podman` fails closed instead: pod stays pending until the user service creates the dir, then the socket file simply appears inside the mount at exactly `DOCKER_HOST`. Restart-safe, no root-owned file, uid 1000 can dial.

## Next Time

Mount the parent directory for Unix sockets, never the socket file. Reserve `Socket` type only for pre-existing sockets you guarantee; never `FileOrCreate` for sockets.
