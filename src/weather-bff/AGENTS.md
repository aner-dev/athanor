# src/weather-bff — internal weather BFF (ADR-161).

Python stdlib only. No third-party deps, ever (no pip, no lockfile to rot).

## Build

podman build --format oci -t registry.athanor.local/athanor/weather-bff:<short-sha> .
podman push (after `mise run podman-login`-style auth, registry.athanor.local)

## Test

python3 -m unittest -v  (no network; pure logic only)
