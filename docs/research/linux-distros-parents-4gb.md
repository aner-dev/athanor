# Distro Linux para la laptop de mis padres (4 GB RAM, uso mouse-first)

**Estado:** research read-only, sin cambios aplicados. Fecha: 2026-11-27.
**Pregunta:** ¿qué distribución conviene instalar en una laptop vieja de 4 GB RAM que usan dos personas no técnicas, reemplazando Windows, priorizando que "todo siga funcionando como antes" y minimizando llamadas de soporte?
**Respuesta corta:** **Linux Mint XFCE**. No porque sea la más liviana, sino porque es la única que combina peso bajo con el sistema operativo *completo* alrededor del usuario no técnico: Update Manager gráfico, Timeshift con snapshots por defecto y LTS con soporte hasta 2029. Void Linux y Arch quedan descartadas para este caso concreto, no por calidad técnica sino por costo operativo transferido a las personas que la usan.

## Datos que faltan (bloquean la decisión final)

La máquina se midió solo por RAM (**4 GB**). Falta lo que más pesa en la percepción de lentitud:

| Dato | Por qué importa | Cómo obtenerlo (PowerShell en la laptop) |
| --- | --- | --- |
| CPU exacta | Decide si hace falta kernel/flags especiales y si un navegador moderno es viable | `Get-CimInstance Win32_Processor \| Select Name,NumberOfCores` |
| Disco: HDD o SSD | **Decisivo**. Un HDD de 5400 rpm es el 80 % de la lentitud; ninguna distro lo arregla | `Get-PhysicalDisk \| Select FriendlyName,MediaType,Size` |
| Año/modelo | Disponibilidad de drivers (WiFi sobre todo) | `Get-CimInstance Win32_ComputerSystem \| Select Model` |
| WiFi chipset | El motivo número uno de "no anda internet" post-instalación | `Get-NetAdapter \| Select Name,InterfaceDescription` |

**Si el disco es mecánico, la recomendación cambia de "instalar Mint" a "instalar un SSD de 240 GB (~USD 25) y después Mint".** Un SSD en esa máquina produce más mejora medible que cualquier elección de distro, y es dinero mejor gastado que cualquier tuning.

## El cuello de botella real no es el escritorio

Dato central que ordena toda la comparación: en un equipo de 4 GB, **el navegador consume más memoria que el entorno de escritorio entero**. Un escritorio XFCE en reposo ronda los 500 MB; cinco pestañas de un navegador moderno en sitios actuales pueden superar los 1,5 GB por sí solas.

Consecuencia práctica: optimizar el escritorio tiene techo bajo. Las decisiones que realmente cambian la experiencia son:

1. **SSD** (si hoy hay HDD) — impacto mayor que cualquier distro.
2. **zram o swapfile** configurado, para que la presión de memoria no congele la máquina.
3. **Elección de navegador** — Firefox con `privacy.resistFingerprinting` off y pocas extensiones, o un navegador liviano como Falkon; nunca un Chromium con 15 extensiones.
4. Recién después, la elección de distro.

Any distro elegida sin estos tres puntos se va a sentir lenta igual.

## Candidatas evaluadas

Criterios, en el orden que importa para usuarios no técnicos: (a) que actualizar no rompa nada y sea un botón, (b) que exista rollback, (c) que el soporte dure años sin reinstalar, (d) peso en reposo, (e) parecido a Windows para no reaprender.

| Distro | Base / init | Soporte | RAM en reposo (reportado) | Update GUI / rollback | Parecido a Windows | Veredicto |
| --- | --- | --- | --- | --- | --- | --- |
| **Linux Mint XFCE 22.3 "Zena"** | Ubuntu 24.04 LTS / systemd | hasta **abril 2029** | ~**500 MB** (mediciones de terceros) | Update Manager + **Timeshift por defecto** | **Alto** (menú, taskbar, system tray) | **Elegida** |
| Debian 13 "Trixie" + XFCE | Debian / systemd | ~5 años (según release) | XFCE 4.20 y LXQt 2.4 son los más bajos de la comparativa FOSS Linux | Synaptic/`apt`; Timeshift existe pero **no viene configurado** | Medio | **Segunda opción** (si el criterio pasa a ser "máxima estabilidad a 5 años y lo mantengo yo") |
| MX Linux 25 XFCE | Debian / systemd | LTS Debian | bajo | MX Tools (muy bueno) + snapshots | Medio-alto | Buena, pero menos pulida para padres que Mint |
| Lubuntu (LXQt) | Ubuntu / systemd | LTS | el más bajo de la comparativa How-To Geek | Update GUI + snapshots | Medio | Opción si Mint se siente pesada; LXQt es más árido |
| Zorin OS (Lite/Core) | Ubuntu / systemd | LTS | ~similar a Mint XFCE | Update GUI, sin Timeshift por defecto equivalente | **El más alto** | La más linda, pero menos comunidad para debug y menos rollback out-of-the-box |
| antiX 26 | Debian 13 / *sin systemd* | LTS Debian | el más bajo de todos | menos guiado | Bajo | Demasiado cruda para padres |
| **Void Linux** | Independiente / **runit** / glibc o musl | Rolling | muy bajo | **sin Update Manager gráfico** | Bajo | **Descartada** — ver abajo |
| Arch / EndeavourOS | Independiente / systemd | Rolling | bajo | manual | Bajo | **Descartada** |

## Por qué Void Linux queda descartada (aunque técnicamente sea buena)

Void es una distro excelente y el usuario ya la consideró en serio, así que merece el argumento explícito. El problema no es su calidad: es **a quién se le transfiere el costo**.

1. **`runit` en vez de `systemd`.** Rompe la correspondencia con el 90 % del material de soporte que existe en internet. Cuando algo falle, el resultado de buscar el error va a hablar de `systemctl`, y no va a aplicar. Para alguien que mantiene el equipo a distancia (el autor de este doc) eso es deuda; para los usuarios finales es simplemente "no funciona".
2. **Sin instalador gráfico tipo Calamares.** El handbook de Void es bueno, pero es un handbook. La instalación y el particionado se vuelven un procedimiento manual, no un asistente.
3. **`musl` como opción de libc** trae problemas de compatibilidad con software precompilado; con `glibc` el problema desaparece pero se pierde el argumento de liviandad.
4. **Rolling release sin Update Manager gráfico.** En un equipo que usan personas no técnicas, "actualizar" tiene que ser un botón con rollback, no una decisión sobre cuándo aplicar cambios a un sistema en movimiento.
5. **Documentación y comunidad más chicas** para periféricos domésticos (impresoras, escáneres, WiFi). Es exactamente donde una distro de padres se juega la paz.

Regla general que se desprende: **para un equipo que no administra su usuario, la distro se elige por el ecosistema de soporte, no por el rendimiento en reposo.** Void gana en reposo y pierde en todo lo demás que este caso necesita.

## Recomendación

**Linux Mint XFCE 22.3**, con este plan de instalación y ajuste:

1. **Verificar si hay SSD.** Si es HDD, cambiar a SSD primero. Sin esto, el resto es cosmético.
2. Instalar Mint XFCE, un solo usuario, sin cifrado de disco (si se pierde la password, los padres no pierden las fotos; y las fotos viven en el servidor).
3. **zram + swapfile**: `zram-tools` con ~1,5 GB de zram y un swapfile de 2 GB como red de contención.
4. Desactivar efectos de compositor en XFCE (Configuración → Gestor de ventanas → Compositor).
5. Firefox como navegador, con `browser.tabs.unloadOnLowMemory=true` y sin extensiones más allá del bloqueador.
6. Configurar **Timeshift** con snapshots diarios y retención de 5, apuntando a un segundo lugar si existe.
7. Instalar `unattended-upgrades` solo para parches de seguridad; el resto por Update Manager cuando los padres lo vean.
8. Dejar el escritorio con los mismos accesos que usaban en Windows (fotos, navegador, documentos) para que el cambio sea lo más invisible posible.

## Verificación post-instalación (antes de dar por cerrado)

| Check | Comando / acción | Criterio |
| --- | --- | --- |
| RAM en reposo | `free -m` a los 5 min de login | < 700 MB usados |
| zram activo | `zramctl` | dispositivo presente y con tamaño |
| Swap disponible | `swapon --show` | swapfile listado |
| Persistencia de snapshot | crear archivo de prueba, correr Timeshift, restaurar | archivo desaparece tras restaurar |
| WiFi | conectar/desconectar/reconectar | reconecta sin intervención |
| Impresora (si aplica) | imprimir página de prueba | imprime |
| Arranque | reiniciar 3 veces | llega al escritorio sin menú GRUB ni error |
| Sensación de uso | abrir navegador con 3 pestañas + YouTube 720p | sin congelamiento perceptible |

## Riesgos conocidos

- **Mint 22.3 trae XFCE 4.18**, y la serie 22.x no va a migrar a 4.20; eso llega con Mint 23 (objetivo diciembre 2026). No es un problema para hardware viejo.
- **Ubuntu 24.04 como base puede quedar corto en hardware muy nuevo.** Irrelevante acá: es una laptop vieja.
- **Drivers WiFi**: si el chipset es Broadcom, puede requerir el driver propietario desde el Driver Manager. Verificar antes de prometer "va a andar".
- **32 bits**: Debian 13 eliminó i386. Si la CPU resultara de 32 bits, todo este análisis cambia y hay que ir a antiX o Alpine. Poco probable en un equipo con 4 GB, pero se verifica con el dato de CPU que falta.

## Fuentes

- How-To Geek, *The only 2 Linux distros I recommend for laptops with 4GB of RAM* (2026-10-04): Mint XFCE ~500 MB idle vs Cinnamon ~700 MB; Mint 22.3 "Zena" sobre Ubuntu 24.04 LTS con soporte hasta abril 2029; mínimo 2 GB, 4 GB recomendado; Mint 23 con XFCE 4.20 apuntando a diciembre 2026; Ubuntu recomienda 6 GB actualmente.
- FOSS Linux, *10 Best Desktop Environments for Debian 13 (2026)*: XFCE 4.20 y LXQt 2.4 como los de menor consumo; Debian 13 eliminó i386.
- Void Linux Handbook / Wikipedia (simple) / OSnews: `runit` como init, soporte `musl` como segunda libc, problemas de compatibilidad con GNOME/KDE, ausencia de instalador gráfico.
- LinuxTeck (2026-11-09), TecMint (2026-01-29), linuxano (2025-12-16), Dreamhost (2026-11-16): MX Linux como recomendación frecuente para laptops viejas; Mint XFCE preferido sobre Cinnamon en 4 GB o menos.
- DistroWatch Weekly (2025-10-27): preferencia de la comunidad por la variante Debian (LMDE) sobre la edición Ubuntu, dato que queda como alternativa si se quiere base Debian con el tooling de Mint.
