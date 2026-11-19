# Jellyfin SSO via OIDC plugin + Authelia

Browser SSO contra Authelia para Jellyfin; login local con password queda como fallback (Roku, reconcile Job, break-glass). Pre-merge sin tocar clúster live.

Status: Active
Lane: feat/jellyfin-sso

## Specs
- S1: "single sign on con Authelia en Jellyfin también" — login del browser vía Authelia, no password de la app
- S2: "mi PC es lo principal, Roku secundario" — Roku queda con login local (carve-out documentado, no bloquea SSO)
- S3: "todas las UI pensadas para registrarme con Authelia" — cliente OIDC en Authelia + ESO/contrato + lanes CNP, mismo molde que otros clientes
- S4: "ejecuta de punta a punta" — validación: render+kubeconform+contract audit+CI; prueba browser SSO post-merge en live por el operador; el reconcile Job y el admin local no regresan (fallback pineado)

## Tasks
- T0 (S1): supply chain — fork y release del plugin SSO con targetAbi para servidor 13.0.0 (pin 2026111613), URL del asset + schema SSO-Auth.xml para Authelia — route: research, commit
- T1 (S3): cliente OIDC en Authelia (clients entry + secreto ESO/contrato) + lanes CNP (authelia rule2 +media, jellyfin egress +authelia:9091) — route: implement, commit
- T2 (S1,S2): supply del plugin (zip vendoreado o egress pineado) + seed SSO-Auth.xml por molde cp -n + default provider local — route: implement, commit
- T3 (S4): validación + PR (L2/L3, kubeconform, contract audit, CI; browser SSO lo prueba el operador post-merge) — route: verify, commit

## Log
- L1 (user, verbatim): "No deberíamos tener single sign on con auxilia en Shellyfin también. Lee ese harness del cluster. Todas las UI están pensadas para que me registre con Auxilia. Y no con su específica UI User Password Credentials. Fíjate esa integración. Estoy casi seguro que Shellyfin debe tener una Auxilia. Y OETC and or SSO integration."
- L2 (user, verbatim): "Recuerda que el Roku no es lo principal, sino mi PC. Pero bueno, supongo que la investigación sobre el SCO y OEDC tiene que responder esa pregunta, ¿no?"
- L3 (user, verbatim): "si, autorizo, eejcuta de putna a punta"
- L4 (2026-11-19): research previo (mwnmap3d): core sin OIDC nativo; plugin 9p4 archivado + forks (K0lin/Flowfin/danbro96); Authelia documenta el plugin como community (v4.39.19/10.10.7/plugin v4.0.0.3); coexistencia exige default provider local; ranking: (c) plugin+cliente, (b) ExternalAuth split después, (a) status quo. Servidor live 13.0.0 (no 12.x) — targetAbi a confirmar en T0.
- L5 (2026-11-19): worker caido dos veces por infra (provider_unavailable + timeout); takeover inline. Revision: todo T1/T2 presente y verde local (kustomize, kubeconform, values-subset, sha256, sin secretos). Agregada inline la mitad de ingreso del bridge para media/jellyfin (fuera de las surfaces del worker). Audit ensena: el broker agrega payloads, nunca enmienda records; el gate exige paths namespace-local. Diseno final espejo forgejo: dos records, un VAR, rotados juntos. Ceremony media OK (valor vivo v5); lado authelia pendiente de hand-amend humano.
- L6 (2026-11-19): autorizacion explicita del operador para que el agente ejecute el amend del contrato (desvio documentado del skill: el broker no enmienda). App amend manual k8s/authelia/authelia (+keys +property +sin tocar consumers); converge con root escribio AMBOS paths con UN solo valor fresco (media rotado al mismo para no bifurcar); validate+audit+audit-live 0 errores. ESO jellyfin-secrets + authelia-cookie quedan pareados por diseno forgejo.
