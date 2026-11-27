# Pimalaya delta — análisis vs stack homelab (T1)

**Date:** 2026-10-31. **Status:** done (read-only: upstream org map + crates.io +
binarios locales + `account check` live; cero installs).
**ODD:** `odd/tasks/professional-infra.md` T1 (S1). **Privacidad:** roles en git,
cero direcciones/secretos. **No re-debatir sin evidencia nueva.**

## Verificado local (este worktree, 2026-10-31)

- `himalaya v2.2.1` — `account check`: disroot imap OK + smtp OK (EXIT 0).
- `himalaya envelope list -m inbox --json` → `{"envelopes":[...]}` pipeable
  (shape real: clave raíz `envelopes`, no `response`). Coste ~1.7s/invocación
  (doctrina `pimalaya-stack.md`: bachear + preferir `--json`).
- `himalaya-tui v0.1.0`, `neverest v0.3.0` instalados (cargo bin).
- `linkedin-cli`/`lnk`: NO instalados (T4 los evalúa; no son pimalaya).

## Mapa upstream (https://github.com/pimalaya, verificado hoy)

Email: Himalaya CLI (agentes) + Himalaya TUI (daily) + Neverest (sync/backup) +
Mirador (watch) + MML (MIME↔Emacs MML) + m2m (Maildir/Maildir++/m2dir) + Sirup
(pre-auth IMAP/SMTP sobre Unix sockets). Tiempo: Comodoro (timers). Contactos:
Cardamum + tcard (vCard↔TOML). Calendario: Calendula + tcal (iCal↔TOML).
Seguridad: Ortie (OAuth2 tokens). Config: Pimconf (autoconfig, DNS SRV,
well-known URLs). Framework compartido: pimalaya-cli/config/tui. Financiado por
NLnet/NGI (2022→2027). Skill upstream de referencia: `openclaw/openclaw`
`upstream:skills/himalaya/SKILL.md` (adaptada en `.agents/skills/email-triage/`).

## Veredictos por herramienta (instalar / parked / out)

| Herramienta | Veredicto | Motivo |
|---|---|---|
| himalaya CLI v2.2.1 | ADOPTADA (ya) | plumbing agéntico, check green, JSON pipe green |
| himalaya-tui v0.1.0 | ADOPTADA trial | daily-driver candidato (T1 feat-pimalaya-pim decide vs Herald) |
| neverest v0.3.0 | ADOPTADA | motor único sync/backup (T2 feat-pimalaya-pim: schedule + restore test) |
| mml / m2m | NO INSTALAR (lib ya) | mml = formato compose (himalaya ya la linkea); m2m = migración one-shot, sin stores que migrar |
| sirup | PARKED (trigger T3+) | amortiza handshakes ~1.7s; instalar solo con volumen batch/agent real (doctrina vigente) |
| cardamum/calendula + tcard/tcal | PARKED (vault need) | sin consumer real; regla ubi9 (decisión 2026-10-31, curada) |
| comodoro | OUT | timers ≠ email/professional-infra; sin consumer |
| ortie | PARKED (no OAuth) | Gmail-OAuth prohibido por S2 air-gap; Disroot = SASL plain vía `pass` |
| pimconf | NO INSTALAR | hand-TOML funciona; wizard hardcodea keyring con bug reportado (himalaya#745) |
| mirador | PARKED | sin caso de alerta definido (T6 feat-pimalaya-pim) |
| mutt-wizard | PARKED | ver `mutt-wizard-analysis.md` (no duplicar sync engines/TUIs) |
| Betterbird | UI LOCAL | 1-click unsubscribe RFC 8058 + HTML; perfiles IMAP Disroot; Proton por web |

## Skills (S1, segunda mitad)

- `.agents/skills/email-triage/SKILL.md` (nueva, T1): adaptación homelab del
  SKILL upstream openclaw/himalaya → convención `pass` + gpg-agent, boundary
  draft-never-send, shape JSON real `{"envelopes":[...]}`. Cero direcciones en git.
- `hermes-agent`: método transplantado, no runtime (`docs/meta/agentic-learning.md`);
  nada que adaptar como código. `openclaw`: solo el SKILL himalaya, ya adaptado.
- T2 aporta `newsletter-triage` sobre esta base (triage → tabla → unsub en UI).

## Checks T1

- [x] `himalaya account check` green (disroot imap+smtp, EXIT 0).
- [x] `--json` pipes: `envelope list -m inbox --json` parsea con `jq` (shape real anotado).
- [x] dry-run sin sends: solo verbos read-only ejecutados (check/list); cero compose/send.
