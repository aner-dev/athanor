# DroidDesk: "inverso de Waydroid" decide el modelo de amenaza, no sólo la arquitectura

## Context

Una sesión peer evaluó DroidDesk (`https://github.com/orailnoor/DroidDesk`,
GPL-3.0, Termux-native, Proot Ubuntu/Debian/Kali con X11 embebido
`DISPLAY=:0`) mientras se planificaba el agente ZeroClaw en el teléfono
(`odd/tasks/zeroclaw-mobile-agent.md`). Al lado vive `odd/tasks/waydroid.md`, que
ya había concluido que Android-en-Linux sólo pasa Play Integrity **BASIC** y que
la banca no es viable ahí, con puente web+scrcpy como estrategia.

## Surprise

**1. "Inverso de Waydroid" no es una etiqueta de marketing: invierte el modelo
de amenaza.** Waydroid corre Android dentro de Linux y su pregunta es cómo se
comporta una app Android sin atestación de hardware. DroidDesk corre Linux
dentro de un Android real y su pregunta es cómo sobrevive un proceso Linux al
asesino de procesos hijo de MIUI/MagicOS. Misma clase de truco (el otro SO como
proceso), decisiones independientes: el veredicto de Waydroid sobre banca no
dice **nada** de DroidDesk, ni al revés.

**2. El display es la pieza menos confiable y la más costosa — así que no es la
pieza.** El proyecto muestra un escritorio; lo reusable para un ejecutor de
borde es lo de abajo (Proot + ciclo de vida + shell) y el canal (Tailscale/SSH +
`tmux`). Con un SOC sin Adreno — el Helio G36 del Honor X6a Plus de este
homelab — no hay Turnip, y el render cae a software. `mobile-hardware-reference.md`
ya había escrito esa sentencia como clase ("no on-device analysis, DSP,
transcoding") antes de conocer DroidDesk: el desktop nunca fue candidato.

**3. Un shell real en el bolsillo es el argumento más fuerte *contra* ponerle
credenciales.** Cuanto más capaz es el ejecutor (apt, git, ssh, claves), más
tentador mandarle secretos. La conclusión del handoff fue la opuesta y quedó como
S9: cero secretos del homelab en el teléfono (sin root token de OpenBao, sin
SOPS/age, sin Teller). Toda acción privilegiada vuelve al cerebro. El costo —un
round trip por acción— no es un defecto: es cómo el diseño sigue siendo
auditable cuando el dispositivo se pierde.

**4. `COMPLIANCE.md` que declara deuda vale más que un README que no.** El
upstream declara explícitamente que no es plenamente compliant. Para una
herramienta de referencia eso es la parte útil (dice dónde va a doler: upgrades
de Termux, add-ons de otra fuente, cliente X11 nightly). Un repo que esconde la
deuda obliga a descubrirla en el peor momento; uno que la declara te deja
decidir sin instalar.

**5. El segundo transporte es el anti-patrón.** El proyecto trae un "Pi Bridge"
(USB-tethering/VNC, `pi-launch_phone.sh`). Este homelab ya tiene canal (tailnet +
ntfy + SSH); sumar un puente punto-a-punto agrega estado (IP de tethering que
cambia, VNC sin cifrar por defecto) para resolver un descubrimiento que el
tailnet ya resolvió. Un camino de control por dispositivo.

## Next time

- Antes de comparar dos herramientas de compatibilidad, nombrá **dirección**
  (host → guest) y **modelo de amenaza** en la misma línea. Si las direcciones
  son opuestas, no hay veredicto transferible: comparar el feature list es
  ruido.
- Para un ejecutor de borde, elegí primero el **canal** y la **persistencia**
  (`tmux` + wake-lock), después el entorno. La UI es lo último y sólo si el
  operador pide uso-monitor.
- Un dispositivo que ya fue medido como gama media descarta clases enteras de
  solución antes de que aparezca el entusiasmo por un proyecto nuevo: releé
  `mobile-hardware-reference.md` primero, no al final.
- Lo que sigue pendiente es el **censo Termux/ROI** (S7): sin medir qué corre
  hoy en el teléfono, la forma headless es una preferencia razonada, no una
  decisión. Y el contraargumento más barato — `ssh` + `tmux` al host, cero
  instalación en el teléfono — hay que vencerlo antes de instalar algo.

Detalle completo: `docs/research/droiddesk-edge.md`.
