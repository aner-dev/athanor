# mutt-wizard — Análisis vs stack pimalaya (veredicto: parked, robar ideas)

**Date of research:** 2026-10-31
**Status:** done (read-only: README + `bin/mw` 436L + `bin/mailsync` 135L + `share/` templates, clonado en `/tmp`, cero installs)
**Tags:** email, neomutt, isync, mbsync, msmtp, notmuch, pimalaya, himalaya
**Upstream:** https://github.com/LukeSmithxyz/mutt-wizard

## Qué es (una línea)

No es un CLI de email: es un **generador de dotfiles bash** (`mw -a`) que escribe configs de
`neomutt` (TUI) + `isync/mbsync` (Maildir offline en `~/.local/share/mail`) + `msmtp` (envío) +
`pass` (secretos) + `notmuch` (índice/búsqueda) + `abook` (contactos) + `cronie/goimapnotify`
(sync periódico). Tope 9 cuentas, bindings `i#`.

## Choque con el stack decidido (T1: Himalaya CLI+TUI, Herald parked)

| Tema | mutt-wizard | Stack homelab |
|---|---|---|
| Lectura | Offline Maildir + neomutt | Live stateless `himalaya` + TUI Himalaya + Betterbird UI |
| Sync/backup | `mbsync` por cron = segundo motor | `neverest` motor único (backup `athanor-backups`, restore-testeado) |
| Búsqueda agéntica | `notmuch` dentro de neomutt (TUI-locked) | `himalaya envelope search --json` pipeable |
| Secretos | `pass` ✅ misma doctrina | `pass` + gpg-agent, `password.command` |
| Proton free | Falla igual (sin IMAP sin Bridge) | Falla igual, Bridge con ROI negativo (decisión 2026-10-31) |
| Multi-cuenta | 9 cuentas, `mw -l/-d/-r` | Multi-cuenta en un TOML v2 + perfiles Betterbird |

Adoptarlo deja **dos TUIs, dos sync engines y dos índices**: justo lo que el ODD quiso
evitar con "un solo stack" (`docs/guides/pimalaya-stack.md`, `odd/tasks/feat-pimalaya-pim.md` T1).

## Por qué no reemplaza (4 motivos)

1. **Agentes:** neomutt no se pipea; `himalaya --json` sí. Migrar pierde el big goal
   (triage/applys automatizados), no lo gana.
2. **Betterbird ya cubre** offline + HTML + 1-click unsubscribe (RFC 8058) mejor que
   neomutt+lynx. Veredicto newsletter-lane (scout 2026-10-31): triage CLI, unsub en UI.
3. **OpenRC:** el push per-mail propone `systemctl enable --user goimapnotify@…`;
   en Artix va por cronie/OpenRC — fricción extra sin beneficio.
4. **Fragilidad bash:** `mailsync` parsea `~/.profile` para cron, `pgrep mbsync` como
   lock, `envsubst` sobre templates. Pragmático, pero por debajo del bar del repo
   (gates, CNPs, ADR).

## Lo rescatable (robar, no migrar)

- Patrón `mailsync` (sync + notify + `notmuch new` silencioso) como inspiración si un día
  se quiere aviso de recruiter → pero vía `mirador→ntfy` (T6 parked), nunca cron suelto.
- `abook` como contactos mínimos si T4 (vault Cardamum/Calendula) se desparkea con un
  consumer real. Hoy T4 sigue parked por ROI bajo (decisión 2026-10-31, regla ubi9).

## Veredicto

**PARKED junto a Herald.** Revivir solo si Himalaya-TUI decepciona en feel trial.
No instalar, no integrar. Re-evaluar únicamente contra READMEs upstream al ejecutar
(criterio `feat-pimalaya-pim.md:40`), nunca asumir shapes.

## Trazabilidad

- Handoff scout pimalaya-delta 2026-10-31: guías cubren himalaya-tui/sirup/cardamum/
  mirador; `mml/m2m/comodoro/ortie/pimconf` sin evidencia local.
- Handoff newsletter-lane 2026-10-31: sin verbo `unsubscribe` en himalaya; DSL de
  header `List-Unsubscribe` no verificado.
- ODD: `odd/tasks/professional-infra.md` T1.
