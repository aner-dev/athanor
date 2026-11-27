# testing-gate-link — orden testing→review + vínculo fetch→aserción machine-checked

Status: Active. Date: 2026-11-14 (last Status change).

Branch `fix/testing-gate-link` from `forgejo/main` `4550ec6f`. Delivery: `single-pr`. Lane: `L2-L3 local` (docs + runner offline, sin cluster).

## Specs

- **S1** "al terminar el ODD exec, deberia tirar review y que de ahora, en vez de 'PR readiness', 'testing readiness'? or rather deberiamos tirar el testing antes de la review del code?" + "lo mas logico para mi es pre-review, no tiene sentido tirar review antes de testing" + "Cambio el AGENTS.md? o no? creo que si requiere ese cambio." Check: `AGENTS.md` fija que la review fresca corre despues del testing lane y cita su par de veredictos; un `INCOMPLETE` en cualquiera es gap, no aprobacion.
- **S2** "que dice el estandar de testing creado?" + "debemos implementar el estandar lo mas optimo posible": el vinculo fetch→asercion (§4.3 "No fetch row, no assertion") pasa de prosa a machine-checked. Check: template lleva columna `Fetch (F#)` en §4 y `scripts/check-workload-plan.sh` exige la columna y que cada `F#` citado exista en el fetch log; `workload-conformance-standard.md` §4.3/§9 lo registra como machine-checked.
- **S3** "creamos agentic skills?" Check: no se crea skill nueva (S4 del contrato lo prohibe); coherencia: ningun `five of the seven` restante en archivos normativos, regla 5 documentada, sin valores secretos.

## Tasks

- T1 [x] S1,S2,S3 — doc ODD commit #1. Evidence: este archivo.
- T2 [x] S1 — `AGENTS.md` linea orden testing→review. Evidence: AGENTS.md:96 testing-first pair quote.
- T3 [x] S2 — template columna `Fetch (F#)` + runner check + fixtures RED/GREEN. Evidence: filled+F1 PASS, no-Fetch-col VIOLATION, F9-dangling VIOLATION §4.3 (/tmp fixtures).
- T4 [x] S2,S3 — standard §4.3/§9 + verificacion runners + commit + push. Evidence: standard §9 nueva fila fetch-link yes.

## Log

- L1 (user, verbatim, 2026-11-14): "ok, ahora leyendo el harness, dame la explicacion del workflow. al terminar el ODD exec, deberia tirar review y que de ahora, en vez de 'PR readiness', 'testing readiness'? or rather deberiamos tirar el testing antes de la review del code? que dice el estandar de testing creado? creamos agentic skills? lo mas logico para mi es pre-review, no tiene sentido tirar review antes de testing, pero quiero asegurarme que el harness esta aplicando esto. Cambio el AGENTS.md? o no? creo que si requiere ese cambio."
- L2 (user, verbatim, 2026-11-14): "si, agrega todo, debemos implementar el estandar lo mas optimo poisible"

- L3 (evidence, 2026-11-14): T2+T3 done en lane fix/testing-gate-link. README sin "five" (solo handoff historico wiring.md:26, se deja). Sin secretos en el diff (nombres solo).