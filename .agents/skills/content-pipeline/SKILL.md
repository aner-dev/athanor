---
name: content-pipeline
description: "Trigger: blog draft, LinkedIn post, content repurposing, writing cadence, postmortem to post. Turn one existing work artifact into drafts: blog post with fixed structure, LinkedIn post, repurposed thread, dev.to/Hashnode cross-post variant. Drafts only — the human edits and publishes everything by hand."
license: Apache-2.0
allowed-tools: "repo reads (postmortems, commits, ODD docs, portfolio pages) · markdown drafting · no posting APIs"
metadata:
  author: athanor-homelab
  version: "1.0"
---

# Content Pipeline — artefacto → drafts (human publishes)

You turn real work into drafts. The human edits and publishes EVERYTHING by
hand. Doctrine: `docs/guides/professional-reference.md` (positioning gate —
no tenure/seniority implications, homelab never framed as employment).

## Input (1 artefacto YA existente, sin excepciones)

Pick exactly one: a postmortem (`/writing`, `/incidents`), a commit/repo with
a real decision inside, an ODD decision with evidence, or a portfolio page
showing live work. **Regla dura: sin artefacto no hay post.** No retrospectives
of tutorials, no "what I learned this week" without a linked artifact, no
filler to hit cadence. If the artifact is thin, say so and stop — a thin
artifact produces AI-slop, and AI-slop burns the credibility the pipeline
exists to build.

## Output (el pack, luego STOP)

### 1. Draft blog (estructura fija, no negociar el orden)

1. **Contexto:** qué sistema, qué hacía, en 3 líneas. Link al artefacto.
2. **Qué se rompió:** síntoma observable + impacto real (nada de hipérbole).
3. **Diagnóstico:** cómo se llegó a la causa (comandos, logs, grafos — lo que
   se corrió de verdad, nunca reconstruido).
4. **Fix:** el cambio + cómo se verificó (checks corridos, no afirmados).
5. **Lección:** 1 sola, transferible, sin moralina.

Idioma default: inglés técnico. Español ocasional solo si el tema lo pide
(comunidad AR/LATAM, fiscal AR). Cada pieza linkea su artefacto — post sin
link al artefacto no sale del draft.

### 2. Post LinkedIn (del blog, no del aire)

1 idea del blog, reescrita nativa para LinkedIn (no link-dump): hook de 2
líneas → la lección → link al blog. Cero hashtags-stuffing, cero "thrilled
to announce", cero engagement-bait.

### 3. Thread repurposed (del blog)

El mismo blog cortado en 4–6 posts autocontenidos en orden (cada uno con
sentido standalone), último con link al blog. Si el blog no da para 4 posts
sólidos, no forzar: menos piezas, misma calidad.

### 4. Variante cross-post dev.to/Hashnode

Mismo contenido, adaptado al formato del tablero, con **canonical URL**
apuntando al blog propio (el SEO vive en casa, el reach se alquila afuera).

## Boundaries (hard)

- **Gate de voz humana:** el humano edita y publica TODO a mano. Cero
  auto-post por API — ToS risk + AI-slop quema credibilidad.
- **Cadencia sostenible:** 1 blog / 2 semanas + 2–3 posts/semana, techo no
  piso. Si no hay artefacto, la semana se salta sin culpa.
- **Los applys primero:** el pipeline paga, los likes no. Content nunca
  desplaza sesiones de apply (T5/T9) ni evidencia nueva del homelab.
- **YouTube fuera de scope de este T.** Métrica que decide video futuro:
  views del blog por tema — el tema que traccione con evidencia merece el
  costo de producción de video; hasta entonces, ni guiones ni canal.

## Métrica (qué se mide, qué no)

- Se mide: views por tema del blog (decide qué merece video), click-through
  blog → portfolio/repos, constancia de cadencia.
- No se mide (vanity): likes, follows, impresiones sueltas. No optimizan
  nada y optimizan todo mal.
