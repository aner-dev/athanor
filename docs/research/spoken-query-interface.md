# Query interface: MCP read sobre ~/pkm

## Patrón (research web, 2026)

El estándar de facto para "agente aware del vault" es un **server MCP local
sobre los markdown**: media docena de proyectos (obsidian-mcp-plugin de
aaronsb, obsidian-mcp de StevenStavrakis, obsidian-mcp-server de cyanheads,
vault-mcp-server de KingOfKalk) exponen tools `read/search/edit` con scope por
carpeta. Ninguno requiere que Obsidian esté abierto (los standalone leen el
filesystem directo).

## Propuesta para nosotros

- Server MCP propio o adaptado, **read-scoped sobre `~/pkm`** (write solo si
  un caso lo exige, con carpeta permitida explícita).
- Lo consume cualquier agente de Gentle Shell: el vault pasa de "path que hay
  que conocer" a "capability declarada".
- Corre en el host Linux (donde vive el vault), no en el cluster: es
  interfaz personal, no workload.

## Hogar futuro

Un SRC decoupled y local, como planteó el operador. El lane no lo espera: el
MCP directo es el paso 1 y el SRC lo absorbe cuando exista.

## No-goals

Nada de embeddings/RAG vectorial en fase 1: el vault es chico y grep + lectura
directa por el agente rinden más que unainfra de vectores que mantener. Si el
corpus crece 10x, se re-evalúa.
