# ODD — `fix/canary-dns-rules`: `rules.dns` en la CNP del canary (el paso que pone el canary en verde)

Orden del humano (2026-11-25, `open_lane`): abrir este lane. Premisa: G1 ya vive en el nodo (T6 del lane guard), así que el hand-off sobrevive al redirect — la condición "B no aterriza antes que A" (#510) ahora se cumple.

## Specs

S1: "¿Abro el lane rules.dns sobre la CNP del canary (único paso que pone el canary en verde), o esperamos?" → abrir (elegido `open_lane`).
S2: blast radius mínimo — solo la CNP del canary (`cnp-fqdn-egress-canary.yaml`), un solo FQDN (`quay.io`), nada del plano DNS global.
S3: gate de aceptación: `fqdn-egress-canary` Completed con log (resolución Y connect OK). Rollback: revert del PR (Flux revierte el CNP, el proxy deja de redirigir, vuelve el deny conocido).

## Tasks

- T1 lane + tracker commit #1 — route: parent inline — commit: pendiente
- T2 alcance del GATE (`tests/scripts/test-ccnp-dns-l7-absent.sh`): confirmar que solo guarda el plano DNS (`ccnp-*`), no CNPs de workload; si bloquea workloads → parked con evidencia, no se toca nada — route: parent inline — commit: n/a si parked
- T3 editar `cnp-fqdn-egress-canary.yaml`: agregar `rules.dns: matchName quay.io` al lane `:443` + actualizar el header (la sección "NO toPorts[].rules.dns, ON PURPOSE" cambia de doctrina: el hand-off ahora tiene guarda G1) — route: parent inline — commit: pendiente
- T4 push + PR + gate en prod (canary green) o rollback — route: parent inline — commit: pendiente

## Log

- L1 (2026-11-25): humano elige `open_lane` ante "¿Abro el lane rules.dns sobre la CNP del canary (único paso que pone el canary en verde), o esperamos?".
- L2 contexto heredado: pilot (G1 innecesaria sin redirect; canary rojo por diseño), guard lane (G1 validada en K3D x2 caminos + aplicada en prod `all=1`, gate sin regresión). Este lane es el eslabón que faltaba.
