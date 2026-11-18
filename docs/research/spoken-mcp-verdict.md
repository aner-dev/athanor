# MCP read sobre ~/pkm: veredicto de vehículo (D)

## Decisión

Servidor MCP **file-direct sobre markdown** (forma `StevenStavrakis/obsidian-mcp`:
lee el filesystem, Obsidian no necesita estar abierto), read-scoped a `~/pkm`,
corriendo en el host Linux. No los que corren dentro de Obsidian como plugin
(`aaronsb`, `KingOfKalk`) — exigirían el desktop abierto — ni los atados al
plugin Local REST API (`cyanheads`) por la misma razón.

## Por qué no vectores (reafirmado de fase 1)

El vault es chico y grep + lectura directa por el agente rinden más que una
infra de embeddings que mantener. Si el corpus crece 10x, se re-evalúa.

## Hogar

Host-side, fuera del repo del cluster (el vault es personal). Candidato a
absorber por el SRC decoupled local cuando exista. Este lane no implementa el
server: deja el vehículo decidido y el scope (read `~/pkm`, sin write salvo
carpeta inbox explícita) fijado para el lane que lo instale.
