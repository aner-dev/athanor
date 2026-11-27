# Dónde viviría el state de Tofu: RustFS, cloud gratis, o ningún lado

Date: 2026-11-13. Context: ODD post-merge #434 + `docs/til/2026-11-13-opencode-400-vs-ctx-bar.md`.
Pregunta: ¿RustFS self-hosted o un cloud gratis es over-engineering para el state de `tofu/openbao`,
o es lo óptimo? ¿O mantener el PUT idempotente y refinarlo?
All claims tagged **VERIFIED** (primary source + URL o medición propia), **INFERRED**, u **OPEN**.

## 0. Punto de partida (VERIFIED, medido 2026-11-13)

- No hay `backend.tf`, no hay `.tfstate` en ningún checkout (HYGIENE-REPORT §"Backend / state inventory (re-confirmed: none)").
- Un `tofu apply` desde checkout stateless lee **28 recursos como "to add"** (mounts, PKI inclusive) — medido por el scout de la sesión (28 to-add).
- La arqueología (scout A, sesión 2026-11-13) prueba que **nunca hubo decisión de "stateless por diseño"**: A6 (`a92bcb4`) borró el camino de payloads sin wirear; ADR-088 §7 pone el backend remoto como *precondición a futuro*; `TODO.md:11-12` lo lista como pendiente.
- Camino vigente de facto: `.tf` como FORMA + `bao policy write` (PUT idempotente) para policies + `bao:converge` para KV. `tofu apply` prohibido desde checkout stateless (skill bao-operator).

## 1. Qué problema resolvería un backend (y cuál no)

El state cumple 4 funciones (opentofu.org/docs/language/state/purpose/): mapping config↔objeto,
grafo para destroy, metadata, cache de atributos (la única opcional). Sin state se pierde:
destroy ordenado/huérfanos, unicidad 1:1, locking entre escritores.

**INFERRED**: para el scope actual (`tofu/openbao`, ~28 recursos, un escritor, documentos
PUT-idempotentes, cero necesidad de destroy), el backend compraría exactamente dos cosas —
drift detection motorizada y semántica de destroy — y vendería a cambio operar storage,
credenciales, lockfile huérfanos y un objeto con secretos en claro. El constraint que manda
es el **scope**, no el storage.

## 2. Candidato A: RustFS self-hosted (veredicto scout: sí-pero)

- **-plano de datos OK.** El backend `s3` necesita PUT/GET/DELETE + `If-None-Match` (lockfile)
  + path-style; RustFS lo cubre desde PR #409 (estrategia heredada de MinIO).
  **Pero** la atomicidad del 412 siguió en reparación durante 2026 (#6798, #6801, #6421, #8625)
  y el gist de terceros que prueba races concurrentes corre contra 4 nodos — el homelab es
  1 nodo/1 drive, así que ese modo de falla no aplica, pero confirma que multi-nodo no está probado.
- **Bucket gratis:** `athanor-backups` ("system-level dumps (… OpenBao raft …)", ADR-047) con
  prefijo `tofu/` — cero cambios de chart. Lo que falta y no está en GitOps: `put-bucket-versioning`
  (sin undo ante un PUT malo), credencial dedicada (`rc admin user add`, AKID `A-Z0-9` puro),
  y ruta de credencial de host (ESO no sirve fuera del cluster; precedente `secret/data/host/…`).
- **Tráfico:** tofu corre en workstation → el S3 es ClusterIP puro, así que el state viaja por
  `kubectl port-forward`, nunca por el gateway. La CNP ya lo admite; exponer :9000 por Gateway
  sumaría superficie (TLS termina en Envoy, hop interno en plano).
- **Durabilidad (el punto débil):** PVC `local-path-retain` de un nodo, no Longhorn; Velero escribe
  *hacia* RustFS así que no lo respalda; historial de PVs huérfanos (ADR-098). Estado en RustFS =
  copia única en un PV local con falla correlacionada: si muere el nodo, mueren la bóveda que el
  state describe y el state que la reconstruye. Sin segunda copia, es peor que no tener backend.
- **Costo:** setup ≈ medio día + dry-run no-op; operación: re-probar el 412 en cada bump del chart,
  ceremonia de rotación de 3 pasos, borrar `.tflock` huérfanos a mano, copia externa periódica.
  Un state ilegible solo se descubre en el siguiente `plan` (cero alertas específicas).

## 3. Candidato B: cloud gratis externo

| Proveedor | Free permanente | Tarjeta | `use_lockfile` | Egress |
|---|---|---|---|---|
| Cloudflare R2 (10 GB, 1M writes/10M reads) | Sí ("Forever Free") | **Sí** (checkout R2) | Sí, pero bug #4405: 412 contra el lock propio → lock huérfano que bloquea todo hasta borrarlo a mano | Gratis ilimitado |
| Backblaze B2 (10 GB) | Sí | No | **No** (501 Functionality not implemented) → correr sin lock | 3× lo almacenado, luego $0.01/GB |
| OCI Always Free (20 GB, 10 TB egress) | Sí | Sí | No verificado | 10 TB/mes |
| Storj / Supabase / IDrive | No (trial expira / proyecto se pausa a los 7 días) | — | — | — |

- **Compat knobs reales:** `endpoints.s3` custom + `region = "auto"` + `skip_*` + `use_path_style`;
  `skip_s3_checksum` obligatorio en R2 (`STREAMING-UNSIGNED-PAYLOAD-TRAILER` sin él).
- **El problema central no es el precio, es el contenido:** el provider Vault persiste en el state
  todo secreto leído o escrito, en claro (`sensitive` solo oculta el CLI; leaks documentados como
  `oidc_client_secret` #2206). Sacarlo a un tercero convierte el bucket en *el* almacén de
  credenciales: el vector realista no es "Cloudflare lee" sino replay (state viejo) y borrado
  (pérdida → el siguiente apply regenera secretos).
- **Cifrado de state (key provider `openbao`/Transit):** verificado en caso real — el objeto queda
  `{encrypted_data, …}`, el proveedor solo ve ciphertext. **Atenúa, no resuelve:** los docs dicen
  explícito que no protege contra pérdida ni replay; metadata (`serial`, `lineage`) queda en claro;
  renombrar el key provider rompe la lectura (#1605); y el huevo-y-gallina es crítico — con KEK de
  Transit, el state de la bóveda solo se lee si la bóveda está viva, así que no sirve para
  reconstruirla desde cero (mitigación: bloques `fallback` o PBKDF2 para el stack raíz).
- **Automatizable con agentes: sí a medias.** Bucket, token scoped, bloque backend, `init -reconfigure`,
  snapshot periódico: todo scripteable. **Exige humano:** crear cuenta, checkout con tarjeta/PayPal,
  2FA, aceptar ToS y riesgo de billing (R2 no tiene hard cap, solo budget alerts), y desbloquear a
  mano el lock huérfano del #4405 cuando aparezca.

## 4. Análisis crítico: ¿over-engineering?

Pregunta mejor: ¿qué compra cada vía *para este scope*?

- **R2/B2:** resuelven "dónde guardar el objeto" a cambio de cuenta+tarjeta+billing abierto (R2),
  lock roto o ausente, blast radius externo, y chicken-egg si se cifra. Para 28 recursos con un
  escritor, el objeto guardado vale menos que su custodia. **INFERRED: desproporcionado hoy.**
- **RustFS:** cero terceros y misma confianza que ya tenés, pero hereda la peor propiedad posible
  para un state: falla correlacionada con lo que describe, en copia única, sin versioning ni
  respaldo. Hacerlo bien (versioning en GitOps + segunda copia + credencial host + re-test del 412
  por bump) es un mini-lane de storage, no "un bloque backend". **INFERRED: correcto solo si se
  paga ese precio completo; a medias es peor que nada.**
- **PUT idempotente + refinar:** elimina el objeto, el lock, el tercero y el blast radius, al precio
  ya conocido (sin drift motorizado, sin destroy, sin `-target`). Para documentos idempotentes con
  un escritor, esas tres ausencias hoy no duelen: nunca se destruye nada de `tofu/openbao` por
  diseño, y el drift lo cubre `bao:audit --live` a nivel valores.

**Veredicto: mantener PUT y refinarlo; no montar backend.** No porque "el state sea malo", sino
porque el scope actual no contiene el problema que el state resuelve. El trigger que reabre esto
es explícito (§6).

## 5. Refinos concretos del camino PUT (baratos, en-scope)

1. **Read-back diff en `bao:audit`:** comparar HCL renderizado vs `bao policy read` y fallar con
   exit≠0 ante divergencia — drift detection honesta a nivel valores (no detecta ausencias, decirlo).
2. **Deuda `tofu converge` documentada:** la policy vive por PUT; el `.tf` sigue siendo FORMA.
   Registrar que convergen sin deuda solo si el HCL renderizado == lo vivo (el check de (1)).
3. **Guard existente:** `tofu:bao:apply` debe negarse con state vacío (ya está en el skill; llevarlo
   al wrapper si se quiere enforcement en vez de doctrina).
4. **Cifrado sin backend:** si algún día el state local vuelve (p.ej. `flux-bootstrap`, que *sí*
   necesita state local por `main.tf:3`), cifrarlo es independiente del backend.

## 6. Trigger de reapertura (condiciones, no fecha)

Abrir el lane del backend cuando aparezca **cualquiera**: (a) necesidad de destroy/rotación
destructiva gobernada; (b) segundo escritor concurrente (humano + agente, o dos agentes);
(c) recursos con dependencias create-before-destroy o no idempotentes; (d) auditoría que exija
plan-before-apply como gate. Hasta entonces, el backend es costo sin beneficio medible.

## 7. OPEN

- Tag/imagen real del server RustFS (bloquea cualquier prueba de `If-None-Match`).
- Estado del bug R2 #4405 (cerrado sin fix al medir).
- Soporte de conditional writes en OCI/B2 (no verificado en docs primarias).
- Provider `openbao/vault` dedicado en el registry (RFC abierto, namespace TBD).
- `opentofu#907` sigue abierto: la puerta formal a backend-Vault no está cerrada al 100%,
  aunque la política explícita es no agregar backends al core.
