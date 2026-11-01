# T6 — Alternativas a LinkedIn + ROI freelance-vs-fixed + geo (deep-research)

**Date:** 2026-10-31. **Status:** done (web + postings reales; 1 gap declarado).
**ODD:** `odd/tasks/professional-infra.md` T6 (S9, S10). **No re-debatir sin
evidencia nueva.** Hipótesis salarial L3 (~35k LATAM vs ~60k EU-remoto):
**corregida abajo con evidencia** (35k = techo de banda LATAM; 60k EU-remoto
junior sin experiencia = sin respaldo).

## 1. Alternativas a LinkedIn (vs candidate-side Voyager T4)

| Tablero | Veredicto | Evidencia primaria |
|---|---|---|
| **GetOnBoard** | MEJOR FIT (confirma prior) | Postings reales junior-remoto: I2B DevOps Jr LATAM-remoto; BC Tecnología SRE/DevOps Jr remoto **$1.800–2.200 USD/mes + 1.452 aplicaciones**; Transvip Jr híbrido $1.500–1.800. `getonbrd.com`, `getonbrd.world/jobs-DevOps+Practices` |
| **Torre.ai** | NICHO, lane 3 (confirma prior) | Matching IA 112 factores + staffing/payroll/compliance (`torre.ai/faqs`, `/tech`, `/reach`, `/staffing`). Gratis y abierto, pero volumen infra-junior bajo; Emma/Reach orientado a empresas |
| **Wellfound** | lane 2 (startup, anglo) | Sin medición esta ronda — prior sin re-verificar |
| **Workana / Upwork** | lane 2 freelance (ver fees) | Upwork freelancer **0–15% por contrato** (`support.upwork.com`, fee fijado al aceptar); Workana cliente 4,5% + freelancer escalonada **hasta 5%** (`help.workana.com`) |
| **Malt** | EU/vetted (prior) | Sin medición esta ronda |
| **Otta→WTTJ** | prior confianza media | Absorción no re-verificada esta ronda; endurecer con passages si se usa |
| **VC portfolio boards (Getro)** | DESCUBRIMIENTO complementario (addendum 2026-11-01, no reemplaza LinkedIn) | Misma vacante ID `78894674` en Viola + Khosla + Homebrew; portal Lever directo confirma legitimidad (ver §4) |
| **Remotas agregadoras** (remoterocketship, remoshift, youhired, talentocasa) | Fuente de bandas, no canal principal | Bandas EU junior: España €23k/año; Polonia/Italia **remote-within-country** (no contratan AR) |

`getonbrd.com/how-it-works` seguía sin verificarse (404 al momento del scout);
usar postings directos, no la página de proceso.

## 2. ROI: fixed primero, freelance lane 2 (L3 confirmado con números)

- **Fixed junior LATAM-remoto:** $1.500–2.500/mes realista de entrada
  ($18–30k/año; techo banda junior $3.500/mes ≈ $42k). Pero **1.452 aplicantes
  por posting** (BC): la competencia es el costo, no el fee.
- **Freelance sin historial:** compites por precio contra seniors + fees
  (Upwork hasta 15%, Workana ~5% + 4,5% cliente). Sin reviews, el ROI/hora es
  peor que un fixed junior. Lane 2 = paquetes chicos scropeados
  ("despliego X en k8s con CI verde por $Y"), nunca hora-competida.
- **Conclusión:** fixed primero se sostiene; freelance solo con deliverables
  cerrados y reviews como objetivo, no ingreso.

## 3. Geo: LATAM-remoto primero; hipótesis L3 corregida

- **Hecho:** postings que aceptan LATAM-remoto existen y pagan $18–30k entry
  (GetOnBoard). Inglés requerido a veces ("Requires applying in English").
- **Hecho:** EU junior "remoto" es casi siempre **in-country** (Polonia,
  Italia) o híbrido con presencia (Francia 80% remoto + 20% París). El único
  EU-remoto real (Lituania 2.250–3.300€ ≈ $29–43k) pide **1 año exp + inglés
  C2** — fuera de alcance hoy.
- **Corrección hipótesis:** 60k EU-remoto junior-0-exp no aparece en ningún
  posting; España junior €23k ≈ $25k. La brecha realista entry es
  **$22–35k LATAM vs $25–43k EU (con exp + C2)**, no 35 vs 60.
- **Gap declarado:** USA-remoto sin evidencia esta ronda (sin postings
  medidos). El post de Australia ("0–1 yoe k8s, desired home lab") es
  **anécdota single-post**, no mercado: motiva, no decide.
- **Decisión:** geo sigue ABIERTO pero ordenado — LATAM-remoto (lane 1),
  USA-remoto (medir), EU-remoto-vía-EOR/contractor (requiere inglés C1+ y
  primer fixed como prueba). Revisar cuando haya 20+ applys con tasa respuesta.

## 4. VC portfolio boards como capa discovery (addendum 2026-11-01)

**Hallazgo:** los boards de portafolio VC sobre Getro agregan vacantes de un solo
marketplace con IDs compartidos — la misma vacante aparece en varios VCs a la vez.
Verificado con una vacante real (misma ID `78894674` en los 3 boards + portal Lever
directo del empleador, JD completo abierto al momento de verificar):

- `careers.viola-group.com` (Viola Group, IL) — ej. TrueML/TrueAccord Jr DevOps.
- `jobs.khoslaventures.com` (Khosla Ventures) — misma vacante, misma banda.
- `careers.homebrew.co` (Homebrew) — misma vacante (confirma red Getro).
- Fuente directa: `jobs.lever.co/trueml` (portal del empleador).

**Target concreto lane-1 (fixed primero):** TrueML Products **DevOps Engineer I**
(listado como TrueAccord en los boards — rebrand, misma empresa). Remoto AR/MX,
full-time, **USD 38–48k/año** (banda explícita). Requisitos: 1–2 años DevOps/SRE/SWE
**o equivalent practical experience**, Terraform + AWS, GitHub Actions, ArgoCD,
K8s/EKS, Python/Go/Bash. El homelab ES el "equivalent practical experience"
(framing T9/apply-pack, sin inflar). Posteado may-2026 — **re-verificar vivo antes
del apply-pack** (el Senior de la misma empresa en Khosla ya figura cerrado).

**Nota ROI/comp:** los boards VC suelen publicar banda explícita (este caso:
38–48k), así que son más señal que LinkedIn para research de comp. Pero es
**1 datapoint por encima del techo T6** ($18–30k entry, techo $42k) — fintech US
contratando AR-remoto, no nueva banda de mercado. No mueve la conclusión
fixed-primero; la refuerza (hay fixed AR-remoto a 38k+ si el matching es exacto).

**Boundary:** discovery read-only, sin scraping automation, sin dependencias nuevas.
Si la empresa usa LinkedIn, el apply va por el flujo assisted T5; si es portal
(Lever), el humano submitea igual (mismo STOP).

## Hechos vs supuestos (cierre)

- Hechos: bandas GetOnBoard, fees Upwork/Workana, Lituania C2+1año, in-country
  EU, 1.452 apps/posting, Torre gratis-nicho.
- Supuestos (no hechos): USA-remoto accesible, 60k EU-remoto entry, "mi inglés
  B1/B2 alcanza para EU" (un C2 pedido sugiere que no para todo), Otta→WTTJ,
  Malt como canal.

## Checks T6

- [x] Doc con fuentes primarias (URLs arriba, responseIds de búsqueda en log).
- [x] Supuestos vs hechos separados (§ cierre).
- [x] Hipótesis salarial L3 corregida con evidencia (no re-debate, refinamiento).
