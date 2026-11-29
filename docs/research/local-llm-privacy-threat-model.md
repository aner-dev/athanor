# Local LLM privacy threat model — 2x DGX Spark vs cloud API

Fecha: 2026-11-17
Status: research, no implementado
Alcance: justificar y operar LLMs locales (DeepSeek V4.1-Flash-1017 y familia) para data que NO debe ir a cloud providers: bancos, passwords/secretos, DNI/CUIT/CUIL, domicilios, datos fiscales, y metadata tipo 'government tracking'.

## 1. Qué comprás y qué no

Con 2x DGX Spark (~9-12k EUR hoy por suba de DRAM, antes ~9k por 2 unidades) comprás **control de destino**, no anonimato.

- Cloud API: cada prompt sale de tu máquina, se loguea, se factura por tokens, y vive bajo otra jurisdicción. DeepSeek declara que colecta y almacena datos personales en China. OpenAI/Anthropic/Google hacen lo propio en US/EU. "No entrenamos con tu data" es promesa contractual, no garantía técnica.
- Local bien operado: los pesos (MIT, fijos en tu disco) no mandan nada. Cambian solo cuando vos los cambiás, al revés de la API que movió `deepseek-flash` a 1017 overnight el 17-oct-2026.
- Lo que NO te da solo: anonimato (que nadie sepa que inferiste), integridad del supply chain, ni borrado seguro de tus propios logs.

Si tu modelo mental es "gasto 15k y soy invisible", estás sobrepagando. Si es "nada de bancos/DNI/passwords sale de mi LAN", entonces sí paga.

## 2. Activos a proteger

1. **Credenciales:** passwords, API keys, kubeconfigs, tfstate con secrets, .env, tokens Forgejo/GitHub, OpenBao paths.
2. **Data bancaria/fiscal:** CBU, alias, movimientos, resúmenes, datos de AFIP/ARCA, CUIT/CUIL, facturación.
3. **Identidad:** DNI, nombre + domicilio + fecha nacimiento, fotos de documentos, biometría si la hubiera.
4. **Metadata de tracking:** IPs, horarios, patrones de consulta, grafo de "quién preguntó qué sobre quién". Esto es lo que más subestiman: 100 queries sobre un CUIT arman un perfil aunque cada query parezca inocua.
5. **Pesos y sistema:** checkpoint 156-510GB según build, engine (vLLM/SGLang/llama.cpp/DwarfStar), gateway local, logs.

## 3. Adversarios y vectores

| Adversario | Capacidad | Vector típico |
|---|---|---|
| Cloud provider / subprocesador | logs, billing, retención legal, cambio de pesos sin aviso | API, "cloud" Ollama (`:cloud` manda a sus servers), plugin que hace fallback a cloud |
| Estado / requerimiento legal extranjero | acceso a data en su jurisdicción | API en CN/US, backup en S3 público, mail sin cifrar |
| ISP / red local | ve destinos, volúmenes, timing | descarga de 500GB de HF es fingerprint obvio; DNS sin cifrar |
| Criminal / breach | compra leaks, scraping | logs locales sin cifrar, backup sin SOPS, WebUI expuesta, disco sin wipe |
| Supply chain | GGUF troyanizado, engine con RCE, skill maliciosa | builds comunitarios (Unsloth, mlx-community, DwarfStar de antirez hecho con agentes), `curl \| sh` |
| Vos mismo | pegar un secret en el prompt equivocado | clipboard, shell history, `mem_save` con contenido sensible |

El vector #6 es el que más incidentes causa. El threat model falla si no lo cubre.

## 4. Arquitectura mínima para que los 15k sí paguen privacy

2x DGX Spark GB10, 128GB unified c/u, link RoCE DAC QSFP (el cable que todos olvidan), DGX OS 7.x. Modelo: build cuantizado (UD-Q2_K_XL / IQ2_XXS / DwarfStar q2 / EXL3 2.9bpw), Engram 183 GiB en host RAM o SSD con lazy-mode, split ~81 GiB por nodo. 38-73 tok/s single-stream es normal, no es un datacenter.

Reglas duras:

1. **Tiering obligatorio.** Sensible siempre local. No-sensible puede ir a API barata ($0.30/$1.20 por 1M). No mandes todo al bicho grande solo porque podés; para DNI/passwords un Qwen3.8-27B (24GB) o GLM-5.3-Flash residente es mejor que V4.1-Flash con offload a SSD.
2. **Sin egress por defecto.** El endpoint OpenAI-compatible escucha solo en LAN/tailnet. Sin fallback a cloud en el cliente (prohibir `*:cloud` en Ollama, `base_url` fijo a `http://spark-lan:8000`). Verificación por efecto: `tcpdump` / contador de firewall en 0 durante inferencia.
3. **Pin + hash.** Fijá engine (vLLM >=0.31, SGLang cookbook, llama.cpp commit) y hash del GGUF. Los builds de octubre-noviembre 2026 tuvieron re-uploads que rompían carga. Sin pin, no hay reproducibilidad.
4. **Disco y logs.** LUKS en reposo, logs sin prompts completos (o con retención corta), nada de prompts con secretos en `mem_save`, Engram, git, o backups sin SOPS. `history -c` no es control; redacción en el gateway sí.
5. **Red.** Management por Ethernet/WiFi separada del link RoCE. WebUI (Open WebUI) solo vía tailnet con auth, nunca expuesta. ntfy solo para alertas sin contenido del prompt.
6. **Supply chain.** HF solo `deepseek-ai/DeepSeek-V4.1-Flash-1017` + conversiones con firma/medición top-1 conocida (Unsloth publica 82-98% según quant). DwarfStar se declara hecho con agentes: tratar como dependencia nueva, auditar antes de pilot.
7. **Operación.** Un writer a la vez, timeout largo en primera carga (`VLLM_ENGINE_READY_TIMEOUT_S=3600`), timeout corto en queries. Backup del contrato, no de los prompts.

Lo que NO hacer: exponer el endpoint, loguear a Loki/VictoriaLogs sin redacción, pushear el feature doc con ejemplos reales de DNI/CUIT, guardar sesiones con data sensible en memoria persistente.

## 5. ROI honesto con 150k USD/año

- Contra API pura, 10-20k no se amortiza en meses. 50M input + 10M output son ~$27/mes en DeepSeek. Aun a 10x eso, son años.
- Contra un incidente, se paga en un día: breach de credenciales bancarias, violación de cláusula contractual "no third-country processing", o exposición de PII fiscal. Para bancos/gobierno, el costo no es el token, es la multa + pérdida de contrato.
- 15k sobre 150k es ~10% del bruto anual, ~1.2 meses. Pagable como prima de seguro + lab de carrera (vLLM, TP=2, RoCE, cuantización). No lo vendas como ahorro.

Decisión: si la data es realmente bancos + passwords + DNI/CUIT, comprá localidad y operala como arriba. Si es "preferiría que no entrenen con mi código", empezá con tiering y un solo nodo o Mac Studio 512GB antes de clavar 2x Spark.

## 6. Límites conocidos (2026-11)

- Precios volátiles por DRAM: MSRP $3,999 -> $4,699, versión 64GB a $4,999 que solo aguanta ~100B params. Verificar checkout antes de comprar.
- Single-Spark V4.1-Flash = experimento (122GB en 128GB deja <6GB para sistema/cache). 2x Spark = lab funcional, no HA.
- Software temprano: SGLang en preview container, llama.cpp merge #31086 del 25-oct, SGLang/vLLM invierten defaults de thinking (off vs effort 50). Fijar `reasoning_effort` explícito.
- Engram necesita ~183 GiB pinned host si va a RAM. Sin eso, SSD rápido local obligatorio.

## 7. Próximo paso

Definir clases: ROJO (nunca sale: passwords, DNI, CBU, CUIT + nombre), AMARILLO (sale anonimizado a local chico), VERDE (puede ir a API). Sin esa tabla, el fierro no sirve.

Refs: HF `deepseek-ai/DeepSeek-V4.1-Flash`, `DeepSeek-V4.1-Flash-1017`, vdf.ai local guide 2026-11-04, tokios 2x Spark guide, twinspark repo, dev.to 2x Spark 1017 recipe, NVIDIA DGX Spark specs (GB10, 128GB unified, 1 PFLOPS FP4, ConnectX-7).
