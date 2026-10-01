#!/bin/bash
set -e

# Start Podman API socket in the emptyDir mount
podman system service --time=0 unix:///run/user/1000/podman/podman.sock &

# Wait for socket to appear
while [ ! -S /run/user/1000/podman/podman.sock ]; do
  sleep 0.5
done

# Start the runner daemon
exec forgejo-runner daemon --config=/prefix/etc/runner/config.yaml \
  --url=https://forgejo.athanor.local/ \
  --uuid="$(cat /secrets/RUNNER_UUID)" \
  --token-url=file:///secrets/RUNNER_TOKEN
