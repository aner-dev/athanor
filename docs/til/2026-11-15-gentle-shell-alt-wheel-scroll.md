# Alt+rueda es el turbo de scroll en gentle-shell; `auto` no es fijo por sesión

## Context

En gentle-shell (Pi TUI, `tuiMode: fullscreen`) la rueda se sentía lenta y con
poco scope en algunas sesiones, mientras otras 3 volaban con la misma máquina.
Hipótesis inicial: falta de "sensibilidad" tipo `xset rate`, o CPU. `RePág`/`AvPág`
saltan por bloques y `jk` estilo neovim no existe para el transcript.

## Surprise

`fullscreenWheelScrollLines: "auto"` no es un valor fijo: es un acelerador por
velocidad (`packages/tui/src/wheel-scroll.ts`, clase `WheelScrollAccelerator`):

- Notch aislado = 1 línea. Giro rápido = hasta 6 líneas por evento
  (100 ms -> 1, 50 ms -> 2, 20 ms -> 5).
- Pausa > 200 ms (`GESTURE_GAP_MS`) termina el gesto y vuelve a 1.
- Ráfagas con gap < 5 ms (`BURST_GAP_MS`, caso Ghostty ~4 ms) nunca aceleran:
  siempre 1 línea.
- `Alt+rueda` = x5 (`ALT_WHEEL_SCROLL_MULTIPLIER`).
- En fullscreen la rueda va primero al overlay/lista con foco (`/settings`,
  autocomplete, selector de modelo) y recién después al transcript.
- `settings.json` se lee al arrancar: sesiones viejas sin reiniciar conviven con
  valor viejo. `/settings` aplica en vivo, edición manual no.

O sea, el "desync" entre sesiones no era CPU: era tren de eventos distinto por
terminal/gesto + foco distinto + edad del proceso. Fijar un número alto arregla
las lentas pero vuelve inviables las rápidas.

Evidencia: `docs/settings.md` (`fullscreenWheelScrollLines`, 1-100),
`docs/keybindings.md` (`tui.altScreen.lineUp/lineDown`, `halfPageUp/halfPageDown`
sin bindear por defecto), upstream `earendil-works/pi` #8370/#8471 (cerrados,
crean el setting), #7735 (half-page), #4728/#7894 (mouse/overlay).

## What to do next time

- Dejar `fullscreenWheelScrollLines` en `auto` y usar `Alt+rueda` como turbo
  cuando se necesita scope. Verificado: resolvió el caso.
- Para scroll granular por teclado, bindear en
  `~/.gentle-shell/agent/settings.json` + `keybindings.json` (después `/reload`):
  `tui.altScreen.lineUp/lineDown` (1 línea) y
  `tui.altScreen.halfPageUp/halfPageDown` (media página).
- No bindear `j/k` peladas al scroll: en fullscreen tienen precedencia sobre el
  editor y rompen el tipeo. Como mucho `alt+j/alt+k`.
- Ante sesiones "rápidas vs lentas", comparar antes de tocar config global:
  mismo emulador, tmux/zellij o no, overlay con foco, valor efectivo en
  `/settings`, y repetir el mismo gesto rápido en ambas.
