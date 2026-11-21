# Honor X6a Plus — baseline de borde medida (research)

Status: research, 2026-11-12. Origen: segunda sesión peer de análisis, que
midió **en el dispositivo real** (la primera, `docs/research/droiddesk-edge.md`,
leyó el upstream de DroidDesk sin tocar el teléfono). Esta sesión no re-midió
nada: cita el handoff (verbatim en `odd/tasks/zeroclaw-mobile-agent.md` L11).
Contexto de plan: `odd/tasks/zeroclaw-mobile-agent.md` S8/S9 (propuestas) y S10
(propuesta que sale de esta nota).
Alcance: **solo análisis**. No se instala, no se configura el teléfono, no se
escribe manifiesto, no se toca el clúster, no se crea convención normativa.

**Regla de datos de este documento: whitelist only.** Sólo se publica lo que la
regla de datos del handoff permite — modelo, familia de SoC, ABI, versión de OS,
nombre de archivo de regla del host, IDs de clase USB y **veredictos on/off**.
Ningún identificador crudo (serie, IMEI/MEID, MAC, IP, número de SIM o de
teléfono, fingerprint del aparato) aparece acá, y ninguno se inventó allí donde
el handoff no lo traía. El split whitelist/blacklist y la regla ZDR están
propuestos, no decididos: `docs/conventions/mobile-data-boundary.md`
(**PROPUESTO 2026-11-12, pendiente de aprobación humana — no normativo**).

Etiquetas de evidencia:
**MEASURED** = medido en el dispositivo físico por la sesión peer (citado del
handoff, no re-medido acá);
**VERIFIED** = leído en este repo (`path:line`);
**INFERRED** = consecuencia de la evidencia sin medición propia;
**OPEN** = hay que medirlo antes de decidir.

## 0. Respuesta corta

| Pregunta | Respuesta |
| --- | --- |
| ¿Qué sabemos del aparato? | Es un arm64-v8a, Android 14, SoC MediaTek `mt6765` — o sea **sin GPU Adreno** (MEASURED). |
| ¿Qué cambia eso para DroidDesk? | Que la aceleración disponible es **Zink o software**, y que el desktop deja de ser el default: es una consecuencia del test de DP Alt Mode, no una decisión de arranque. |
| ¿Funciona el camino USB? | **No todavía.** La regla udev del host quedó aplicada y el aparato enumeró **una vez** y se cayó (MEASURED). El camino USB sellado queda **postergado**, no descartado. |
| ¿Bloquea eso el plan? | No. El camino de control del plan es wireless (tailnet + ntfy) y esos valores ya están en la referencia. USB era la conveniencia, no el canal. |
| ¿Se instala algo ya? | No hay decisión. Los pendientes (§4) son tests, no instalaciones, y S8/S10 siguen siendo propuestas. |
| ¿Dónde vive la banca/fintech? | En `odd/tasks/waydroid.md` (BASIC-only, NOGO de evasión). Este documento lo referencia y **no lo duplica**. |

## 1. Baseline medida — whitelist

Lo único que este documento publica del aparato, y el estado de cada fila:

| Dato | Valor | Estado |
| --- | --- | --- |
| Modelo / marca | `WDY-LX3` / HONOR | MEASURED (coincide con `docs/guides/hardware-inventory.md:36`) |
| OS | Android 14 | MEASURED (coincide con MagicOS 8.0 en el inventario) |
| ABI | `arm64-v8a` | MEASURED |
| SoC | `mt6765` = MediaTek Helio G36 | MEASURED |
| Clase de GPU | **sin Adreno** (MediaTek) | MEASURED por ausencia: la fila Turnip (Mesa freedreno Vulkan) queda **inerte** en este aparato — misma conclusión que `droiddesk-edge.md` §4.4 |
| RAM / storage / display / batería | **no re-medido en esta sesión** | VERIFIED: SSOT en `docs/guides/hardware-inventory.md` § "Client endpoints" — se referencia, no se copia |

**INFERRED:** `arm64-v8a` + Android 14 + SoC MediaTek es exactamente la
combinación que hace que "un shell Linux real en el bolsillo" sea *posible*
(Proot y chroot existen para esta combinación) y que el **escritorio** sea la
parte cara: sin Adreno no hay aceleración por Turnip, así que todo lo gráfico
paga el precio del SoC de gama media que el inventario ya registró. La política
del repo ya cerró esa clase por otro lado
(`docs/guides/mobile-hardware-reference.md:52-55`: nada de análisis,
transcoding ni escritura on-device), así que este baseline **no contradice nada
vigente**: lo precisa.

## 2. Lo que se probó: udev en el host y el camino USB

**MEASURED** (host, esta vez sí medido en el equipo; el handoff lo reporta como
aplicado):

| Pieza | Estado observado |
| --- | --- |
| Regla udev del host | `51-honor.rules`, match `339b`, `MODE="0666"` — **aplicada** |
| Enumeración USB del aparato | **una vez, y después se cayó** |
| Causa | **OPEN**: la evidencia no distingue entre problema **físico** (cable/puerto/contacto) y problema de **modo** (la opción de USB del teléfono, que MagicOS no siempre deja fija) |
| Camino "USB sellado" (adb/scrcpy por cable, transferencia con el teléfono bloqueado) | **postergado** por esta observación |
| Valores wireless del canal | **ya están en la referencia** — tailnet (Headscale) + `https://ntfy.athanor.local`; no dependen de USB |

**INFERRED:** un aparato que enumera una vez y se cae no está listo para ser
pieza de un procedimiento repetible, así que postergar el camino sellado es lo
correcto — no un fracaso. Y el orden importa: el canal de control del plan
(S1 ntfy, S5 gateway en tailnet) es wireless por diseño, de modo que el USB es
la vía de **conveniencia** (adb, transferencia, scrcpy) y su caída no bloquea
ninguna fase.

**INFERRED (higiene, no medición):** `adb` sigue siendo el camino donde los
secretos se corrompen — `adb shell input text` pega con autocaps y sin commit
confiable; el humano tipea, el agente navega
(`docs/guides/mobile-hardware-reference.md:66-71`). Cualquier reanimación del
camino USB hereda esa regla sin excepción.

## 3. Mapeo a DroidDesk

DroidDesk en sí (qué es, scripts de ciclo de vida, gotchas, licencia) está en
`docs/research/droiddesk-edge.md` y **no se repite acá**. Lo que aporta esta
medición es el veredicto por pieza en *este* aparato.

| Pieza | Cómo queda en el Honor X6a Plus | Estado / veredicto |
| --- | --- | --- |
| **Render** | Sin Adreno no hay Turnip, así que el camino gráfico es **Zink** (OpenGL sobre Vulkan) y, detrás, software. | REPEATED (el handoff nombra "Zink/software") + INFERRED (mecanismo). **OPEN**: cuál de los dos cae en la práctica y con qué coste — no se midió ni un frame. |
| **Desktop** | El handoff recomienda **XFCE o LXQt** si hay uso con monitor. | REPEATED. **INFERRED**: entre los dos, LXQt es el más liviano y por eso el único defendible en un SoC gama media; pero la clase "escritorio on-device" ya está descartada como default por el dispositivo medido (`mobile-hardware-reference.md:52-55`). Desktop queda **condicionado al DP Alt Mode** (§4.1), nunca de arranque. |
| **chroot vía Magisk** | El handoff reporta chroot como **viable** en el aparato. | REPEATED. **INFERRED**: la sesión base de S8 es Proot (sin root); chroot es la **escalada** y pide root real, con el radio de daño que eso implica en el dispositivo. Consecuencia: **refuerza S9** (cero secretos del homelab en el teléfono) — con más poder local, menos credenciales locales, no más. |
| **Sesión persistente** | `tmux` adentro de Termux sigue siendo la única capa de persistencia real. | INFERRED (coincide con `droiddesk-edge.md` §4.1): MagicOS/EMUI matan procesos con la pantalla apagada; nada que asuma "el proceso sigue vivo" es un supuesto, es una apuesta. |

## 4. Pendientes (tests, no instalaciones)

### 4.1 DP Alt Mode — OPEN

**Qué se mide:** si el puerto USB-C de este aparato saca video a un monitor o
dock. **Por qué decide:** es la única puerta que puede reabrir la conversación
de escritorio (§3), y con ella la elección XFCE vs LXQt. **Cómo se mide:** un
test de efecto (conectar, ver si hay señal y si Android cambia de modo), no una
ficha de producto. Hasta entonces, "escritorio" sigue fuera de alcance.

### 4.2 scrcpy-over-USB — OPEN

**Qué se mide:** `scrcpy` sobre cable, que hoy está tapado por el
enumerar-y-caerse de §2. **Por qué decide:** es la diferencia entre un espejo de
pantalla por cable (bajo riesgo, cero red) y el camino tailnet. **Estado:** el
camino USB está postergado hasta que la enumeración sea estable; el pendiente no
se cierra con una regla udev nueva, se cierra con una enumeración repetible.

### 4.3 DroidDesk/Termux edge + cerebro en el homelab — OPEN

**Qué se mide:** el patrón de S8 punta a punta — Termux (+Proot) + `tmux` en el
teléfono como **ejecutor**, con el cerebro siempre encendido en el homelab
(S1/S5). Sigue atado al **censo Termux/ROI** de S7: sin saber qué corre hoy en el
teléfono, "Termux+Proot" es preferencia, no decisión. El contraargumento que S8
tiene que vencer no cambió: `ssh` + `tmux` **en el host** hace casi todo esto con
cero instalación en el aparato (`droiddesk-edge.md` §6.6).

## 5. No duplicación (punteros, no copias)

| Canónico | Qué vive ahí | Qué **no** se toca acá |
| --- | --- | --- |
| `odd/tasks/waydroid.md` | Banca/fintech BASIC-only, investigación de **evasión NOGO**, puente web + `scrcpy` | Nada de banca, nada de NOGO, nada del puente. Este documento sólo lo referencia. |
| `docs/research/droiddesk-edge.md` | Anatomía de DroidDesk: licencia, scripts de ciclo de vida, Pi Bridge, gotchas (procesos hijos, F-Droid-only, Termux-X11 nightly, Turnip/software, COMPLIANCE.md) | Nada de eso se repite; acá sólo se decide **qué aplica a este aparato**. |
| `docs/guides/hardware-inventory.md` | Fila medida del dispositivo (SoC, RAM, storage, display, batería, OS) — SSOT | Ningún dato de esa tabla se copia; se cita. |
| `docs/guides/mobile-hardware-reference.md` | Política Android-only, doze medido, límites del SoC, higiene de `adb` | Ninguna política de cliente se reescribe acá. |
| `docs/conventions/mobile-data-boundary.md` | Split whitelist/blacklist + regla ZDR + publicación sólo de veredictos — **PROPUESTO** | No es normativo hasta aprobación humana; este documento lo obedece como si lo fuera. |

## 6. Fuentes

- Handoff peer 2026-11-12 (segunda sesión), citado verbatim en
  `odd/tasks/zeroclaw-mobile-agent.md` L11.
- `odd/tasks/zeroclaw-mobile-agent.md` — S1–S10.
- `docs/research/droiddesk-edge.md` — anatomía de DroidDesk y gotchas.
- `docs/guides/hardware-inventory.md` — fila del dispositivo (SSOT).
- `docs/guides/mobile-hardware-reference.md` — política Android-only, doze,
  límites del SoC, higiene de `adb`.
- `docs/conventions/mobile-data-boundary.md` — regla de datos (PROPUESTA).
- `odd/tasks/waydroid.md` — canónico para banca/NOGO/puente web+scrcpy.
