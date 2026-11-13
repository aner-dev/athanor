# ODD: audiobook-engine

- **Status:** Active
- **Lane:** docs/audiobook-engine
- **Branch:** docs/audiobook-engine
- **Base:** forgejo/main 600a796f (re-verified at closure; fork was 75964964)
- **TDD:** off (docs-only, no runner)
- **ADR:** 120 + 121 taken by this slice (both free vs base, check-adr --base PASS)

Header: decidir engine audiobooks ermitaño + hardening media/ + players + enrichment local. Docs-only slice, sin cluster live.

## Specs

- **S1:** "mis audiobooks son biblioteca de ermitaño." Irreplaceable -> longhorn-media-retain + RustFS lane, no ADR-047 re-descargable.
- **S2:** "audiobookshelf deberia ser deployed within 'media' namepsace regarding the current standard? or rather I shoudl use an 'audiobookshelf' namespace and having it 'feeding from' media namespace for storage?" + "TODOS en 'media'. un SPOF y blast radius enorme, y en contraste y disonancia con el current athanor homelab topology k8s cierto?"
- **S3:** "el 'security enforcement' que parece ser 'sacrificado' por el namespace unico se logra through RBAC, CNP, zero-trust, y demas?" + "quiero tomar todas las medidas de seguridad necesarias y optimas para cubrir el PSS privileged risk" + "no debemos racionalizar un plan de RBAC/CNP/Quota enforcement? Y, no debemos crear un CI pre-merge para 'media/' dedicado que solo cargue en sus PRs?"
- **S4:** "no uso ni usare en el futuro NADA de IOS, documenta esta decision en un 'mobile hardware reference.md' de homelab o ~/pkm." Android-only Honor X6a Plus.
- **S5:** "symfonium habia sido descartada en un rationale anterior" + "habia recomendado: https://github.com/austinried/subtracks y otras mas" + "Para que necesito pagar si no necesito toda la funcionalidad de symfonium? el metadata enrichment que propone otorgar symfonium lo tengo YA vendoreado en .md y gratis" + "simplemente voy a poner 'psalmen davis 1' -> play. todo lo complejo en metadata y demas se hace en el gentle-shell harness y ~/pkm sessions en mi PC, no celular. anota este 'intent' en un .md"
- **S6:** "documentá la decisión de descartar audioserve." + "pegala en el ADR ese descarte de audioserve y commiteá."
- **S7:** "no entiendo lo de 'miss-rate' antes del scouting. ya que, quiero tener un metadata enrichment local segun el enfoque polimata y de estudio del PKM que es indiferente a cualquier metrica." + "bookbrainz y demas 'criticos'. Luego, el polo opuesto, lo 'popular' = goodreads. tiene API goodreads? es viable fetchearla y usarla como data source? o hace que amazon trackée toda mi movida? goodreads seria el rateyourmusic.com-like website pero para books"

## Tasks

- [x] T1 Lane + curaduria optima anotada (S1-S7) Route: inline (docs-only slice) Commit: this slice (docs/research/audiobook-engine-curation.md)
- [x] T2 RBAC/CNP/Quota + CI gate spec para media/ (S3) Route: inline spec, script fuera de slice Commit: this slice (ADR-120 + ADR-117 amendment)
- [x] T3 Players Android-only + intent playback vs enrichment (S4-S5) Route: inline Commit: this slice (mobile-hardware-reference.md + music-player-intent.md)
- [x] T4 ADR-120 + enmienda ADR-117 + descarte audioserve (S6) Route: inline Commit: this slice (ADR-121)
- [x] T5 Book lane ingest-once-query-never criticos vs popular (S7) Route: inline, scouts rankeados Commit: this slice (curation section 6)
- [ ] T6 Cierre: check-adr + base-integrity + push + PR (S1-S7) Route: inline Commit: pending (checks PASS pre-commit, push/PR human-authorized next)

## Log

- **L1:** user verbatim 2026-11-13: "hace recall en engram y .md sobre todo lo que tenga que ver con audiobook shelf. necesito saber que engine voy a desplegar para mi audiobook pipeline del arr stack. o quiza incluso, crear mi interfaz propia? lee tambien el requisito de ~/pkm/music, lo conceptual y el 'philosophical & conceptual/theorical' intent que tengo, es el mismo across all the arr stack & media. hace deep research sobre los projectos populares en github. Ya que nose si audiobookshelf es un monstruo de RAM y CPU en javascript suboptimo, o no para tanto. Quiza hay un rust-based replacement mejor e.g., etc." + follow-ups biblioteca ermitaño, namespace media vs dedicado SPOF/blast, RBAC/CNP/Quota + CI dedicado, no-iOS + subtracks vs Symfonium + intent playback, descarte audioserve + commit, miss-rate vs enrichment polimata + bookbrainz criticos vs goodreads popular + tracking.
