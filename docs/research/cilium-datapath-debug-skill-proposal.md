# Propuesta — skill y convenciones para debuggear datapath de Cilium (borrador)

**Estado:** borrador. No hay skill creada todavía.
**Origen:** incidente del Gateway (2026-11-02 → 11-04). Postmortem:
`docs/research/postmortem-2026-11-04-gateway-proxy-return.md`.
**Problema que ataca:** el agente (yo) recorrió tres knobs equivocados y varias horas de
pistas falsas antes de llegar a la medición que resolvía todo. Eso es un defecto de
*conocimiento disponible*, no de capacidad de razonamiento — y es corregible con artefactos.

---

## 1. Diagnóstico del fallo del agente (no del sistema)

Cuatro causas concretas, cada una con su remedio:

| Causa | Qué pasó en el incidente | Remedio propuesto |
|---|---|---|
| **Falta un orden de medición** | Se empezó por política y knobs de datapath; la medición decisiva (`ss -tnpe`) llegó tarde | Ladder de evidencia (sección 4) |
| **Telemetría vacía leída como "todo bien"** | `monitor --type drop` sin eventos se tomó como "no hay drops" | Regla explícita: vacío ≠ sano |
| **Herramienta equivocada para "¿dónde murió el paquete?"** | Se intentó `xt_TRACE` (que además quedó detrás de NOTRACK) antes que `skb:kfree_skb` | Cheat-sheet con la herramienta canónica |
| **Knob-roulette en el cluster vivo** | Tres merge → reconcile → verificar, cada uno ~10 min y sin discriminador | Regla "un knob por ciclo, con discriminador previo" |

Merece decirse: la mayoría de las pistas falsas de la sesión anterior venían de razonar sobre
*configuración* cuando el problema era de *plano de observación*.

---

## 2. Artefacto propuesto A — skill `cilium-datapath-debug`

Ubicación: `.agents/skills/cilium-datapath-debug/SKILL.md`.
Trigger: `gateway 503`, `upstream connect timeout`, `cx_connect_fail`, `datapath`, `fingerprint`,
`ip rule`, `marca`, `skb`, `reply perdido`.

### Contenido mínimo (esquema)

1. **Fingerprints por familia de fallo** — tabla que lleva del síntoma a la primera medición:
   - 503 exacto a 5.0s + `cx_connect_fail == cx_total` ⇒ socket upstream / reply-path
   - 503 inmediato (<1s) ⇒ sin endpoints, política o connect rechazado
   - `000`/timeout sin respuesta ⇒ listener o ruta, verificar VIP sin SNI
2. **Ladder de evidencia** (sección 4 de este doc), en orden de costo.
3. **Cheat-sheet de comandos** con el *porqué* de cada uno.
4. **Anti-patrones** con el caso real: no concluir de telemetría vacía; no mergear knobs sin
   discriminador; no verificar con conexiones reusadas; no asumir que "el pod está sano"
   implica "el camino está sano".
5. **Mapa de las marcas de Cilium** (identidad en 16 bits altos, magic en `0xf00`) con el
   ejemplo `0x80b00` y qué implica cada combinación.
6. **Decisión de escalado:** cuándo esto deja de ser debugging y pasa a ser bug upstream
   (con el criterio de "el componente emite una marca para la que no existe ruta").

### Lo que la skill NO debe hacer

No debe duplicar `design-cilium-policy` (autoría de CNP) ni `k3d-local-dev` (validación). Su
dominio es **diagnóstico read-only en el nodo vivo**. Referencia, no copia.

---

## 3. Artefacto propuesto B — convención `.md`

Agregar a `docs/conventions/` un documento corto: **`datapath-evidence-ladder.md`**.

Contenido: el ladder canónico (sección 4) + la regla de "vacío ≠ sano" + la tabla de qué
herramienta responde qué pregunta. Razón para separarlo de la skill: la skill es procedimiento
del agente; la convención es la referencia que citan tanto agentes como humanos y que puede
mencionarse en un postmortem.

Y una extensión a la convención de postmortems (ver sección 5): todo postmortem debe tener una
sección **"por qué la observabilidad no lo vio"**. Sin eso, el postmortem no previene el próximo
incidente: solo lo narra.

---

## 4. Ladder de evidencia (el núcleo)

Ordenado por costo creciente. **No se salta un escalón sin haber descartado el anterior con una
medición, no con una hipótesis.**

| # | Pregunta | Medición | Costo |
|---|---|---|---|
| 0 | ¿El listener está vivo? | `curl` al VIP **sin SNI** | segundos, sin root |
| 1 | ¿Quién falla y hacia dónde? | `ss -tnpe \| grep <ip>` | segundos, sin root |
| 2 | ¿Qué implica la marca? | `ip route get <dst> mark <M>` | segundos, sin root |
| 3 | ¿Llegó al stack TCP? | delta `/proc/net/snmp` + `/proc/net/netstat` (idle vs fallo) | sin root |
| 4 | ¿Qué dijo el policy engine? | `cilium-dbg monitor --type drop` / `--related-to <ep>` | sin root (vía agente) |
| 5 | ¿Dónde murió el skb? | `tracepoint:skb:kfree_skb` | root, puntual |
| 6 | ¿Qué dice el proxy? | `cilium-dbg envoy admin clusters/metrics` | sin root (vía agente) |
| 7 | ¿Qué dicen las reglas del host? | `ip rule show`, tablas 2004/2005/2006 | root para escribir, no para leer |

Detalle que vale oro y que el incidente enseñó: **el escalón 0 evita una hora de pánico**. El
síntoma reportado era `000000` (parecía listener caído); medir el VIP sin SNI dio `404` en 2 ms
y movió todo el diagnóstico al upstream.

---

## 5. Artefacto propuesto C — harness

Tres cambios concretos, todos derivados de fricción real de este incidente:

1. **Excepción `doas` read-only, enumerada y temporal.** El patrón que funcionó: reglas
   `permit nopass aner cmd <bin> args <args exactos>` para comandos de lectura
   (`iptables -t * -L -v -n`, `ss -tnpe`, `dmesg`, `bpftool map show`, `ip rule show`), con
   remoción al cierre del incidente.
   **Regla dura:** nunca `permit ... cmd /tmp/<script>` — un script en `/tmp` que corre como
   root *es* root, porque el agente puede reescribirlo. La enumeración exacta es lo que hace
   auditable la excepción. Detalle práctico aprendido: OpenDoas 6.8.2 **no** soporta
   `/etc/doas.d/` (drop-ins ignorados en silencio) y aplica la **última** regla que matchea, así
   que las reglas `nopass` van al final del archivo.
2. **Regla de knob único.** Un cambio de knob por ciclo; el discriminador que lo justifica se
   mide *antes* del merge, y el ciclo termina con verificación en vivo y rollback listo. Si el
   knob no mueve el síntoma, se revierte en el mismo día (los tres knobs de este incidente
   quedaron revertidos en `#299`).
3. **Verificación con conexiones nuevas.** Cualquier "ya funciona" de un proxy con pooling
   exige forzar una conexión upstream nueva y confirmarlo con su contador
   (`upstream_cx_total`), no con un `200` que puede venir de una conexión que sobrevivió.

---

## 6. Artefacto propuesto D — extensión a la convención de postmortems

Añadir dos campos obligatorios al registro de postmortem (ver
`docs/conventions/ubiquitous-language.md`, entrada `postmortem`):

- **Gap de observabilidad:** qué no vio la telemetría y por qué. Sin este campo el postmortem
  narra el pasado pero no previene el futuro.
- **Desconocidos declarados:** lo que sigue sin explicación, con la hipótesis más fuerte y el
  dato que faltaría para probarla. Un postmortem que no admite lo que no sabe entrena al próximo
  agente a inventar.

---

## 7. Cómo se medirá que la propuesta sirve

No es "quedó linda la doc". Señales verificables:

- En el próximo fallo de esta familia, el tiempo hasta la primera medición del escalón 1
  (`ss -tnpe`) se mide y se compara. Objetivo: minutos, no horas.
- Cero ciclos de merge → reconcile → verificar sin discriminador previo.
- El postmortem del próximo incidente tiene las dos secciones nuevas completas.

Si dentro de dos incidentes nada de eso pasó, la skill es ceremonia y hay que borrarla.
