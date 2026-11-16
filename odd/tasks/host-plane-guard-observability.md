# host-plane-guard-observability — el guard del pre-mangle repara 226 veces y nada lo mira

El guard que mantiene el `RETURN` de `CILIUM_PRE_mangle` es estado de host fuera de
GitOps, ya gobernado por ADR-110. Lo que falta no es el registro: es que **su salud no
está en ninguna serie ni alerta**. Este ODD cubre esa observabilidad, no la existencia
del guard.

Status: **Cerrado** — T1-T6 verificados por efecto (PRs `#533`, `#534`, instalación en el host).
T7 queda como mejora declarada, no como deuda silenciosa. Date: 2026-11-16 (last Status Date).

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
| T1 | Inventario con `path:line` y confirmar que no hay otro lector | S1 | inline | este PR |
| T2 | Vehículo: **textfile collector de node-exporter** (ver abajo) | S1, S3 | inline, decisión registrada | este PR |
| T3 | Export de `last_run_timestamp_seconds`, `repaired_total` e `in_place` | S1 | test-first horizontal | este PR |
| T3b | `--collector.textfile.directory=/host/root/var/lib/cilium-pre-mangle-guard` | S1, S3 | writer | este PR |
| T4 | 4 alertas (stale, in_place, churn, absent) con umbral declarado | S2 | inline | slice 2, tras el install |
| T5 | Enmienda ADR-110 + TIL del hallazgo | S3, S4 | skill `adr-author` | este PR |
| T6 | Verificación por efecto (pending → firing → resolved) | S1, S2 | inline, con serie sintética | evidencia abajo |
| T7 | Artefacto en subdirectorio propio + runbook operativo | S1, S3 | inline | este PR |

## Decisión T2 — textfile collector de node-exporter (2026-11-16)

Las dos opciones que el ODD dejaba abiertas, medidas:

| Candidato | Estado medido |
| --- | --- |
| textfile collector de node-exporter | node-exporter corre con `hostRootFsMount.enabled: true` y `--path.rootfs=/host/root`, como uid 65534. El directorio de estado del guard es `aner:aner 0755` ⇒ agregar `--collector.textfile.directory=/host/root/var/lib/cilium-pre-mangle-guard` **no requiere mount nuevo, ni capability, ni credencial** |
| watcher que ya corre | **no existe**: ningún watcher del host lee `/var/lib/cilium-pre-mangle-guard`; el único lector del log es el humano |
| exporter propio en el nodo | descartado por S3: proceso y acceso nuevos al host por un dato de dos enteros |

Elegido el primero. La escritura queda en **el único escritor que ya existe** (el
guard, dentro de `record_outcome`), no en un segundo cron: dos productores del mismo
dato es cómo se desincronizan sin avisar.

**Orden de entrega, no negociable**: el script del host se instala **antes** de
mergear la VMRule. Al revés, `CiliumPreMangleGuardSeriesMissing` dispara un critical
que nadie puede resolver hasta que exista el `.prom` — un alerta que nace roja se
debilita en la primera semana.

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

- **L5** (2026-11-16, ejecución): T1 re-medido en el nodo — el cron corre cada minuto,
  `last-outcome: ok` a las 10:44:11-03:00 (3s antes de mirar), `repaired-total: 236`
  (eran 226). El guard **no** está caído: una alarma previa por mtime fue una lectura
  de zona horaria, no un hallazgo.
- **L6** (2026-11-16, decisión T2): textfile collector de node-exporter sobre el
  directorio de estado del guard; cero privilegio nuevo. Registro arriba.
- **L7** (2026-11-16, corrección de diseño que hizo el test): la primera corrida
  **repara**, así que su outcome es `repaired`, no `ok`. Exportar `in_place=0` ahí
  habría paginado en cada reparación legítima (≈1/hora). La serie se llama
  `cilium_pre_mangle_guard_in_place` y vale 1 para `ok|repaired`.

## Verificación por efecto (2026-11-16, en vivo)

**Productor.** Tras el install (sha256 `840b665d…` idéntico al repo), la siguiente
corrida del cron escribió `metrics.prom`, y la serie apareció en VictoriaMetrics:
`in_place = 1`, `repaired_total = 236`, `time() - last_run_timestamp_seconds = 24.3s`.

**Consumidor.** Con un `.prom` sintético (marcador `athanor_textfile_probe`):
`node_textfile_mtime_seconds` mostró el archivo, el marcador llegó a `vmsingle`
como `athanor_textfile_probe = 1`, y desapareció de la serie al retirar el archivo.

**Alerta.** Serie sintética `cilium_pre_mangle_guard_last_run_timestamp_seconds{sim="true"}`
con timestamp de hace 600s:
`ninguna → CiliumPreMangleGuardStopped/pending → …/firing → (retiro) → ninguna`.
Es el ciclo completo: parseo, evaluación, `for: 2m`, disparo, notificación y
resolución. En estado sano, ninguna alerta `CiliumPreMangle*` existe.

## Hallazgo H1 — un `.prom` ajeno puede tumbar el gather ENTERO

El primer intento del probe no llegó a VictoriaMetrics, y la causa no era la regla:
mi archivo declaraba el mismo nombre de métrica **sin la línea `# HELP`**. node-exporter
respondió, en cada scrape:

```
error gathering metrics: [from Gatherer #2] collected metric
cilium_pre_mangle_guard_last_run_timestamp_seconds label:{name:"sim" value:"true"}
gauge:{...} has help "Metric read from /host/root/.../metrics.prom, /host/root/.../zz-sim.prom"
but should have "Unix time of the last completed converge run."
```

client_golang rechaza el gather completo cuando dos samples del mismo nombre declaran
HELP distinto. Consecuencias, ambas importan:

1. **El directorio del textfile es un namespace compartido con blast radius de scrape
   completo.** Cualquier archivo ajeno con un nombre de métrica en conflicto borra
   *todas* las series del collector, no solo la suya.
2. **Eso es exactamente lo que `absent()` atrapa.** La cuarta alerta no es ceremonia:
   es la única que ve este modo de fallo, porque con el gather roto no hay serie que
   pueda estar stale.

Mitigación declarada (T7, no urgente): escribir el artefacto en un subdirectorio
propio (`$STATE_DIR/textfile/`) y apuntar el flag ahí, para que el blast radius del
directorio compartido desaparezca. Cuesta otro install del script en el host, así que
va junto al próximo cambio de ese script, no como operación suelta.

## T7 cerrado (2026-11-16)

El artefacto vive ahora en `$STATE_DIR/textfile/metrics.prom` (dir `0755`, archivo
`0644`) y el flag de node-exporter apunta a ese subdirectorio, que solo escribe este
script. Con eso el blast radius del hallazgo H1 queda fuera del alcance: un `.prom`
ajeno ya no puede tumbar las series del guard, porque no comparte directorio.

El procedimiento operativo que estaba repartido entre el `.cron`, la enmienda de
ADR-110 y este ODD (que se cierra) ahora es `docs/guides/host-plane-guard-operations.md`:
install, verificación por efecto, significado de cada alerta con primera acción,
rollback y modos de fallo. Un runbook que vive en un documento cerrado es el
incidente de la próxima sesión.
