# Un ejemplo con `secret-tool` inline por comando = un Allow de KeePassXC por comando

Aprendido cerrando 3–4 worktrees de secret-management: el harness `gh` ya adoptaba el hijo OpenBao 6h, pero los skills seguían enseñando `BAO_TOKEN="$(secret-tool lookup …)"` inline y `gh` bare (lane `fix/gh-cli`, PR posterior a #647).

## Context

`scripts/gh-harness.sh:128-145` (`adopt_session_token`) ya leía el hijo 6h cacheado (`/run/user/1000/bao-session-token`, modo 0600) igual que `gt-harness.sh:130-147`. El código estaba bien en ambos. Pero estos cuatro lugares enseñaban el camino que lo esquiva:

- `.agents/skills/gh-core/SKILL.md` (ejemplo broker) y `docs/guides/github-broker-audit.md` (dos bloques): `BAO_TOKEN="$(secret-tool lookup Title 'openbao root token')"` inline
- `.agents/skills/gentle-shell-update-tracker/SKILL.md`: `gh release list` / `gh api …` bare
- `.agents/skills/gh-issues/SKILL.md`: `--profile human` sin marca never-agent

## Surprise

Cada `secret-tool lookup` abre una conexión D-Bus nueva y KeePassXC 2.7 autoriza **por conexión** (`keepassxreboot/keepassxc#7464`): "Allow always" dura un proceso. Un ejemplo copiado una vez = un pop-up por cada comando del agente, aunque el cache 6h esté live y el harness sepa adoptarlo. El usuario veía "ya se había fixiado" (`gt` sin pop-ups) y `gh` pidiendo Allow por comando — misma raíz, distinta superficie que lo esquiva.

La prueba es el shell fresco sin `BAO_TOKEN`: `mise run gh:agent -- api user` resolvió `aner-dev` en 1.4s con cero diálogos, y `mise run gh:whoami` mostró `credential: OpenBao secret/data/host/agent/gh property github_issue_filer_token` en 0.9s.

## Next time

- **Antes de documentar el lector, verificá el ejemplo.** El invariante ("ningún `gh` agente lee el keyring") ya existía en el código; lo que lo rompía eran tres ejemplos y un formulario. `rg 'secret-tool lookup Title' .agents/skills/gh-* docs/guides/github-broker-audit.md` tiene que dar vacío (sale 1).
- **Un Allow por comando nunca es "el harness roto"**: es una invocación que lo esquiva (bare `gh`, `--profile human`, `secret-tool` inline). Buscar el bypass antes de reescribir el harness — acá ahorraba el cuarto worktree.
- El health check agente es `mise run gh:whoami`; `gh auth status` es solo humano (lee el keyring).
