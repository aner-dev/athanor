# gateway-mark-clobber-docs — Postmortem y docs del arco Gateway 503 (11-02→11-06)

Status: Active — Date: 2026-11-06
Branch `fix/cilium-gateway-upstream`

## Objective

Cerrar el arco Gateway 503/5s con documentación profunda: postmortem end-to-end (arco
completo, contexto máximo — sintetizar después, nunca al crear), TIL nuevo con ángulo
RSS (combinación-mortal) linkeando al TIL de mecanismo, draft de respuesta a joestringer
(#49872) con template completado, y registro del molde de relay en AGENTS.md.

## Why

El mecanismo vive en el TIL, el trigger externo (Tailscale) llegó al TIL hoy (24a1a847),
pero no existe ningún .md que narre el arco entero de punta a punta; el log odd/tasks
L33–L51 es bitácora, no narrativa. Obs 1439/1441 piden el cierre.

## Scope

- In: postmortem 11-02→11-06, TIL RSS, draft upstream, línea AGENTS.md (molde L49),
  ritual rotación topic (`docs/conventions/watcher-scripts.md`, commit 2af8aece) +
  regla 9 tee silenciado (`.agents/skills/shell-paste-harness/SKILL.md`, commit
  17c2b99b), commit del fix POD_IP-discovery, mirror Engram.
- Out: postear a upstream (decisión humana); pushear (decisión humana); merge (humano).

## Specs

- **S1** (operator): "hay que documentar un postmortem y mas docs deeply."
- **S2** (operator): "docs/til para RSS, o expandir los current one."
- **S3** (operator): "hay un .md que explique todo el issue de punta a punta y como lo
  solucionamos?" → No había; este track lo crea.
- **S4** (operator): "Se 'trackeo' el output de este issue? … harness, diseño, ADRs?"
  → A medias (ver inventario en este doc); este track cierra los huecos.
- **S5** (operator): postmortem sin límite de fecha, contexto máximo; sintetizar después.
- **S6** (operator): recomendación final TIL/RSS con porqué → nuevo TIL + link.

## Tasks

- [x] T1 (track): este documento + todo visible.
- [x] T2 (postmortem): `docs/research/postmortem-2026-11-06-gateway-mark-clobber.md`
      — arco 11-02 (proxy-return) → 11-06 (mark clobber), 5 capas, 3 conclusiones
      falsas, A/Bs, Q1–Q3, lecciones de instrumento. Commit 2b37d54e.
- [x] T3 (til-rss): `docs/til/2026-11-06-cilium-tailscale-combination-kills-gateway.md`
      — corto, ángulo combinación-mortal, checklist, link al TIL de mecanismo.
      Commit 2b37d54e + index README.
- [x] T4 (upstream-draft): `docs/upstream/49872-reply-joestringer-draft.md` — respuesta
      técnica + estado del template (Fixes, release-note, AIL). Posteado
      issuecomment-6691726517 (AIL:3). Commit b13e2e97.
- [x] T5 (harness): línea AGENTS.md con el molde L49 (excepción angosta, temporal,
      revocada) + ritual rotación topic (`docs/conventions/watcher-scripts.md`,
      commit 2af8aece) + regla 9 tee silenciado (`shell-paste-harness`,
      commit 17c2b99b) + fix `scripts/diag-gateway-synsack.sh:21` (POD_IP viva).
      AGENTS.md + POD_IP en commit 2211b98a.
- [ ] T6 (mirror): Engram bajo `odd/gateway-mark-clobber-docs` + update 1441 al cerrar.

## Log

L1: 2026-11-06 — Sesión next-round cierra P1–P6 (ver obs 1441 rev 4–5): OR medido
(all=0+veth lxc0c767f7eaab2=1 → FAIL +4 martians, sport 45701), writer
tailscaled INFERIDO-fuerte (router_linux.go Set() + strings + boot-order),
wiper ~30min ABIERTO, Q3 veredicto capa-iptables, draft pendiente. Operador pide
postmortem + docs deeply; decide arco completo sin límite de fecha y TIL nuevo.
