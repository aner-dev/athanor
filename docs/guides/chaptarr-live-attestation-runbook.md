# Chaptarr Phase A — runbook de attestation live (W3/W7/W8/W9)

**Veredicto: runbook solamente.** Este documento no ejecuta nada en el cluster live. Las filas W1/W2/W4/W5/W6 ya están llenadas en el lane disposable; la aceptación de Phase A todavía exige W3/W7/W8/W9 en live, ejecutadas por el operador humano, con evidencia fechada (`odd/literature-realm/testing-plan.md:253,275-290`).

## Skill

Usar `.agents/skills/chaptarr/SKILL.md` con `.agents/skills/chaptarr/references/chaptarr-api.md`: la skill provee el patrón de curl in-pod que deriva la key sin imprimirla y la tabla de endpoints exactos. Este runbook sigue siendo el contrato de evidencia; ningún comando acá autoriza ejecución live sin el gate humano registrado.

## Precondiciones

1. El PR del piloto fue mergeado y Flux reconcilió `forgejo/main`; `HelmRelease/media-chaptarr` está `Ready=True`.
2. Hay un solo writer en el cluster live. Ningún other lane hace pre-merge probes contra live.
3. El operador elige y autoriza cada mutación; el agente ejecuta el `delete`, el import y el refresh bajo gate registrado, y captura la evidencia. W8 sigue siendo veredicto humano.
4. Se registra el artifact desplegado (`revision` del HelmRelease) antes de empezar.
5. No se imprime la API key: vive en `/config/config.xml`, y cualquier comando que la exponga invalida la corrida.

## Responsabilidades

| Acción | Quién | Por qué |
|---|---|---|
| `kubectl delete pod` (W3) | humano autoriza / agente ejecuta | Mutación live con gate registrado; el agente captura antes/después |
| Import masivo desde la UI o API (W7) | humano elige / agente ejecuta | Requiere el corpus real; el agente no elige la muestra |
| Comparación UI vs disco (W8) | humano | "Pertenece a otro título" no es decidible por máquina |
| Refresh de autor desde la UI o API (W9) | humano elige / agente ejecuta | Dispara la pata de metadata por gost; el agente no elige el `authorId` |
| Comandos de lectura y captura | agente u operador | `exec`, `logs`, `grep`, `sha256sum` son read-only |
| Veredicto y cierre del tracker | humano | Aceptar o abrir fix-round es decisión de dueño |

## Plantilla de evidencia

Copiar para cada corrida y pegar en `odd/tasks/literature-realm.md` `## Log`:

```text
Lxx (attestation live, YYYY-MM-DD):
- artifact/revisión:
- operador:
- comandos ejecutados (exactos):
- stdout/stderr resumido (sin API keys):
- W3: PASS/FAIL — digest antes/después, db_ok
- W7: PASS/FAIL — grep count, /ping después
- W8: PASS/FAIL — mismatches, conteos, fecha de la comparación
- W9: PASS/FAIL — grep 407, attest de metadata
- observaciones / bloqueos:
```

## W3 — persistencia de `/config` bajo pod delete

Dueño: humano autoriza la mutación; el agente la ejecuta con el gate registrado y captura antes y después.

```zsh
kubectl -n media exec deploy/chaptarr -c chaptarr -- sha256sum /config/config.xml > /tmp/chaptarr-cfg-before.txt
# AGENTE, tras gate registrado:
kubectl -n media delete pod -l app.kubernetes.io/name=chaptarr
kubectl -n media wait --for=condition=Ready pod -l app.kubernetes.io/name=chaptarr --timeout=300s
# LECTURA:
kubectl -n media exec deploy/chaptarr -c chaptarr -- sh -c 'sha256sum /config/config.xml; test -s /config/chaptarr.db; echo db_ok=$?'
```

**PASS**: `db_ok=0` y el digest del `config.xml` es idéntico al guardado.
**STOP**: digest distinto, `db_ok != 0`, o el pod no vuelve a `Ready` en 300 s. No reintentar sin diagnóstico.
No prueba: resistencia a falla de nodo o Longhorn (eso es P5/backup lane).

## W7 — #119 bajo import grande

F6 entrega el literal `SQLite Error 5: 'database is locked'` y el síntoma `authors/diff` 400. El diagnóstico de "leaked transaction" es del reportero, no confirmado upstream.

1. Humano dispara un import de autor grande desde la UI.
2. Alternativa API (mismo gate humano): con el PR mergeado, un solo writer y la autorización registrada en `odd/tasks/literature-realm.md` `## Log`, el humano elige el autor/carpeta y dispara `POST /api/v1/author/import` o un `POST /api/v1/command` conocido (`RescanFolders`) con el patrón de curl in-pod de `.agents/skills/chaptarr/references/chaptarr-api.md`. No existe endpoint para importar todo el corpus; el agente no elige la muestra, pero tras la autorización registrada ejecuta el POST y consulta `GET /api/v1/command` y `GET /api/v1/pendingauthorimport` (`OverallStatus`, `AttemptCount`, `MaxAttempts`, `LastError`), registrando el resultado.
3. Al terminar:

```zsh
kubectl -n media logs deploy/chaptarr --since=2h > /tmp/chaptarr-import.txt
grep -c 'database is locked' /tmp/chaptarr-import.txt
```

**PASS**: `0` líneas y `/ping` sigue `200` (reutilizar el comando de W4).
**Caveat**: un `0` prueba "sin ese literal en las últimas 2 h", no "sin leak". Registrar el tamaño del import y la hora.

## W8 — #376 EPUB bundle mis-match

Issue #376: `title: Threshing Day` fue matcheado a "Fourth Wing, Iron Flame" por `subjects`/`genres`, con BookId 335 en vez de 311 y `importBlocked`.

1. Humano importa/verifica una muestra de la biblioteca real desde la UI.
2. Agente u operador captura el árbol:

```zsh
kubectl -n media exec deploy/chaptarr -c chaptarr -- ls -R /data/media/books > /tmp/books-tree.txt
```

3. Humano compara la lista de la UI contra el árbol y firma la comparación con fecha.

**PASS**: 0 libros cuyo set de archivos pertenece a otro título, y el conteo en disco coincide con el attestado en UI.
**Caveat**: la comparación es humana; ningún campo list/detail in-cluster hace esto machine-decidable.

## W9 — metadata por gost

1. Humano refreshea un autor desde la UI.
2. Alternativa API (mismo gate humano): el humano elige `authorId` y, con un solo writer y la autorización registrada, dispara `POST /api/v1/command` con `{"name":"RefreshAuthor","authorId":N,"rescanFolders":false,"refreshMetadata":true}` usando el patrón de curl in-pod de `.agents/skills/chaptarr/references/chaptarr-api.md` (N = id elegido). El agente ejecuta el POST tras la autorización registrada, lee después `GET /api/v1/command` y `GET /api/v1/author/{id}` y registra el resultado.
3. `GET /api/v1/system/proxy/debug` confirma la configuración del proxy: **no prueba** que el packet haya atravesado gost.
4. Agente u operador captura:

```zsh
kubectl -n media logs deploy/chaptarr --since=30m > /tmp/chaptarr-meta.txt
grep -c '407' /tmp/chaptarr-meta.txt
```

**PASS**: 0 ocurrencias de `407` **y** el operador attest que el autor volvió con metadata.
**Caveat**: no se observa el packet en gost; "pasó por el proxy" se infiere del fall-closed, no se mide directamente. Si hay `407` o error de conexión, la pata falló cerrada y W9 es FAIL.

## Cierre

- Si las cuatro filas pasan: registrar la attestation fechada y actualizar el veredicto del workload. La aceptación requiere además las filas disposable (ya llenas) y el par `testing:contract`/`testing:workload` sin `INCOMPLETE` en el lado aplicable.
- Si alguna falla: no marcar PASS. Abrir fix-round con el literal, hora, artifact y sample; W7/W8 son candidatos a bug real del pin `v0.9.1000`.
- Ninguna corrida del runbook autoriza Phase B (adquisición/indexer). Eso sigue siendo una decisión humana separada.

## Fuentes

- `odd/literature-realm/testing-plan.md` §4 y §6 (W3/W7/W8/W9, veredicto y criterio de `accepted`).
- `docs/adr/122-l7-dns-egress-standard.md` (por qué la metadata va por proxy, no por `toFQDNs`).
- `apps/media/chaptarr/base/networking/cnp.yaml` y `apps/media/chaptarr/base/helm-release.yaml` (contrato live de egress y estado).
