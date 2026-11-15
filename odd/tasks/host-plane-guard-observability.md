# host-plane-guard-observability — el guard del pre-mangle repara 226 veces y nada lo mira

El guard que mantiene el `RETURN` de `CILIUM_PRE_mangle` es estado de host fuera de
GitOps, ya gobernado por ADR-110. Lo que falta no es el registro: es que **su salud no
está en ninguna serie ni alerta**. Este ODD cubre esa observabilidad, no la existencia
del guard.

Status: Active — inventario medido, vehículo por decidir. Date: 2026-11-16 (last Status Date).

## Specs

- **S1** La salud del guard es observable **desde fuera del host**: la edad de
  `last-outcome` y el valor de `repaired-total` quedan expuestos como series
  consultables desde el cluster, sin leer el nodo a mano.
- **S2** Una alerta dispara cuando el guard **deja de trabajar**: `last-outcome` más
  viejo que un umbral declarado, o `repaired-total` estancado mientras el chain se
  reconstruye. El umbral es una decisión, no un número inventado acá.
- **S3** El vehículo **no introduce privilegio ni credencial nuevos**: el dato se
  produce en el host y se publica por el camino de scrape existente, o por un watcher
  que ya corre. Nada de un exporter con acceso nuevo al nodo.
- **S4** El mecanismo sigue siendo **host-plane** (ADR-110): este ODD agrega
  observabilidad, **no** mueve el guard a GitOps. Moverlo requiere su propia decisión,
  porque el guard existe justamente porque el chain lo reconstruye el agente.

## Evidencia medida (2026-11-16, en el nodo — este host es `athanor-node-01`)

| Hecho | Valor |
| --- | --- |
| `/etc/cron.d/cilium-pre-mangle-guard` | presente (5-11) |
| `/usr/local/sbin/cilium-pre-mangle-guard` | presente (6-11), **sha256 idéntico al repo** (`583bed786102b6e8`) |
| `/var/lib/cilium-pre-mangle-guard/last-outcome` | `ok` |
| `/var/lib/cilium-pre-mangle-guard/repaired-total` | **226** en 9 días (~una reparación por hora) |
| Regla viva | `-A CILIUM_PRE_mangle -m mark --mark 0xf00/0xf00 -j RETURN`, primera del chain |
| Quién lo lee en el repo | **nadie**: ningún check, gate ni test consulta esas series |
| Test existente | `tests/scripts/test-cilium-pre-mangle-guard.sh` valida la **lógica del script**, no el estado del host |

**Lectura:** la regla no está puesta por inercia, está puesta **porque se repara**. Eso
prueba que la corrección es **necesariamente continua**; no prueba que esté
garantizada. Si el cron muere, el Gateway se degrada sin señal y ningún gate del repo
lo nota — y el contador que lo delataría ya existe y no lo mira nadie.

## Tasks

| ID | Tarea | Spec | Ruta | Commit |
| --- | --- | --- | --- | --- |
| T1 | Inventario del mecanismo con `path:line` (script, cron, env, estado) y confirmar que no hay otro lector | S1 | inline | pending |
| T2 | Decidir el vehículo de export (textfile collector de node_exporter, si existe en el stack, vs watcher que ya corre) | S1, S3 | decisión humana | pending |
| T3 | Implementar el export de `last-outcome` (como timestamp) y `repaired-total` (contador) | S1 | writer | pending |
| T4 | VMRule con las dos alertas y umbral declarado; exclusión de la alerta ruidosa si la reparación es normal | S2 | skill `alerts-pipeline` | pending |
| T5 | Enmienda a ADR-110 (la salud ahora es observable) + TIL del hallazgo de las 226 reparaciones | S3, S4 | skill `adr-author` | pending |
| T6 | Verificación por efecto: parar el cron en una ventana controlada y ver la alerta disparar y resolverse | S1, S2 | lane descartable / ventana | pending |

## Log

- **L1** (2026-11-16, humano): «prosegui con todo lo post-merge. Communication, fix,
  testing, execution, etc».
- **L2** (2026-11-16, lane del datapath, verbatim): «el cron existe, corre y ha
  trabajado … `/var/lib/cilium-pre-mangle-guard/repaired-total: 226` … log: "ok: guard
  present and first (repairs so far: 226)" … 226 reparaciones en 9 días».
- **L3** (2026-11-16, verificación propia en el nodo): cron y binario presentes,
  sha256 idéntico al repo, `last-outcome: ok`, `repaired-total: 226`; y corrección del
  encuadre del lane: **el repo sí registra la dependencia** — ADR-110, enmienda
  2026-11-06, cubre exactamente este guard (`scripts/cilium-pre-mangle-guard.sh`
  líneas 103-105). Por eso este ODD cubre **observabilidad**, no registro.
- **L4** (2026-11-16, decisión de alcance): el guard **no** se mueve a GitOps en este
  ODD (S4). El contador sube porque el agente reconstruye el chain; un guard que
  corriera dentro de la reconciliación competiría con el agente que lo borra.
