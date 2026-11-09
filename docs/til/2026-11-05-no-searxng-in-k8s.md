---
tags: [RSS]
---

# SearXNG en k8s es ROI negativo con un consumidor — y el potencial no vota

## Contexto

Venía con la idea vieja de deployar SearXNG en el cluster (`apps/searxng`,
hasta hay repo de referencia). El ODD fetch-resilience lo ponía en
workstation-podman y eso me hacía ruido: ¿no merece ODD propio en cluster,
con app-template, CNP, storage, secretos?

## Sorpresa

La cuenta es brutal y simple. Costos ciertos: ceremonia `apps/` completa
(CNP lanes, PVC para Valkey, Brave key vía ESO, pin+automation, recursos en
nodo único, upgrades del chart ajeno) = un ODD platform entero + mantenimiento
de por vida. Beneficios cobrables hoy: availability cuando la workstation
duerme (mis búsquedas en ese estado son ~cero), auditabilidad GitOps de un
search box de un usuario, opcionalidad futura (gratis igual: el patrón k8s
queda archivado como referencia). Costo grande y cierto vs beneficio chico y
especulativo = negativo. Y el móvil vía tailnet no cambia nada: `tailscale
serve` expone el podman-workstation al teléfono sin que el plano importe; lo
que decide es uptime, no VPN.

## La regla que me llevo

El potencial de integración no vota; votan los consumidores contados. La
reversibilidad sí se documenta: puerta de promoción explícita (segundo
consumidor real o requisito de availability con workstation apagada → ODD
`apps/searxng`, patrón k8s ya referenciado). YAGNI con rampa de salida. Si lo
quiero en cluster por aprender, se presupuesta como hobby, no como infra.

## Operator's words

[ ]
