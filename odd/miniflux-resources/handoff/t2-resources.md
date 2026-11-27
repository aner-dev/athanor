# T2 handoff — resources resize

- Miniflux container requests changed from 10m/64Mi to 200m/256Mi.
- Limits changed from 500m/256Mi to 500m/512Mi.
- Comment cites docs/conventions/hardware-limits.md "Pequeño" and the observed OOM at 256Mi.
- gost proxy untouched (Nano class).
