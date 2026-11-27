# Rabby agentic skill and vendored context
Status: Active. Date: 2026-11-24 (last Status change).
Branch `docs/rabby-agentic-skill` based on `forgejo/main`.
Lane: L2-L3 local (docs, skill and AGENTS registration only).
Risk: item 3 (AGENTS.md and skills are contracts other agents consume)

## Specs

- **S1** "1: En la interface de Ravi Mobile App es algo confusa porque es nuevo para mí, entonces nuevas conexiones y neuroplasticidad. Entonces creo que debes hacer una Scouring Research para traer documentación vendoreada y crear agentic skills de Rabbi. Así no tengo que dar contexto extra cada vez que hay una Rabbi Interaction. Simplemente menciono la palabra Rabbi y demás triggers de agenti que vos tenés que diseñar para que se cargue esa skill con todo el contexto curado y óptimo para una interacción sobre Rabby. ¿Te parece correcto? (todo 'Ravi' es rabby, /gentle:voice...)"
- **S2** "2: es el QR code y string code que me sale en rabby para 'copy'?"
- **S3** "el receiver sería una direccion publica que identifica mi wallet para que le llegue el dinero como un 'alias' de mercadopago? o estoy entendiendo mal?"
- **S4** "3: con respecto a OWS, CLI, SDK, etc; debemos integrar, inclusive en las agentic skills, algo con rabby? usaría rabby como el main 'argument' de los OWS CLI commands?"
- **S5** "4: dame las preguntas necesarias para supersedear esa ADR-135, explicame que implementa y te digo si la acepto o no."

## Tasks

- T1 (S1) — Scout official Rabby docs and local doctrine; vendor concise source-backed references, including create/import, seed backup, copy address/QR, Base networks, dApp approval and phishing warnings. Route: parent-delegated scout already done. Status: done. Commit: pending.
- T2 (S1,S2,S3,S4) — Create `.agents/skills/rabby/SKILL.md` with triggers `Rabby`, `Ravi`, `Rabby Mobile`, `receiver`, `QR`, `copy address`, `Base`, `dApp approval`, plus references and OWS boundary. Route: writer worker. Status: pending. Commit: pending.
- T3 (S1,S2,S3,S4) — Add curated research doc and index row, update `AGENTS.md` registration. Route: writer worker. Status: pending. Commit: pending.
- T4 (S5) — Present ADR-135 supersession questions to the operator with an explanation of what the new ADR would implement. Route: parent inline. Status: pending. Commit: pending.
- T5 (S1-S5) — Checks, independent verifier for Risk item 3, PR and merge. Route: parent inline. Status: pending. Commit: pending.

## Log

- L1 (user, verbatim, 2026-11-24): "1: En la interface de Ravi Mobile App es algo confusa porque es nuevo para mí, entonces nuevas conexiones y neuroplasticidad. Entonces creo que debes hacer una Scouring Research para traer documentación vendoreada y crear agentic skills de Rabbi. Así no tengo que dar contexto extra cada vez que hay una Rabbi Interaction. Simplemente menciono la palabra Rabbi y demás triggers de agenti que vos tenés que diseñar para que se cargue esa skill con todo el contexto curado y óptimo para una interacción sobre Rabby. ¿Te parece correcto? (todo 'Ravi' es rabby, /gentle:voice...) 2: es el QR code y string code que me sale en rabby para 'copy'? el receiver sería una direccion publica que identifica mi wallet para que le llegue el dinero como un 'alias' de mercadopago? o estoy entendiendo mal? 3: con respecto a OWS, CLI, SDK, etc; debemos integrar, inclusive en las agentic skills, algo con rabby? usaría rabby como el main 'argument' de los OWS CLI commands? 4: dame las preguntas necesarias para supersedear esa ADR-135, explicame que implementa y te digo si la acepto o no."
- L2 (scout, 2026-11-24): official sources found for Rabby integration, security warnings, create/import and Base/Base Sepolia; copy-address/QR semantics are sparsely documented officially. Local doctrine says phone/Rabby is custody layer, address is public and not a secret, Waydroid has zero keys, OWS CLI takes wallet names/policy files rather than Rabby app. ADR-134 is Factura E emission; ADR-135 does not exist in this lane and must supersede it under ADR-053/055 rules.
