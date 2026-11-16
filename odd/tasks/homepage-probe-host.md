# ODD: fix homepage probe Host header

Branch: `fix/homepage-probe-host`. Status: Active. Lane: fix lane off `forgejo/main` (484e652b7).

## Specs

- S1: probes liveness/readiness deben mandar `Host: homepage.athanor.local` (HOMEPAGE_ALLOWED_HOSTS rechaza IP del pod con 400, pod nunca Ready, Envoy `no healthy upstream`).

## Tasks

- [x] T1 (S1): agregar httpHeaders Host a ambos probes — pendiente commit
- [ ] T2: PR + merge

## Log

- L1: "dale, abri lane nuevo + PR" — follow-up a 400 `Host validation failed for: 10.42.179.116:3000`, pod 0/1, endpoints vacíos.
