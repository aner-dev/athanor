# Defensa: tiers core vs extended (topología de controllers)

Fuente: [ADR-067](../adr/067-core-vs-extended-controller-tiers.md). Pregunta que responde: *"¿por qué esta topología?"*

## Pitch 60 segundos

> Separé los controllers en dos tiers por blast radius, no por tema. Core es lo que sostiene el cluster — Cilium, Longhorn, cert-manager, OpenBao — y extended son capacidades reemplazables: DNS, bases, backups, autoscaling. Flux los reconcilia en ese orden, así el orden de boot está garantizado por construcción: nunca arranca un consumidor antes que su sustrato. Y cada controller nuevo entra por un test de una frase: *¿el cluster reconcilia apps sin esto?* No → core. Sí, degradado → extended.

## Cierre del follow-up

Cuando pregunten cómo evitás que se degrade con el tiempo:

> El test vive en la ADR, cada PR lo responde. Sin eso, la topología era intuición mía; con eso, es regla auditable.

## Por qué compra

Lo que evalúa un hiring manager en un junior no es si sabés GitOps, es si tus decisiones sobreviven sin vos.
