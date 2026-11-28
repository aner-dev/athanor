# Backblaze Offsite Pending Operations (dinero + ceremonia humana)

Human-gated steps the agent must not run alone. No secret values live here — names only.
Estado al 2026-11-28: todo lo agéntico está hecho y verificado; falta dinero + dos gestos humanos.

## Estado listo (verificado, no repetir)

- `scripts/offsite-crypt.sh` + 44 tests + `verify --rung 1|2` (pusheado en el lane).
- Contrato ESB `offsite-backup-obj` existe; ceremonia documentada en
  `docs/guides/offsite-crypt-ceremony.md`; manifiesto de 4 archivos ya redactado.
- Doctrina cerrada: C1+C4+C5 → un bucket `athanor-backups` (10.5 GiB), C2 fotos →
  Ente hosted $0, C3/C6/C7 prohibido (`docs/conventions/backup-classes.md` B6/B10).
- Precio verificado 2026-11-28: $6.95/TB/mes, 10 GB gratis, egress 3× gratis,
  on-demand puro → ~$0.61/mes ≈ **$7.30/año** a 90 GB (N=7). Sin suscripción.
- Wave-3 cerrado: ningún provider UE/cifrado pasa T3
  (`docs/research/offsite-wave3-eu-encrypted-providers.md`). No comprar nada.
- Archivos sin commitear en el lane `fix/rustfs-longhorn-migration`:
  `docs/guides/physical-credentials.md`, `docs/research/offsite-wave3-eu-encrypted-providers.md`.

## B1 — Cargar tarjeta en B2 (pending-dinero)

- Where (human): consola de Backblaze → Billing → método de pago (pay-as-you-go).
- No hay plan que contratar: con la tarjeta cargada, el espejo puede escribir.
- Verificación agente (después): próximo run del CronJob `offsite-mirror-*` sin
  `403 storage_cap_exceeded`, o `rclone lsd b2-crypt:` con la key scoped.

## B2 — Passphrase P1 en papel (pending-humano)

- Owner crea offline (diceware 6+ palabras), papel rotulado
  `"rclone crypt passphrase — athanor-offsite-backups"`, air-gap (ver
  `docs/guides/physical-credentials.md` §2). KeePassXC ≠ air-gap.
- Decisión abierta antes del flip: **¿segundo salt o una sola passphrase?**
  Default: una. Post-flip es puerta de una sola vía.

## B3 — Ceremonia del contrato (agente, con pop-ups como gates)

1. Human corre `offsite-crypt.sh obscure` por stdin → `/tmp/b2-crypt.obscured` + map
   (la password entra por stdin del owner, nunca por transcript).
2. Agente: `contract:ceremony --dry-run` → `--approved-diff --proposal-sha256` →
   `bao:audit` → ESO Ready → `shred` del obscured.
3. Agente aplica el diff de 4 archivos del manifiesto (`apps/`, ya redactado).

## B4 — Flip + purga + drill (agente ejecuta, owner autoriza/firma)

1. Primera corrida crypt → `shape` (cero plaintext en destino).
2. Purga del plaintext pre-flip con la pruner key + `--b2-hard-delete`
   (excepción d4, human-gated; no repetir nunca).
3. `verify --rung 1` (size-only) + `--rung 2` (byte-capped semanal).
4. Drill B9 en dispositivo fresco: el owner abre un objeto real, firma con fecha.

## Pregunta de resume (cualquier sesión futura)

> che sigamos con lo de Backblaze y la credit card

Respuesta del agente: pedir estado de B1+B2, luego ejecutar B3+B4 en orden. No
re-investigar providers (wave-3 cerrado 2026-11-28) salvo que la jurisdicción
endurezca (entonces: probar Internxt S3, primer experimento anotado).

## Log

- L1 2026-11-28: parked sin dinero; ceremonia + flip pendientes. Lane con 2
  archivos sin commitear (ver arriba). Engram #2631.
