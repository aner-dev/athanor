# Nicotine+, Cigorette y VPN: dónde está realmente la privacidad en Soulseek

Fecha: 2026-11-21. Estado: VEREDICTO — Cigorette es un túnel del tramo servidor, no un modo anónimo; VPN es la regla operativa de la casa, no sinónimo de anonimato.
Pregunta del operador: «Cual es mejor instlar y porque? luego de decidir eso, instalalo, y crea el .rofi, quiero tener nictoine en 'rofi' menu»; «¿Para qué existe ese fork? [...] ¿Tendría algunos beneficios en anonimidad y privacidad y seguridad eso? Analiza.»; «cualquier SoulSeek Download debe ser hecha through a VPN Service para que sea realmente una buena práctica. ¿Es así? Documentar toda esta research.»
Espejos Engram: `workstation-nicotine-rofi` (#2186), `cigorette-tor-soulseek-analysis` (#2189), `anonymity-operations-vpn-pending-tests` (#2194).

## Respuesta corta

| Pregunta | Respuesta |
| --- | --- |
| ¿Qué paquete instalar? | `galaxy/nicotine+` 3.3.11-1 (repo firmado, GTK4, trae `.desktop` e iconos). Instalado y verificado. |
| ¿Hay que crear un `.rofi`? | No. No existe ese formato: rofi `drun` lee `.desktop` de XDG. El paquete ya provee `org.nicotine_plus.Nicotine.desktop`. |
| ¿Para qué existe Cigorette? | Para esconder la IP del servidor central de Soulseek. No para anonimizar búsquedas ni descargas. |
| ¿Sirve buscar por Tor y bajar por clearnet? | Solo con identidades separadas; aun así el contenido y el timing correlacionan, y el exit node ve las consultas en claro. Con el mismo usuario: beneficio prácticamente nulo. |
| ¿VPN para cada descarga? | Sí como línea de base en esta casa («nunca P2P sin VPN»), con kill-switch. No es anonimato: es traslado de confianza al proveedor. Tampoco es idéntico al caso torrent (no hay tracker). |

## 1. Elección de paquete

| Candidato | Versión | Origen | Veredicto |
| --- | --- | --- | --- |
| `nicotine+` | 3.3.11-1 | `galaxy` (SHA-256 + firma) | **Elegido**: estable, sin compilación, `Exec=nicotine`, `.desktop` + iconos incluidos. |
| `nicotine-plus-git` | 3.3.10.r1066 | AUR | Descartado: snapshot de desarrollo más viejo que el release; compila en cada update; sin ventaja funcional. |
| `nicotine-plus-cigorette-git` | r12218.caf9e10 | AUR (1 voto, maintainer `00ein00`) | Descartado: ver §2 y §3. Encima `conflicts` con `nicotine+` y deja un launcher roto en Arch. |

Verificación en la workstation: `/usr/bin/nicotine --version` → `Nicotine+ 3.3.11`; `desktop-file-validate` pasa; `Gio.AppInfo.get_all()` devuelve una sola entrada `org.nicotine_plus.Nicotine.desktop`, `Exec=nicotine`, `should_show=True`. La config de rofi tiene `modi: "drun,run,filebrowser,window"` y `$mod+d` corre `rofi -show drun` (`~/.config/rofi/config.rasi:13`, `~/.config/i3/config:186`). Buscar `nicotine` alcanza porque `drun-match-fields` incluye `name,exec,keywords`.

**Gotcha de entorno:** el `python` por defecto es un mise Python 3.13 sin módulo `gi`; para la verificación `Gio` hay que usar `/usr/bin/python3`.

## 2. Anatomía real de Cigorette (VERIFIED)

El proyecto [nicotine-over-tor](https://gitlab.com/lilacashes/nicotine-over-tor) se creó en 2019; último commit **2021-05-01**, 1 estrella, 0 forks. No contiene parches: el árbol tiene `README.md`, `nicotine-tor.sh`, scripts de publicación PPA y un directorio `dev/` con utilidades de test. El script completo es:

```bash
socat TCP4-LISTEN:22400,fork SOCKS4A:localhost:server.slsknet.org:2242,socksport=9050 >/dev/null &
nicotine "$@"
```

El README indica cambiar el servidor en la UI a `localhost:22400` y verificar con «Show IP» que la IP vista por el servidor no es la propia. Esa prueba cubre **solo el tramo servidor**.

El paquete AUR es un reempaquetado de 2026, no el proyecto original:

- `prepare()` itera `*.patch`/`*.diff` del repo upstream, pero **no hay ninguno**: no se aplica ningún parche al cliente.
- `depends` declara `tor` y `torsocks`, pero **no `socat`**; el wrapper ejecuta `sudo apt install socat` si falta, que falla en Arch.
- Instala `/usr/bin/nicotine-tor` y reemplaza el `.desktop` del sistema por uno con `Exec=nicotine-tor`, además de `conflicts=(nicotine-plus nicotine-plus-git)`.

Fuentes: [script](https://gitlab.com/lilacashes/nicotine-over-tor/-/blob/master/nicotine-tor.sh), [README](https://gitlab.com/lilacashes/nicotine-over-tor/-/blob/master/README.md), [PKGBUILD](https://aur.archlinux.org/cgit/aur.git/plain/PKGBUILD?h=nicotine-plus-cigorette-git), [`.desktop`](https://aur.archlinux.org/cgit/aur.git/plain/org.nicotine_plus.Nicotine.desktop?h=nicotine-plus-cigorette-git).

## 3. Qué cubre y qué no

Nicotine+ declara: *«Soulseek is an unencrypted protocol not intended for secure communication»* ([sitio oficial](https://nicotine-plus.org/)). El [SLSKPROTOCOL](https://nicotine-plus.org/doc/SLSKPROTOCOL.html) describe el login con usuario y contraseña en claro dentro del stream TCP, `FileSearch` con `username + término`, y `ConnectToPeer` con IP/puerto para conexiones directas.

| Tramo | ¿Pasa por Tor con Cigorette? | Exposición real |
| --- | --- | --- |
| Login al servidor | Sí (SOCKS4A, DNS remoto por Tor) | El **exit node ve usuario y contraseña**; el servidor ve la identidad, no la IP de casa. |
| Búsquedas (`FileSearch`) | Sí | El servidor asocia `usuario + consulta`; el exit node ve la consulta en claro. |
| Pares (P), transferencias (F), red distribuida (D) | **No** | El servidor entrega tu IP real a otros pares, que se conectan directo. |
| DNS del resto del cliente | **No** | Solo el túnel `socat` resuelve por Tor; el resto usa el resolver del sistema. |

Conclusión: es **privacidad de ubicación de red frente al servidor central**, no anonimato, no privacidad de consultas y no protección de transferencias. Muchos exit nodes además bloquean puertos no estándar como el 2242.

## 4. Buscar por Tor, descargar por clearnet

| Escenario | Veredicto |
| --- | --- |
| Mismo usuario Soulseek | El servidor vincula cada búsqueda a la cuenta; al entrar por clearnet se revela la IP asociada a esa identidad. Correlación por usuario, horario y stats. Beneficio prácticamente nulo. |
| Usuario separado | Separa identidad, pero la identidad Tor no puede descargar (pares directos). Traer los archivos a la otra identidad los vincula por nombre exacto, tamaño/hash y timing. Requiere configs, shares, wishlist y contraseñas totalmente separados; un descuido rompe la separación. |
| Exit node adversario | Ve usuario, contraseña y consultas en claro durante toda la sesión del túnel. Ninguno de los esquemas anteriores lo mitiga. |

El Tor Project desaconseja este patrón para P2P por la misma razón: los clientes filtran la IP real a los pares y un exit node no acepta conexiones entrantes hacia el cliente ([Tor Project](https://support.torproject.org/about-tor/using-and-sharing/torrent/)). El fork no cambia eso: solo abarata el primer tramo.

## 5. ¿VPN para toda descarga de Soulseek?

**Sí como práctica de la casa, con matices.** No es una verdad universal del protocolo.

- **Política existente:** «nunca P2P sin VPN» en `docs/research/music-acquisition-rationale.md:8,15` y `docs/adr/123-soulseek-lane-engine-choice.md:42`; la lane ya asume el plano VPN (`docs/research/soulseek-lane.md:11,26`).
- **Matiz Soulseek ≠ torrent:** no hay tracker, así que no existe el *tracker GET* que filtra la IP; el riesgo viene de que el servidor y cada par ven tu IP en el protocolo. Por eso `soulseek-lane.md:11` dice que la integración VPN es opcional en lo técnico y la pone detrás del plano VPN por ética del operador, no por un requisito del protocolo.
- **Qué aporta:** oculta la IP de casa ante servidor y pares. **Qué no aporta:** anonimato (el proveedor VPN ve IP y metadatos; Soulseek sigue siendo usuario + consulta en claro), legalidad, ni inmunidad a correlación por identidad.
- **Condiciones para que sea buena práctica:** kill-switch siempre activo (`docs/guides/arr-stack-standards.md:18`: «Sin VPN = sin internet»); sin fugas DNS/WebRTC; proveedor con política P2P clara. Si además **compartís** archivos, necesitás port forwarding y puerto de escucha abierto para que el browsing y los resultados funcionen bien (`soulseek-lane.md:11`); Mullvad e IVPN lo retiraron, AirVPN lo conserva verificado (`docs/research/vpn-mullvad-ivpn-privacy-roi.md:20,24,41-51`). Para **solo descargar**, el PF no es requisito de la transferencia en sí.
- **Alternativa ya decidida en la casa:** slskd dentro del namespace de red de gluetun con `integrations.vpn` + port forwarding; egress directo a world rechazado (`docs/adr/123-soulseek-lane-engine-choice.md:99-105`, ADR en estado *Proposed*).
- **En la workstation:** Nicotine+ expone `-b/--bindip` («bind sockets to the given IP (useful for VPN)») y el setting `server.interface`. Bindear a la IP del túnel es necesario pero **no suficiente**: sin kill-switch, el tráfico vuelve a la interfaz real si el túnel cae. La verificación de fuga queda OPEN; no hay VPN activa en esta máquina al momento de escribir esto.

Veredicto operativo: usar VPN para descargas de desconocidos es la línea de base prudente; presentarla como «anonimato» sería falso. Si el modelo de amenaza incluye al propio proveedor VPN, hace falta otra arquitectura (salida propia/multihop), no este cambio de paquete.

## Checklist

- [x] Paquete estable elegido e instalado; `.desktop` validado y visible para `drun`.
- [x] Origen y estado de Cigorette verificados (repo + AUR PKGBUILD + wrapper).
- [x] Tramos de protocolo relevantes contrastados con la documentación oficial de Nicotine+.
- [x] Doctrina local de VPN/P2P citada con `path:line`.
- [ ] Verificación real de fugas (kill-switch, DNS/WebRTC) con VPN activa: OPEN, requiere configurar VPN en la workstation. Tests definidos como T-V1..T-V5 en `/home/aner/workspaces/sysadmin.feat-anonymity-research-ssot/docs/research/anonymity-operations.md` §13; ninguno ejecutado.
- [ ] ADR-123 sigue *Proposed*: no se activó ninguna lane ni egress nuevo.

## Próximo paso

Si se quiere cerrar el checklist, el trabajo es configurar la VPN de la workstation con kill-switch y ejecutar T-V1..T-V5 del dossier de sysadmin §13; recién después tiene sentido fijar `nicotine -b <IP-del-túnel>` o `server.interface`. El bloqueo es la provisión de VPN (proveedor, credenciales y kill-switch), no la documentación. Ese es un lane separado y no se ejecutó acá.
