# Guía humana: biblioteca hablada (qué se construyó y cómo se usa)

## Qué tenés hoy

- **Audiobookshelf** corriendo en `https://audiobookshelf.athanor.local`
  (usuario `Admin`, password garbage en KeePassXC).
- **Transcripción automática**: todo audio que cae en el inbox se
  transcribe solo (faster-whisper, Job en el cluster) y deja su `.md` al
  lado, con timestamps y frontmatter.
- **Progreso trackeado**: un poller anota cuánto escuchaste de cada obra
  en tu vault, sin que hagas nada.
- **Captura por voz desde el celular**: grabás un voice memo, se sincroniza
  solo, se transcribe solo, cae al inbox. Nadie te pregunta nada en el
  teléfono: lo refinás en la PC al día siguiente.

## Qué hacés vos (lo único manual)

1. Crear el usuario `Admin` una vez (ya) con password de `openssl rand`.
2. Escuchar y opinar: la cura (qué vale, qué se archiva, qué se cita) es
   tuya, a los 30 días como el resto del vault.
3. Decidir admisiones: cada obra nueva necesita sus 4 preguntas escritas
   (la skill te las pide, vos respondés las de significado).

## Qué hace el sistema solo

Vendorear audio-only → (dedup vs tu biblioteca de texto) → transcribir si
es gap → sidecar `.md` → scan en ABS → progreso al vault. Vos solo ves
los drafts en `001 - captura/` y las obras en ABS.

## Reglas que no se negocian (tuyas, anotadas para que el sistema las cumpla)

- Nada de UI salvo el setup: bibliotecas y config van por API/código.
- En ABS no hay dominios (filosofía, ciencia...): eso vive en tu vault.
  En ABS hay *tipos de dato*: audiolibros completos vs podcasts seriales.
- Lo transcripto por faster-whisper vs lo vendoreado ya hecho NO son
  bibliotecas distintas: es una propiedad de cada nota (`origen:`).
- Los corpora de adquisición denegados (See XREF-017 in docs/research/external-research-index.md), Goodreads y Amazon están prohibidos como
  fuentes (tu propia allowlist/denylist del vault).
