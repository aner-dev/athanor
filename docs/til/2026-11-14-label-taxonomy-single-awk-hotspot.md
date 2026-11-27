# El `awk` al 100% no era del K3D loop: era el gate de label-taxonomy escaneando 33 veces el árbol

## Context

Con un agente corriendo un workflow de K3D, la PC se puso al 100% de CPU y en `bottom` se veía un `awk` al 25%. La lectura plana de `ps` sugería la cadena `mise run k3d:validate → bash mise/tasks/k3d/validate → xargs awk -v KEY=app.kubernetes.io/name` procesando ~600 YAMLs. El pedido fue paralelizar o limitar threads del spin up de K3D.

## Surprise

Tres correcciones, todas verificadas contra el repo.

**1. El `awk` nunca estuvo en la ruta k3d.** `mise/tasks/k3d/validate` no contiene ningún `awk` (stages: `flux check --pre`, `cilium status --wait`, `validate-cnp`/`dry-run=server`, `connectivity test`). El único `xargs awk -v KEY=` del repo es `scripts/check-label-taxonomy.sh:180`, corriendo en paralelo como gate manual — el `ps` plano se leyó como árbol. Sin `ps -ef --forest` (o `/proc/<pid>/cgroup`) la atribución es adivinanza. El cluster k3d en sí estaba en 0% CPU: limitar K3D no hubiera servido de nada.

**2. El hotspot real era O(K×N) single-thread.** El check 2 corría 3 barridas completas del árbol **por cada** una de las 11 keys enforced (grep `namespace.labels` + grep `- key:` + el `awk` de selectores con 2 `match()` por línea) = ~33 pasadas sobre ~618 YAMLs en **una sola** invocación `awk` (`xargs` sin `-P`, argv muy por debajo de `ARGMAX`). Baseline medido: 7.1s con 6.5s en user. El fix bachea a 3 pasadas totales: un `grep -nF -f` para hit_a, un `grep -nE '-\s*key:'` como superconjunto para hit_b, y un solo `awk` sobre archivos candidatos (con token selector **y** alguna key, intersección vía `grep -lE` + `grep -lF -f`) que emite `key\x1f file:line`, con `LC_ALL=C` en todo. Después cada key se refiltra barato con su predicado exacto original. Resultado: **0.63s, veredicto byte-idéntico** al baseline (mismo FAIL pre-existente `athanor.io/config`, Check 2 OK), más `test-gate-tool-parity.sh` y `test-gates-image-tools.sh` en PASS.

**3. El `2>/dev/null` casi esconde mi propia regresión.** En la primera versión del fix se me cayó el `/` de cierre de `/^---([[:space:]]|$)/`, el awk moría con `unterminated regexp`, el `2>/dev/null` lo convertía en resultado vacío y el check 2 reportaba 6 falsos huérfanos. Es exactamente la forma "error suprimido se vuelve resultado vacío" que el propio script documenta (el caso `rg -E` que nunca corrió). La comparación contra el baseline la pescó antes de entregar. La moraleja también aplica al fix: el prefilter de candidatos tiene que ser demostrablemente superconjunto (un archivo sin token selector o sin key jamás puede emitir un hit), nunca "parece que alcanza".

## Next time

Antes de paralelizar con `-P` (que usa *más* cores, lo opuesto a lo pedido), medir: `time` + `ps -ef --forest` primero, batching O(K×N)→O(N) después. Y en todo gate con `2>/dev/null`, comparar el veredicto contra el baseline ante cualquier refactor — si aparece un huérfano nuevo, es el refactor, no el repo.
