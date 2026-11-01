# Handoff: razonar el FQDN de `fix-ci-runner-cnp-fqdn` en sesión fresca

Rama local: `fix/ci-runner-cnp-fqdn` (= `c856ac4d` + este doc). No pusheada, no es PR.
El lane madre (`fix/ci-runner-fetch-403`, PR #233) ya mergeó: outage superado, watcher activo.

## Lo que hace `c856ac4d`

Agrega a `forgejo-runner-cnp` una regla egress:

```yaml
- toFQDNs:
    - matchName: "forgejo.athanor.local"
  toPorts:
    - ports: [{port: "443", protocol: TCP}]
```

Intento: cubrir el path real del daemon (VIP internal-gateway .241:443 = world),
que ninguna regla cubre (solo hay forgejo-pods:3000 + FQDNs públicas:443).

## Por qué está en duda (leer antes de mergear)

1. **No habría evitado el outage del 30-oct.** El deny fue por identidad desconocida
   (conntrack con `SourceSecurityID=116050` muerta post-GC), no por falta de regla.
   Fail-closed sobre identidad inexistente pega igual con el FQDN puesto.
2. **Mecanismo sin explicar:** con la política actual, conexiones frescas del pod a
   world:443 DEBERÍAN denegarse por letra, pero pasan (healthz 200, POSTs 415/401/200
   logueados en Forgejo, FetchTask 200 cada 2s tras el restart). Nadie determinó qué
   regla las deja pasar. Mergear un allow para un path que ya pasa es endurecer un
   hueco latente — válido, pero hay que saber cuál es el hueco real primero.
3. **Riesgo de ensanchar de más:** el FQDN resuelve a la VIP interna; el allow es a
   world:443 para esa IP. Alcance mínimo, pero igual es ensanche de egress.

## Evidencia disponible (todo verificado 30/31-oct, en el lane madre)

- `odd/tasks/fix-ci-runner-fetch-403.md` (mergeado en #233): timeline 21:58:47→21:58:49,
  Hubble `http-request DROPPED` en egress, `116050` inexistente vs `108009` creada 21:28:19Z.
- Realized egress del endpoint (5 reglas, sin world:443): ver L3 del doc madre.
- `ccnp-entity-ingress-gateway-envoy` selecciona `reserved:ingress` (el Hubble del drop
  mostró esa label en el source) — descartado como vía porque sus puertos world no
  incluyen 443, pero re-verificar con `cilium policy get` completo.
- scripts/check-runner-path.sh ya monitorea: si el FQDN se mergea, el watcher sigue
  válido (sonda stale-ID independiente de reglas).

## Preguntas para la sesión fresca (orden sugerido)

1. ¿Por qué pasan las conexiones frescas? Candidatos: DNAT-a-backend antes del check
   de egress; clasificación de la VIP como `cluster` en algún hook; proxy-L7 que solo
   evalúa H2 de conexiones viejas. Cómo: `cilium endpoint get <id>` completo del pod
   vivo, `cilium policy get`, Hubble FORWARDED vs DROPPED para un POST fresco H1 y uno
   H2 (el H2 desde el pod requiere `kubectl debug` ephemeral — es diagnóstico, sale solo).
2. Según (1), decidir UNA: (a) mergear `c856ac4d` como hardening explícito; (b) dropear
   la rama (el path ya pasa por mecanismo legítimo documentado en este doc); (c) enmendar
   (ej. `toCIDRSet` a la VIP en vez de FQDN, si el problema es visibilidad DNS del agente).
3. Si (a): anotar en el doc madre por qué el FQDN no evita recurrencia de ESTE outage
   (lo evita solo un restart + el watcher ya alerta predictivo).

## Restricciones vigentes del lane madre

- Sin valores de secretos (ni leerlos para "probar" el token del runner).
- Push/PR de esta rama solo con orden explícita; merge lo hace el humano.
- No tocar `apps/portfolio-site/`, ni worktrees `fix-ci-image-*`.

## Log

- L1: commit `c856ac4d` + dudas honestas registradas 31-oct (el FQDN no evitaba el outage).
- L2: este handoff, para razonar (a)/(b)/(c) en sesión fresca.
