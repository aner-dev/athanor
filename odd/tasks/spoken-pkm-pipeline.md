# Feature: spoken-pkm-pipeline — el oído del sistema

Branch `feat/spoken-pkm-pipeline`. Fase 1 = research + pilot local (sin escrituras en el cluster).
Fase 2 = deploys (ABS + Job transcripción) — arranca cuando el lane Jellyfin mergee.

## Specs

- **S1:** youtube-vendor clasifica `content_type: podcast | audiolibro | video` en ingest (heurística yt-dlp + override manual, trazado en frontmatter).
- **S2:** podcast/audiolibro → preset audio-only (bestaudio, cero GBs de video). Video-ensayo → preset video actual.
- **S3:** gate de dedup — si título/autor matchea la biblioteca de texto (pipeline PDFs), el Job de transcripción NO se dispara. La voz del operador siempre es gap (siempre se transcribe).
- **S4:** el `.md` con frontmatter + segmentos con timestamps va al inbox `001 - captura/`; formato óptimo = markdown plano (un archivo = un episodio).
- **S5:** biblioteca de escucha = Audiobookshelf (decisión ADR-121); Jellyfin queda para video.
- **S6:** progreso como hechos — poller lee APIs (ABS/Jellyfin/Navidrome) y apendea listening-log diario al vault. Sin adivinanzas del agente.
- **S7:** captura móvil = micrófono + sync (Syncthing) → watcher → faster-whisper → inbox raw. Notas mobile-origin NUNCA se interrogan al capturar; se refinan en PC al día siguiente.
- **S8:** query interface = server MCP local read-scoped sobre `~/pkm` para que cualquier agente de Gentle Shell sea vault-aware (posible hogar futuro: SRC decoupled local).
- **NO-GOALS fase 1:** ningún cambio en `apps/`; ningún deploy; ninguna app mobile; no tocar el lane Jellyfin.

## Tasks

- **T1** (S1-S2): research claves audio-only ytdl-sub verificadas contra 2026.16 → doc + preset propuesto. Commit.
- **T2** (S3): regla de dedup contra biblioteca (diseño del gate workstation-side) → doc. Commit.
- **T3** (S4-S7): pilot faster-whisper sobre fixture Kabbalah (staging): sizing tiny/base/small, sample `.md`, 5 preguntas de éxito. Commit.
- **T4** (S5-S6): research poller progreso (mecanismo por fuente: ABS sessions API, Jellyfin, Navidrome scrobble/plugin) → doc. Commit.
- **T5** (S8): research MCP sobre vault (proyectos similares, scope read, hogar SRC) → doc. Commit.
- **T6**: reporte cierre fase 1 + propuesta fase 2 (deploys post-Jellyfin).

## Fase 2 (arranca cuando Jellyfin corre; gate abierto por el operador 2026-11-18)

- **T7:** Slice A — ABS deploy: verdict table workload-decision-review
  (reusa ADR-121 + curation §1-§3, provenance por fila), HelmRelease
  app-template + PVC + CNP. Commit.
- **T8:** Slice B — Job transcripción (imagen python pineada + faster-whisper
  + cache de modelo en PVC; input = drop audio-only, output = sidecar `.md`).
  Commit.
- **T9:** Slice C+D host-side — poller listening-log + MCP read `~/pkm`
  (watchers/scripts, no cluster). Commit.
- **T10:** PR fase 2 + CI + merge + post-merge L6.

## Validación k3d (2026-11-18, segundo run, worktree correcto)

- Stage 3 GATE: **GREEN** — `cilium-dbg preflight validate-cnp` in-pod:
  `All CCNPs and CNPs valid!` (34 archivos, incluye las 2 CNPs nuevas).
- Connectivity (informativa S6): exit 1 con 21 rojos — 2× `no-policies/
  pod-to-hostport` + 2× `allow-all-except-world/pod-to-service` (los 2
  fallos de plataforma conocidos) + 17× tests L7 (`client-egress-l7*`,
  `echo-ingress-l7*`). Los L7 no están en el baseline medido (1.20.3;
  el lane corre 1.20.4 sin re-medir — el propio skill lo marca).
  Atribución: las CNPs del slice seleccionan
  `app.kubernetes.io/name=audiobookshelf|transcribe` en `media`; los
  pods de test corren en `cilium-test-1` con otra identidad → mismatch
  de selector probado, no pueden causar esos rojos. Quedan como ruido
  ambiental/plataforma, no como señal del slice.
- Stage 5 salteado con prueba (cero archivos SOPS en el diff).
- Full log: `/tmp/k3d-slice2.log` (no commiteado; el repo guarda el
  veredicto, no el producto).

## Log

- **L1** (humano, verbatim): "me interesa la integración con audiobookshelf y la transcripción a texto de audiolibros... descargar el tau tequing de ama audiolibros... transcripción literal o ya estaría cubierto por el Anas Archive Literature Pipeline de PDF Files... en podcasts necesito la ingeniería y software engineering necesaria para transcribir... markdown files o el file system extension más óptimo... hacerle preguntas sobre el podcast... integrar ese podcast en Shellyfin o audiobookshelf... detectar o taggear la URL como podcast o audiolibro... no descargar el video... hacer la diferencia cuando quiero actually el video."
- **L2** (humano, verbatim): "el LLM lee ~/pkm, y la interfaz es una research en sí! hagamosla ahora... mi data de audiobookshelf tiene que estar trackada e integrada a mi PKM System... escuché 33% del podcast... interfaz de audio para grabar Audio Records en mi celular... sea integrada en el PKM y leída por un agente... Gentle Shell no tiene mobile version... debe ser agnóstica al YouTube... terminar de escuchar una ópera en Navidrome y decirle al agente... metadata enrichment... granular, no leer tanta terminal en el celular... prefiero integrar esa raw data y no hacer preguntas... entro a la PC y lo refino."
- **L3** (humano): "cual seria el orden ideal? faster-whisper setup o jellyfin? O podemos hacerlo en paralelo?... empezamos con faster-whisper?" Decisión: paralelo con separación — Jellyfin sigue en su worktree; este lane fase 1 sin cluster; fase 2 post-Jellyfin.
- **L4** (humano): "racionalicemos un poco más... cual seria... plan?... recordás el core intent?" → gaps GP1 loop consumo (lector del vault), GP2 gate cruza frontera vault/cluster (gate workstation-side), GP3 criterio éxito (5 preguntas Kabbalah).
- **L5** (humano): "dale, abrilo y ejecutá."
- **L6** (humano): jellyfin corriendo → fase 2 autorizada ("ejecutamos").
- **L7** (incidentes loop k3d #1, 2026-11-18): (1) el loop corrió desde el
  checkout principal (`branch=main`), no desde el worktree — creó/validó/
  destruyó un cluster `main` en vez del slice (colisión imposible: `create`
  habría fallado si `main` pre-existía; el destruido era el propio). Causa:
  `bash_background` hereda el cwd de la sesión, no del lane. (2) `| tail`
  recortó la evidencia stages 1-3. Regla: loops largos con `tee` + tail.
  (3) Los 28 rojos de connectivity fueron TODOS pod-to-world/L7-externo
  (exit 28, sin egress al mundo desde el sandbox) — ruido ambiental, no
  señal sobre las CNPs. El gate real es stage 3 (validate-cnp in-pod).
  Re-run pendiente desde el worktree, log completo, con SOPS_AGE_KEY.
