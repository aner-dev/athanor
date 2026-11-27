# Matrix selfhost: pre-deployment audit (Synapse vs Dendrite vs Conduit-family)

Status: research, 2026-11-15. ODD `odd/tasks/matrix-predeploy-audit.md` (T1, S1–S6, S8).
Alcance: **solo análisis**. No se escribe manifiesto, no se crea namespace, no se toca el clúster (S8).
Preguntas: las de L1 del task file (S1–S6), respondidas en orden y cerradas con recomendación final.

Etiquetas de evidencia: **VERIFIED** = leído en el repo (`path:line`) o en la fuente primaria listada;
**INFERRED** = consecuencia de la evidencia sin medición propia; **OPEN** = hay que medirlo antes de desplegar.

## 0. Respuesta corta

| Pregunta | Respuesta |
| --- | --- |
| S1 ¿Requiere k8s enveloping? | **No lo requiere** (corre en un host con docker/podman). **Sí lo conviene**: es el único modo de heredar las uniformidades del clúster (GitOps, CNP/mTLS, gateway+TLS, ESO, Barman, alerts). |
| S2 ¿Recursos? | Synapse monolito + CNPG: **~350m/768Mi de requests** (limits 2.5 vCPU/3.5Gi) y **~45Gi de storage** inicial. Entra con muchísimo margen en el headroom de 6900m/26Gi. |
| S3 ¿Complejidad? | Media-alta: es el primer workload que pide **Postgres + Redis + media store + `.well-known` + puerto de federación**. El molde existe; lo nuevo es el `well-known` y las decisiones de federación. |
| S4 ¿Maintenance? | La más alta del clúster hoy: **release de Synapse cada 2 semanas** (seguridad frecuente) + retención de media + autovacuum. Nada exótico, pero es cadencia, no evento. |
| S5 ¿Host sin k8s? | Perdés **uniformidad**, no alerting. El pipeline de alerts es ntfy y **no depende del chat**: un Matrix en el host no te deja ciego. Lo que perdés es GitOps/CNP/gateway/backups/inventario de capacidad. |
| S6 ¿Synapse o Dendrite? | **Synapse monolito + CNPG Postgres 16**. Dendrite **rechazado** (maintenance-only, sin Element X). Conduit-family queda como **válvula de escape** si el RAM aprieta (no aprieta). |

Verdict de una línea: **Matrix sí, en k8s, con Synapse monolito — no hoy, como T5 con manifiestos propios.**

## 1. S1 — ¿Requiere k8s enveloping?

**No.** Nada de Matrix *necesita* Kubernetes: Synapse es un proceso Python con Postgres, Dendrite un binario Go, Conduit-family un binario único. En un host corre con un compose y un Caddy adelante.

**INFERRED** — el motivo para envolverlo en k8s no es Matrix, es el homelab: todo lo que el repo garantiza por construcción se pierde fuera del árbol declarativo. Cada fila es una feature que Matrix hereda gratis sólo si vive en `apps/`:

| Feature del homelab | Dónde vive (evidencia) | En el host |
| --- | --- | --- |
| Reconciliación GitOps + rollback | `apps/<app>/base/helm-release.yaml` (molde `apps/forgejo/base/helm-release.yaml:9-12`) | script manual, sin rollback automático |
| Aislamiento L3/L4 + mTLS | CNP por app (`apps/linkding/base/networking/cnp.yaml:1-22`) | firewall del host |
| Ingress + TLS + auth delante | HTTPRoute a `internal-gateway` (`apps/linkding/base/networking/route-http.yaml:6-11`) | Caddy propio, cert propio |
| Secretos | ESO → `ClusterSecretStore` (`apps/forgejo/base/security/external-secret.yaml:10`), contrato `docs/conventions/external-secrets-contract.md:1-18` | un `.env` fuera de contrato |
| Backup de la DB | Barman a `s3://athanor-backups/<app>/` (`docs/guides/storage-management.md:141`, §5.5) | cron propio |
| Backup de volúmenes / snapshots | Longhorn recurring jobs (`apps/linkding/base/storage/recurring-jobs.yaml:1-20`) | rsync artesanal |
| Alerts + scrape | `VMRule` por app (`apps/linkding/base/observability/alert-rules.yaml:1-16`) | nada (ver S5) |
| Inventario de capacidad y drift | `docs/guides/capacity-vm-plane.md:1-36` (GENERATED + `--check` en CI) | fuera del inventario |

**INFERRED**: de estas ocho, siete son "uniformidad del repo". La octava (alerts) **no** se pierde — ver S5.

Lo único que k8s te agrega como *trabajo* en Matrix: un `HTTPRoute` extra para `/.well-known/matrix/*` (clase route-only, ADR-113 regla 3: `docs/conventions/chart-vehicle.md:9`) y decidir si el `8448` de federación se expone o no (hoy el gateway es interno).

## 2. S2 — Recursos (CPU, RAM, storage)

Presupuesto del nodo: 8000m / 28Gi de workloads, caps 7000m / 24Gi, headroom hoy **6900m / 26Gi** (`docs/guides/capacity-vm-plane.md:31-32`). **INFERRED**: todo entra sin tocar ninguna otra app.

| Componente | Requests | Limits | Storage | Nota |
| --- | --- | --- | --- | --- |
| Synapse (monolito) | 250m / 512Mi | 1000m / 2Gi | — | mínimo de la familia: 1GB RAM / 2 cores (**VERIFIED**, docs de Synapse) |
| Redis (caché del monolith, opcional) | 50m / 64Mi | 200m / 256Mi | — | sólo si aparece contención; el monolito arranca sin Redis |
| CNPG Postgres (Synapse) | 100m / 256Mi | 500m / 1Gi | 10Gi + 5Gi WAL | molde `apps/linkding/base/storage/database-postgres.yaml:8-9,38-44`, clase `longhorn-strict-local` (ADR-145) |
| Media store (adjuntos/avatares) | — (PVC del pod Synapse) | — | 20Gi | `longhorn-media-retain`: contenido **irreemplazable** (`docs/guides/storage-management.md:23`) |
| **Total** | **~400m / ~830Mi** | **~1.7 vCPU / ~3.5Gi** | **~35Gi** | 5.7% del headroom de CPU, 3.2% del de RAM |

Notas de sizing:
- **VERIFIED**: Synapse exige **PostgreSQL 14+** (SQLite sólo para tests). CNPG ya corre `postgresql:16.1` (`apps/linkding/base/storage/database-postgres.yaml:8`), así que no hay versión nueva que introducir.
- Storage del media store es lo único que crece sin techo: 20Gi es estimación inicial para uso familiar/equipo chico; el techo real lo pone `media_retention` (S4), no el disco.
- **INFERRED / corrección 2026-11-24 (ADR-145)**: `longhorn-postgres` está retirado y ya no es una meta de converge: los CNPG usan `longhorn-strict-local`, Matrix no sería su primer consumidor y la supuesta migración `strict-local` → `longhorn-postgres` quedó sin efecto. La única drift live conocida son las PVCs de Miniflux todavía enlazadas físicamente a la clase eliminada, hasta un cutover backup/restore (guía §5.8).
- Workers de Synapse (federation sender, media repo, pushers) **sólo** si la federación se vuelve pesada: cada worker agrega 100m/256Mi y un proceso más que actualizar. No se justifican para un homeserver de familia/equipo.

## 3. S3 — Complejidad

| Pieza | ¿Nueva para el repo? | Molde existente |
| --- | --- | --- |
| HelmRelease Synapse | No | chart ESS community (oficial Element, mantenido) vs `app-template` (ADR-113 regla 1-2) |
| CNPG Cluster | No | 3 precedentes (`linkding`, `forgejo`, `atuin`) |
| PVC media | No | `apps/media/qbittorrent/base/storage/pvc-data.yaml:31-33` |
| CNP + HTTPRoute | No | molde linkding |
| ESO ExternalSecret | No | contrato ADR-088, `contracts/contract.yaml` |
| `/.well-known/matrix/client|server` | **Sí** | clase route-only (ADR-113 regla 3) |
| Puerto `8448` / federación | **Sí** | decisión abierta (¿federamos o no?) |
| Redis | No (nuevo para Matrix, no para el repo) | — |
| Registro/`server_name` en DNS interno | Parcial | Blocky/`*.athanor.local` |

**INFERRED**: complejidad real = **4 decisiones** (federar sí/no → define DNS público, `8448` y certs; `server_name` inmutable; chart ESS vs app-template; retención de media) y **~10 archivos** en `apps/matrix/` (mismo orden de magnitud que `apps/linkding/`). No es un proyecto: es un onboarding con dos preguntas nuevas.

Riesgo de complejidad real, no de forma:
- `server_name` **no se cambia después**: define las IDs de usuario (`@user:dominio`). Elegirlo mal obliga a migrar cuentas.
- La federación rompe en silencio si el `well-known` o el cert no están: el síntoma es "no llegan mensajes de otros servidores", no un 500.
- Chart ESS community trae opiniones propias (workers, Synapse config generado). **INFERRED**: primero monolito con `values:` mínimos; migrar a workers sólo con medición.

## 4. S4 — Demanda de maintenance

| Tarea | Cadencia | Quién / cómo | Costo |
| --- | --- | --- | --- |
| Release de Synapse | **cada 2 semanas** (proyecto activo; 1.165 al cierre de este doc) | Renovate abre PR → merge firmado | 10-15 min por release, con renovate ya cableado |
| CVE de Synapse / dependencias Python | irregular, a veces urgente | mismo camino | es el motivo por el que "cada 2 semanas" es piso, no techo |
| `media_retention` (poda de media remota) | cron diario, sin intervención | Synapse job interno | 0 (una vez configurado; sin esto el media crece para siempre) |
| Autovacuum / bloat de Postgres | continuo, revisión mensual | CNPG; mirar `pg_stat_user_tables` | 15 min/mes |
| Barman backup + verificación de restore | diario automático, restore probado 1×/trimestre | CNPG `barmanObjectStore` + `verify` | ~30 min/trimestre |
| Rotación de secretos (DB, `macaroon_secret_key`, `registration_shared_secret`) | anual o por incidente | `mise run bao:converge` + ESO refresh | 20 min |
| Cert / renovación TLS + `well-known` | automático (cert-manager), revisar 1×/trimestre | molde `apps/observability/ntfy/production/security/certificate-ntfy-tls.yaml` | 5 min |
| Upgrade mayor de Postgres (16→17) | ~anual | CNPG in-place o dump/restore | 1-2 h, ventana |

**INFERRED**: es **más mantenimiento que cualquier app actual del clúster**, y el drivers es la cadencia de seguridad de Synapse, no la operación. Nada de esto es nuevo en mecánica — es el molde que ya corrés para Forgejo, con releases 4× más frecuentes.

## 5. S5 — ¿Host sin k8s envelop? ¿Perdemos el alerts pipeline?

**El alerts pipeline NO se pierde.** El camino de notificación es `vmalert` → `VMAlertmanagerConfig` (`infrastructure/controllers/extended/observability/victoriametrics/base/observability/alerts/alerts-manager-ntfy.yaml:1-30`) → **ntfy** (`apps/observability/ntfy/`). El chat no está en ese camino: ntfy es el sink, Matrix sería un consumidor más, nunca el transporte. Un Matrix en el host no te deja sin alertas.

Lo que **sí** perdés en el host:

| Se pierde | Efecto concreto | Recuperable a mano |
| --- | --- | --- |
| Scrape + `VMRule` | Matrix es el único servicio del homelab **sin** métricas ni alertas propias (caído = silencio, no alerta) | sí, con node_exporter + reglas ad-hoc |
| CNP / mTLS | todo el tráfico interno pasa a depender de la red del host | parcialmente |
| `internal-gateway` + cert-manager | cert y auth propios (Matrix no queda detrás de Authelia como el resto — decisión aparte, ver §7) | sí, a mano |
| ESO / OpenBao | secretos fuera del contrato ADR-088, sin rotación ni auditoría (`mise run bao:audit`) | no sin trabajo |
| Barman → `athanor-backups` | backup propio sin PITR probado | sí, peor |
| Longhorn snapshots | sin protección de volumen | sí, rsync |
| GitOps + drift | un `docker compose up` no aparece en ningún diff; el estado real deja de ser el árbol | **no** |
| Capacidad / inventario | consumo fuera de `docs/guides/capacity-vm-plane.md` y de los caps | no |

**INFERRED / verdict**: el host es más simple *hoy* y más caro *después*: el costo no es el deploy inicial (compose + Caddy son 30 min) sino que Matrix queda como la excepción permanente del homelab — el único servicio que no está en el diff, no está en el inventario y no está en el backup plane.

Matiz honesto: para **uso personal sin federación**, el host es perfectamente defendible (un compose, un túnel, listo). La recomendación de §7 asume uso compartido con otras personas (familia/equipo), donde la garantía de backup y de identidad importa más que las 4 horas de k8s.

## 6. S6 — Synapse, Dendrite, ambos, o elegir uno

**Hay que elegir uno.** Un homeserver por dominio: correr dos es duplicar mantenimiento y partir el historial de usuarios. Tabla de decisión:

| | **Synapse** 1.165 | **Dendrite** 0.15.2 | **Conduit-family** (Conduit 0.10.15 / continuwuity 26.9.1 / tuwunel 1.9.4) |
| --- | --- | --- | --- |
| Estado upstream | **activo**, release cada 2 semanas | **maintenance-only**, repo archivado | bifurcado/vivo, comunidad chica, cada fork con su ritmo |
| DB | **Postgres 14+** (SQLite sólo tests) | Postgres recomendado (SQLite posible) | **sin Postgres**: RocksDB/SQLite embebido |
| RAM piso | 1GB / 2 cores (familia) | ~512MB | **512MB - 1GB / 1 core** |
| Escala | monolito + workers + Redis | monolito, **sin HA** | binario único |
| Element X / clientes nuevos | **sí** | **no** — faltan MSC4186 (simplified sliding sync) y MSC3861 (OIDC) | sí en los forks recientes, con verificación (**OPEN**) |
| Chart | **ESS community Helm** (oficial Element, mantenido) | chart oficial **pero abandonado en 0.14.6** | **sin chart oficial** → `app-template` |
| Madurez operativa | la más alta; toda la documentación y los problemas conocidos | baja, y el proyecto ya no recibe fixes | media-baja, forks con bus factor chico |

Decisiones:
1. **Synapse monolito** — elegido. Es el único con releases de seguridad continuos, soporte de Element X y un chart mantenido. Costo: Postgres (que ya sabés operar) y la cadencia de upgrades.
2. **Dendrite — rechazado.** Motivo único y suficiente: **maintenance-only con repo archivado y sin Element X** (falta MSC4186/MSC3861). Adoptar un servidor que ya no recibe fixes para guardar 500Mi de RAM es cambiar disponibilidad por memoria que te sobra (§2: usás 3% del headroom).
3. **Conduit-family — no elegido, sí documentado como válvula de escape.** Es la respuesta correcta si el requisito cambia a "Matrix en un nodo de 1GB sin base de datos". Trigger explícito de revisión: RAM libre del nodo < 2Gi **o** decisión de no operar Postgres para este servicio. Si se dispara, la elección entre Conduit/continuwuity/tuwunel se re-audita (ecosistema joven, forks divergentes: **OPEN** cuál está más vivo al momento de desplegar).
4. **Ambos — rechazado.** Duplica mantenimiento, parte usuarios e historial, y no aporta nada en single-node.

## 7. FINAL RECOMMENDATION

**Desplegar Matrix en el clúster, con Synapse monolito sobre CNPG Postgres 16, en su propio namespace `matrix`, con media en `longhorn-media-retain`. No desplegar nada hoy (S8): esto es la entrada de T5.**

Por qué (resumen de evidencia):
- **Recursos**: ~400m/~830Mi de requests y ~35Gi contra 6900m/26Gi de headroom (`docs/guides/capacity-vm-plane.md:31-32`). El argumento "Dendrite/Conduit para ahorrar RAM" no aplica a este nodo.
- **Uniformidad**: todas las piezas del molde existen ya (HelmRelease + chart ESS, CNPG, PVC retenido, CNP, HTTPRoute, ESO); lo nuevo son dos archivos de `well-known` y una decisión de federación.
- **Maintenance**: es cadencia de release de Synapse (2 semanas), no operación heroica; Renovate + merge firmado ya lo cubren.
- **Alerts**: el pipeline es ntfy y es independiente del chat; Matrix entra como *observado* (VMRule + scrape), nunca como transporte de alertas.

Rechazos: **host sin k8s** (pierde GitOps/CNP/ESO/Barman/inventario, y queda como excepción permanente — sólo defendible para uso personal sin federación) y **Dendrite** (maintenance-only, sin Element X).

### Lo que T5-deploy necesita (checklist, sin manifiestos acá)

1. **Decisiones previas al primer archivo** (bloqueantes):
   - `server_name` definitivo (inmutable después) y si **federamos** o no. Sin federación: no hay `8448`, no hay DNS público, no hay `well-known/server` — mucho menos superficie.
   - Autenticación delante: ¿`internal-gateway` + Authelia como el resto, o login propio de Synapse? (**OPEN**: Element Web detrás de Authelia tiene fricción de redirects; decidir antes de escribir el `HTTPRoute`.)
2. **`apps/matrix/base/`** — a plan, nothing authored yet: namespace.yaml, repository-helm.yaml (chart ESS pinneado como `OCIRepository`, molde `apps/forgejo/base/helm-release.yaml:9-12`), helm-release.yaml (Synapse, `strategy: Recreate` — single writer, molde `apps/forgejo/base/helm-release.yaml:16-31`), a storage/database-postgres.yaml (CNPG 16, 10Gi + 5Gi WAL, clase `longhorn-strict-local` según ADR-145), a storage/pvc.yaml (20Gi `longhorn-media-retain`), networking/cnp.yaml, networking/route-http.yaml, security/external-secret.yaml, observability/alert-rules.yaml + scrape-service.yaml.
3. **`apps/matrix/production/`**: sólo las cuatro categorías de `docs/conventions/kustomize-overlays.md:10-33` — hostname, tamaños, `server_name`/config de instancia, labels de entorno. Nada de forma.
4. **Secretos**: payload nuevo en `contracts/contract.yaml` (`k8s/matrix/synapse`: DB password, `macaroon_secret_key`, `registration_shared_secret`, `form_secret`) → `mise run bao:converge` → `mise run bao:audit`. Nunca SOPS bajo `apps/`.
5. **Backup**: `barmanObjectStore` a `s3://athanor-backups/matrix/` (§5.5 mínimo) + restore probado **antes** de invitar al primer usuario. El media store va a snapshots Longhorn, nunca a grupos de snapshot de DB (`docs/guides/storage-management.md:141`, exclusión §5.3).
6. **Retención**: `media_retention` con valores explícitos desde el día 1; sin eso el PVC crece sin freno.
7. **Lane de validación**: `k3d-local-dev` antes de tocar el clúster vivo, y para la federación ningún render prueba el datapath — se valida con pod conectando (`docs/conventions/chart-vehicle.md` regla 4). Si T5 incluye federación, esa prueba es obligatoria.
8. **Gates**: `wt hook pre-merge --dry-run` + `scripts/check-base-integrity.sh --base forgejo/main --all` + `mise run testing:contract`/`testing:workload`.
9. **Skill**: `workload-decision-review` (11 filas + chart vehicle) sobre `docs/conventions/deployment-intent.md` antes de escribir valores — es el orden que pide `docs/conventions/chart-vehicle.md` §"Decision order".

Riesgos residuales de esta recomendación (declarados, no medidos acá): cadencia de CVE de Synapse (mitigada por renovate, no eliminada); chart ESS puede traer opiniones que choquen con el molde (se resuelve con `values:` mínimos); federación = superficie pública nueva (por eso la decisión 1 es bloqueante).

## 8. Fuentes upstream

| Qué | Fuente | Estado |
| --- | --- | --- |
| Synapse (versión, cadencia, requisito PG 14+, mínimo 1GB/2 cores) | <https://github.com/element-hq/synapse> (releases + `docs/`) | VERIFIED por scout 2026-11-15; re-chequear pin al desplegar |
| Chart Synapse | <https://github.com/element-hq/ess-helm> | VERIFIED (community, mantenido) |
| Dendrite (maintenance-only, repo archivado, sin MSC4186/MSC3861) | <https://github.com/element-hq/dendrite> | VERIFIED; el chart queda **OPEN** (0.14.6, sin releases nuevas) |
| Conduit | <https://conduit.rs> | VERIFIED estado; **OPEN** madurez de forks |
| continuwuity | <https://github.com/continuwuity/continuwuity> | VERIFIED existencia; **OPEN** liveness al desplegar |
| tuwunel | <https://github.com/matrix-construct/tuwunel> | VERIFIED existencia; **OPEN** liveness al desplegar |

Lo que este doc **no** mide: rendimiento real de Synapse con la carga de este hogar, tiempo de `media_retention` sobre 20Gi, y el datapath de federación. Los tres son de T5, no de una auditoría de escritorio.

## 9. Addendum — acceso por tailnet (headscale) desde el celu (T5)

**Sí: el celu accede por headscale, sin exponer nada.** Headscale ya corre en el clúster (`apps/headscale/base/`, prefijo tailnet `100.64.0.0/10` en `headscale-server.yaml:38-39`, MagicDNS activo `:66`). Es el artifact #1 del threat model (network path): Element en el celu → app Tailscale contra tu headscale → hostname interno. Sin 8448 público, sin certs públicos, sin `well-known` público — y sin registro en Certificate Transparency que filtre el dominio.

Por qué conviene: E2EE intacto (llaves en devices, tailnet solo transporte); esquiva la fricción Element-detrás-de-Authelia (OPEN de §7); llamadas de voz/video van peer-to-peer por WireGuard.

Matices:
- **Sin federación** (uso personal/familia): tailnet-only es el modo más limpio. Ni DNS público ni `server_name` público apuran.
- **Con federación**: el server igual necesita 8448 público para otros servers, pero tus clientes siguen por tailnet — se expone el server, no tus devices.
- **Push sin Google**: por tailnet no hay FCM; la respuesta es UnifiedPush con tu ntfy como distributor (el alerts pipeline y el chat comparten la pieza). **OPEN** hasta probar Element X + ntfy-UP en este tailnet.
