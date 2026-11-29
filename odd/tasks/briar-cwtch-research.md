# Briar + Cwtch Deep Research vs Simplex — Homelab Fit
Status: Closed
Lane: docs/briar-cwtch-closeout

## Specs
- S1: "https://briarproject.org/"
- S2: "https://git.openprivacy.ca/cwtch.im/"
- S3: "Estoy desplegando Simplex chat y va bastante avanzado, casi terminado ese deploymento."
- S4: "acabo de ver desde mi fuente de Hated One, el creador de contenido, que esas dos apps, Briar and Cutch, son las mejores, por lejos, incluso mejor que SimpleX, Chat, para privacidad, anonimidad y seguridad de Messaging, Messaging Apps."
- S5: "analizar si es worth it integrarlos como otros deployments del HomeLab o incluso setapearlos en el host fuera del Home Lab."
- S6: "O si incluso no están hechos para self-hostar y debería simplemente instalar la aplicación usarlo como cliente."
- S7: "Y obviamente también crea una human guide."
- S8: "Y Deep Documentation sobre ambas."

## Tasks
- [x] T1: Briar deep research — protocolo, modelo anonimidad/seguridad, transportes (Tor/Bluetooth/WiFi), mailbox/relay, qué es self-hosteable y qué es solo cliente (S1,S4,S5,S6)
- [x] T2: Cwtch deep research — protocolo, modelo metadata-resistance, roles servidor/infra vs cliente, qué es self-hosteable y qué es solo cliente (S2,S4,S5,S6)
- [x] T3: Comparativa Simplex vs Briar vs Cwtch + veredicto Homelab (deploy k8s / host fuera del lab / solo cliente) con razones (S3,S4,S5,S6)
- [x] T4: Human guide + Deep Documentation sobre ambas, en docs/guides/ (S7,S8)

## Log
- L1: Pedido original verbatim: "https://briarproject.org/ https://git.openprivacy.ca/cwtch.im/ Estoy desplegando Simplex chat y va bastante avanzado, casi terminado ese deploymento. Pero acabo de ver desde mi fuente de Hated One, el creador de contenido, que esas dos apps, Briar and Cutch, son las mejores, por lejos, incluso mejor que SimpleX, Chat, para privacidad, anonimidad y seguridad de Messaging, Messaging Apps. Entonces, tirar el multi Scout Deep Research sobre ambos y analizar si es worth it integrarlos como otros deployments del HomeLab o incluso setapearlos en el host fuera del Home Lab. O si incluso no están hechos para self-hostar y debería simplemente instalar la aplicación usarlo como cliente. Y obviamente también crea una human guide. Y Deep Documentation sobre ambas."
- L2: Simplex existente en apps/simplex/ (deployment casi terminado, no tocar). Research read-only, sin manifests ni cluster hasta T3.
- L3: Closeout 2026-11-29 en docs/briar-cwtch-closeout desde forgejo/main: T1-T4 verificados [x], guía en docs/guides/briar-cwtch-human-guide.md y deep-dive en docs/research/2026-11-28-briar-cwtch-deep-dive.md. Veredicto: solo clientes, no desplegar en homelab. Host-plan queda fuera de este lane (solapa con CachiOS).
