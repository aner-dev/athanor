# DroidDesk — Linux-on-Android como ejecutor de borde (research)

Status: research, 2026-11-12. Origen: sesión peer de análisis que verificó el
repo upstream en vivo; esta sesión **no** volvió a medirlo. Contexto de plan:
`odd/tasks/zeroclaw-mobile-agent.md` (S1–S7 ejecutadas, S8/S9 propuestas por
esta nota, L10 con el handoff citado).
Alcance: **solo análisis**. No se instala nada en el teléfono, no se escribe
manifiesto, no se toca el clúster, no se crea convención normativa (eso queda
como propuesta que el humano aprueba o descarta).

Etiquetas de evidencia:
**VERIFIED** = leído en este repo (`path:line`) o medido en esta sesión;
**REPEATED** = reportado por la sesión peer contra la fuente primaria, no
re-medido acá (el repo upstream no se consultó desde esta sesión);
**INFERRED** = consecuencia de la evidencia sin medición propia;
**OPEN** = hay que medirlo antes de decidir.

## 0. Respuesta corta

| Pregunta | Respuesta |
| --- | --- |
| ¿Qué es? | Un entorno **Termux-native** que levanta una distro Linux (Ubuntu/Debian/Kali) en Proot con X11 embebido (`DISPLAY=:0`) adentro de un teléfono Android. Licencia GPL-3.0. |
| ¿Cómo se relaciona con Waydroid? | Es su **inverso**. Waydroid corre Android sobre Linux (host x86_64, para apps); DroidDesk corre Linux sobre Android (teléfono, para un shell). Misma clase de truco, dirección opuesta, decisiones independientes. |
| ¿Cambia el plan del agente móvil? | **No lo cambia, lo encuadra**: refuerza S8 (cerebro en el homelab, teléfono = ejecutor) y S9 (cero secretos en el teléfono). DroidDesk es material de referencia para la capa de ciclo de vida, no una dependencia. |
| ¿Reemplaza a `odd/tasks/waydroid.md`? | **No.** Ese archivo sigue canónico para banca (BASIC-only), NOGO de evasión y el puente web+scrcpy. DroidDesk no resuelve nada de eso. |
| ¿Se instala ya? | No hay decisión. El censo Termux/ROI sigue **pendiente** (S7) y ninguna fase del plan lo requiere. |

## 1. Qué es DroidDesk

**REPEATED** — verificado por la sesión peer contra
`https://github.com/orailnoor/DroidDesk`: GPL-3.0, **Termux-native**, Proot
(Ubuntu/Debian/Kali), X11 embebido con `DISPLAY=:0`, y `COMPLIANCE.md`
declarando deuda (no plenamente compliant con las reglas de empaquetado de
Termux).

Lo que importa para este homelab no es la distro ni el desktop: es que el
teléfono pasa de **cliente de notificaciones** a **ejecutor con un shell real**.
Es un salto de superficie, no de funcionalidad — de ahí que las dos extensiones
propuestas (S8 headless-first, S9 cero secretos) sean restricciones y no
features.

**INFERRED**: "inverse of Waydroid" no es una metáfora cosmética, decide el
modelo de amenaza. Waydroid discute cómo se comporta una app Android dentro de
un contenedor Linux (Play Integrity, atestación ausente). DroidDesk discute cómo
se comporta un proceso Linux dentro de un Android real con sus propias reglas
(asesino de procesos, doze, permisos por app). Un veredicto de uno no se
transfiere al otro.

## 2. Scripts de ciclo de vida

**REPEATED** (nombres tal como los entregó el handoff; el contenido de cada uno
no fue leído en esta sesión):

| Script | Rol (por nombre) | Nota |
| --- | --- | --- |
| `start-proot.sh` | Entra/sostiene la sesión Proot de la distro | Es la base: sin esto no hay shell Linux |
| `start-x11.sh` | Levanta el servidor X11 embebido (`DISPLAY=:0`) | **OPEN**: cuál server (Termux-X11 vs Xvfb) y coste de render en el SoC real |
| `start-vnc.sh` | Expone la sesión por VNC | Camino alternativo al display; compite con SSH para uso headless |
| `proot-menu-sync.sh` | Sincroniza el menú/lanzadores entre Android y la distro | Conveniencia de escritorio; irrelevante en modo headless |
| `stop-linux.sh` | Teardown ordenado | El par simétrico que hace al conjunto reversible |

**INFERRED**: la forma del conjunto (start / start-display / start-remote /
sync / stop) es la de un *launcher* de sesión, no la de un servicio. Cada
script es un paso manual o un gancho de UI; nada sobrevive por sí solo a un
cierre de app. Eso encaja con `tmux` como única capa de persistencia real (S8) y
con el hallazgo de doze de este repo
(`docs/guides/mobile-hardware-reference.md:47-51`: MagicOS/EMUI se come el
camino de datos con la pantalla apagada; un cliente de larga vida tiene que ser
foreground-service-based y la sincronización de fondo nunca se asume).

## 3. Pi Bridge

**REPEATED**: el repo trae un "Pi Bridge" con `pi-launch_phone.sh`, orientado a
USB-tethering/VNC — es decir, un camino punto-a-punto entre el teléfono y una
Raspberry Pi, pensado para lanzar la sesión del teléfono desde la Pi sin
depender de la red doméstica normal.

**INFERRED**: es exactamente la pieza que **este** homelab no necesita. El
canal ya existe y ya está especificado: tailnet (Headscale, S5) + ntfy (S1) +
SSH. Un puente USB-tethering/VNC agrega un segundo plano de transporte con su
propio estado (dirección de tethering, IP que cambia, VNC sin cifrar por
defecto) para resolver un problema de descubrimiento que el tailnet ya resolvió.
Regla que sale de acá: **un camino de control por dispositivo**, y para el
teléfono ese camino es el tailnet.

**OPEN**: si `pi-launch_phone.sh` hace algo más que orquestar transporte (por
ejemplo, encender la sesión por `adb`), eso sí sería reusable sin el VNC. No se
leyó el script.

## 4. Gotchas

### 4.1 Asesino de procesos hijo (Android 13+ / MIUI / MagicOS)

**REPEATED**: en Android 13+ y en ROMs tipo MIUI el sistema mata procesos hijo
de la app; el repo upstream lo atribuye a opciones de desarrollador y lo
documenta como fix ahí.

**INFERRED** + **VERIFIED** (repo): el teléfono de este homelab es un Honor X6a
Plus con **MagicOS 8.0 / Android 14** (`docs/guides/hardware-inventory.md:36` y
`docs/guides/mobile-hardware-reference.md:17-18`), o sea la familia de ROM que
produce justo este síntoma, y el mismo dispositivo ya probó que la capa de
energía mata el camino de datos en silencio cuando la pantalla se apaga. Es el
mismo problema con otro nombre, y el fix de opciones de desarrollador es
**plausible, no probado acá**: no hay razón para asumir que el toggle de MIUI
existe igual en MagicOS 8.0.

Consecuencia para S8: la persistencia tiene que ser `tmux` adentro de la sesión
(y `termux-wake-lock`), no un daemon que el sistema pueda cosechar. Cualquier
diseño que asuma "el proceso sigue vivo" es una apuesta, no un supuesto.

### 4.2 Solo F-Droid para Termux

**REPEATED**: Termux se instala desde F-Droid; la versión de Play está
abandonada y los add-ons de una fuente no hablan con el core de otra.

**VERIFIED** (repo): coincide con la política de plano-cliente ya decidida —
Android-only, sin Play Services ni FCM, y distribución F-Droid o APK de release
con versión y fecha registradas
(`docs/guides/mobile-hardware-reference.md:28-33,68-74`). Termux entra por la
puerta que el repo ya exige; no hay excepción que negociar.

### 4.3 Termux-X11 nightly

**REPEATED**: el cliente X11 es nightly, no estable.

**INFERRED**: para este repo, "nightly" significa pin de commit + fecha, nunca
`latest` (misma regla que el resto de las fuentes externas). Y para S8 es un
argumento más: el display es la pieza **menos** estable de toda la pila, así que
no puede ser la pieza de la que depende el canal.

### 4.4 GPU: Turnip o software

**REPEATED**: con GPU Adreno se puede usar Turnip (Mesa freedreno Vulkan); sin
Adreno cae a render por software.

**INFERRED**: el Honor X6a Plus es MediaTek Helio G36
(`docs/guides/hardware-inventory.md:36`), y el G36 no lleva Adreno — la fila de
Turnip es **inerte en este dispositivo**. Traducido: un escritorio X11 acá sería
render por software en un SoC de gama media, el caso exacto que
`mobile-hardware-reference.md:52-55` ya descartó como clase ("no on-device
analysis, DSP, transcoding"). No es que el desktop sea caro: es que el
dispositivo medido ya dijo que no. **OPEN**: ningún render se midió acá.

### 4.5 Deuda de compliance declarada

**REPEATED**: `COMPLIANCE.md` declara deuda; el proyecto no es plenamente
compliant.

**INFERRED**: para una herramienta de *referencia* eso es aceptable — es
justamente la parte útil del repo, porque dice dónde duele. Para una herramienta
*dependiente* es un pasivo: la deuda se paga en upgrades de Termux y de
add-ons, es decir en el único punto de la pila que ya es frágil (4.2, 4.3).

## 5. Cómo mapea al plan del agente móvil

| Pieza del plan | DroidDesk aporta | Veredicto |
| --- | --- | --- |
| S1 ntfy + gateway (fase 1) | Nada: el teléfono ya es cliente ntfy | No se necesita para fase 1 |
| S5 gateway en tailnet | Un anti-patrón útil: su segundo transporte (Pi Bridge) es lo que no hacemos | Refuerza "un camino de control por dispositivo" |
| S7 intake `wo` | Nada directo | Sin cambio |
| S8 (propuesta) edge executor headless | Modelo y scripts de ciclo de vida como referencia | **Alinea**: la forma headless (Termux+Proot+tmux+Tailscale/SSH) es la parte reusable; el display no |
| S9 (propuesta) cero secretos | Ningún secreto del homelab entra por diseño | **Refuerza**: un shell real en el teléfono es exactamente el argumento para no poner credenciales ahí |
| `odd/tasks/waydroid.md` | Relación inversa, no solapamiento | **No se toca**: banca/NOGO/puente web+scrcpy siguen ahí |
| Banca / fintech | Nada | DroidDesk corre *tu* Linux en *tu* Android: no fabrica atestación ni mueve la aguja de Play Integrity |

Lectura de una línea: **el cerebro no se muda**. DroidDesk demuestra que se
puede tener un shell Linux real en el bolsillo; el plan de este repo dice que
ese shell es un cliente del cerebro, no un segundo cerebro — y por eso la
versión que se adopta es la barata (headless) y no la que el proyecto muestra
(escritorio).

## 6. Preguntas abiertas

1. **Censo Termux / ROI** — sigue pendiente por S7 y no se resuelve con este
   repo: sin medir qué corre hoy en el teléfono, "Termux+Proot" es una
   preferencia, no una decisión.
2. **¿Proot agrega algo sobre Termux pelado?** Para un ejecutor headless que
   sólo necesita `ssh`, `tmux`, `git` y `curl`, Termux solo alcanza; Proot
   aparece cuando hace falta una distro real (glibc, apt). S9 hace que la
   pregunta sea de conveniencia, no de seguridad. **OPEN**, y es la pregunta que
   decide si S8 se implementa alguna vez.
3. **Doze + `tmux` en este dispositivo** — el repo ya midió que el camino de
   datos muere con la pantalla apagada (MagicOS/EMUI). Falta medir si
   `termux-wake-lock` sostiene una sesión `tmux` y por cuánto. Evidencia por
   efecto, no por lectura.
4. **`obtainium-harness`**: el handoff lo cita como canónico (Obtainium =
   releases FOSS, Aurora = solo-Play, ADB = fallback), pero en este worktree
   (base `forgejo/main`) no existe bajo `.agents/skills/` ni aparece en
   `catalog.yaml`. **OPEN** — o el skill vive en otra rama, o la cita está
   stale; hasta resolverlo no se referencia como path.
5. **¿El "fix en Developer Options" existe en MagicOS 8.0?** El handoff lo
   reporta para MIUI/Android 13+. Honor es familia distinta. Sin medir.
6. **Alternativa sin Proot**: `ssh` + `tmux` en el *host* (que ya existe, S5)
   hace el 90% de "ejecutor de borde" con cero instalación en el teléfono. Es
   el contraargumento que S8 tiene que vencer antes de que alguien instale algo.

## 7. Non-goals de este documento

- No instala, no configura y no recomienda instalar DroidDesk.
- No es una convención normativa: no crea `docs/conventions/mobile-integration.md`
  (esa propuesta queda para aprobación humana).
- No duplica `odd/tasks/waydroid.md` ni `docs/guides/mobile-hardware-reference.md`
  (SSOT del dispositivo y de la política Android-only: se referencian).

## 8. Fuentes

- Handoff peer 2026-11-12 (citado verbatim en
  `odd/tasks/zeroclaw-mobile-agent.md` L10).
- `odd/tasks/zeroclaw-mobile-agent.md` — S1–S9.
- `odd/tasks/waydroid.md` — canónico para banca/NOGO/puente web+scrcpy.
- `docs/guides/mobile-hardware-reference.md` — política Android-only, doze,
  límites del SoC.
- `docs/guides/hardware-inventory.md` — fila medida del dispositivo.
- TIL emparentado: `docs/til/2026-11-12-droiddesk-edge.md`.
