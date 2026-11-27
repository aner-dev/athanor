# Rationale: arquitectura de adquisición musical (dos carriles, un import)

Fecha: 2026-11-13. Estado: PROPUESTA RAZONADA — decide el operador Q1–Q3, el resto es recomendación firmada.
Basa en: `soulseek-lane.md`, `lidarr-pipeline.md`, `navidrome-server-selection.md`, `arr-music` skill, ética burst (`arr-stack-first-deployment.md:69-75`).

## 0. Objetivo y restricciones (no negociables)

Biblioteca polímata FLAC granular (obra por obra), tags como contrato hacia Navidrome, player = transporte, slot nocturno sin pantalla. Ética: nunca P2P sin VPN; seed máximo mientras esté presente; burst de 1 mes, no 24/7. qBit+gluetun congelados hasta el mes pago.

## 1. Decisiones

- **D1 — Dos carriles, un solo import.** Torrent (grueso bien semillado: prog/pop/soul + clásica común) + Soulseek (cola larga demand-bound: clásica rara). Todo converge al import de Lidarr. Por qué: ningún carril cubre todo; las fuentes públicas y de archivo tienen un gap real en nicho y Soulseek es su complemento natural, no su reemplazo.
- **D2 — Lidarr mueve, no decide metadata clásica.** Prowlarr = plano de configuración (indexers, sin DC). Lidarr = wanted + grab + import + rename. Beets = dueño de work/parentwork/composer/lyrics post-import. Valida el split del skill `arr-music` con evidencia externa.
- **D3 — Tag-writing policy (recomendación): Lidarr `Never`, Beets escribe después.** Motivo: escribir tags reescribe in place y corrompe la copia en seeding (wiki). Scrub OFF. Gate FLAC (`flac -t` + anti-upscale/fake) entre descarga e import, nunca después.
- **D4 — soulseek corre sobre el plano VPN existente.** slskd reusa gluetun (`integration.vpn` + port forwarding) — red propia no; puerto de escucha estático con forward real. Sin VPN no hay descargas (ética), aunque los manifests puedan existir idle.
- **D5 — Bridge slice 1: soularr (recomendación).** Corre en Lidarr stable, 1k★, mecánica verificada en código, mismo PVC/`fsGroup`. Tubifarry es más rico (lyrics, queue-cleaner, MetaMix) pero exige nightly + Codec Tinker OFF auditado. Revisar cuando L3b ande o si nightly se vuelve necesario por otro motivo.
- **D6 — Herramientas de operador, fuera del pipeline.** sockseek = batch por wantlist (CSV/MB → `--pref-format flac`) con Manual Import posterior. Nicotine+ (desktop) y SeekerAndroid (teléfono) = puertas manuales de rescate. Nada de esto corre en el cluster.
- **D7 — Móvil = clientes, no infra.** Symfonium/Tempus (guardan y cargan cola) sobre Tailnet + CA privada (open). Nada que desplegar.
- **D8 — Calidad: biblioteca FLAC-only.** CF con Min score forzando FLAC; lossy cae en `Unknown` (se rechaza salvo snack explícito). Sin lane YouTube (lossy + bot detection) y sin stream-rippers con cuentas personales (deemix/Tidarr: credenciales + ToS gris, fuera).

## 2. Rechazados (con motivo, no por gusto)

Servidores: ver `navidrome-server-selection.md`. Bridges: `Lidarr.Plugin.Slskd` (nightly + más fino que Tubifarry), `slusk` (16★, un autor, Postgres propio). Discovery: aurral diferido a post-L3b.

## 3. Secuencia

1. Navidrome con seed manual (en curso, otra sesión) → 2. Sizing PKM (Schütz r4, prog/pop/soul, contemporánea → GB del burst) → 3. Procedimiento L3b (Davo destilado + CF + D3 + Manual Import) → 4. Lane Soulseek (slskd + soularr, idle hasta VPN) → 5. Mes pago (AirVPN, puerto, converge, re-probe, burst) → 6. aurral, solo si L3b pide discovery.

## 4. Decisiones del operador (Q1–Q3)

- **Q1**: ¿soularr (recomendado, stable) o Tubifarry (integrado, nightly + codec-off)?
- **Q2** (sigue a Q1): ¿Lidarr stable o nightly?
- **Q3**: ¿aurral se evalúa ahora o post-L3b (recomendado: después)?
