# Wave-3: proveedores UE / "cifrados" para pierna offsite (verificado 2026-11-28)

> Síntesis de 4 scouts paralelos con fuentes primarias (sitio oficial + rclone.org
> + repo rclone). Precios y ofertas verificados el **2026-11-28** (sábado
> post-Black-Friday, pre-Cyber-Monday 30-11). Incertidumbres marcadas con ⚠️.
> Contexto normativo: `docs/conventions/backup-classes.md` (B1–B12, C1–C7),
> `docs/conventions/cloud-storage-transport.md` (T3/T5/T10), matriz de
> protocolos `docs/research/cloud-provider-protocol-matrix.md`.

## Veredicto primero

| Provider | rclone | T3 (key sin delete) | €/100GB/año | Veredicto |
|---|---|---|---|---|
| **pCloud** (CH, EU opcional) | ✅ Tier 1 | ❌ FAIL (OAuth sin scopes, tokens perpetuos, sin object lock) | ~$5 (anual 2TB) / $32 único (lifetime BF) | Transporte válido, **falla T3** → solo con segunda pierna append-only real |
| **Icedrive** (Gibraltar, 3 empleados) | ❌ sin backend; WebDAV apagado 2026-04-15 | ❌ por ausencia | $1.08 año-1 / $5.39 renov (2TB) | **Rechazado**: no hay camino programático |
| **Proton Drive** (CH) | ⚠️ Tier 4 experimental, endpoints a retirar en 6–12 m | ❌ (credencial = password de cuenta) | €23.94 | **No como pierna C1/C4/C5**; "ya uso Mail" ≠ razón (host comprometido borra la copia) |
| **Tresorit** (CH, Swiss Post) | ⚠️ solo vía puente S3 self-hosted (Docker+Postgres) | ❌ (usuario con delete, sin versiones vía API) | €8.64 (mínimo con API: €345.60/año) | **No**: caro, stateful extra, sigue sin T3 |
| **Internxt Drive** (ES) | ⚠️ Ultimate-only, sin hashes ni ModTime | ❌ | ~€12 | **No sirve** (E2E documentado como roto por su propia auditoría Securitum 2022) |
| **Internxt S3** | ✅ S3+IAM, Object Lock mencionado | ❓ sin verificar (requiere signup) | ~€8.4 | Única puerta abierta; 4º backend (T9). Sin prueba, no pasa |
| **Koofr** (SI, datos DE, 13 años, employee-owned) | ✅ Tier 2, app password, cron OK | ❌ (app password = cuenta completa) | **€24** (L 100GB); 250GB €21.60 con BF2026 | **Única pierna viable hoy como transporte**; falla T3 igual que todos |
| **TotalDrive** (UK, marca de TotalAV) | ❌ ninguno (sin API/WebDAV/S3) | n/a | $99/año, capacidad opaca | **Descartado**: funnel de afiliados, sin transporte |

**Conclusión estructural:** NINGUNO pasa T3. La key con scope sin-delete sigue siendo
privilegio exclusivo de B2 (`b2_create_key` sin `deleteFiles`), R2/S3 con policy
negada y Hetzner con policy por-acción. Por eso el orden correcto no cambia:
**B2 como pierna offsite (C1+C4+C5, un bucket), Ente hosted como C2, y el resto
es transporte sin T3 o descarte.**

## Precios B2 verificados hoy (primaria: backblaze.com/cloud-storage/pricing)

- **$6.95/TB/mes**, primeros 10 GB gratis, egress gratis 3× storage (exceso $0.01/GB),
  transacciones clase A/B/C gratis. **Sin suscripción: on-demand puro, pay-as-you-go.**
- Nuestro caso ~90 GB (N=7): **≈$0.61/mes ≈ $7.30/año**; restore completo = $0 (dentro de 3×).
- ⚠️ "sin mínimo de factura" inferido de la pricing page (el help center da 403 al fetch).

## Black Friday / Cyber Monday 2026 (estado hoy 28-11)

| Provider | Oferta | Vence | Verificada |
|---|---|---|---|
| pCloud lifetime (500GB $159, 2TB $379, 10TB $1099) | ✅ activa | **hoy 28-11 último día** (blog oficial) | ⚠️ parcial (página JS; precios vía prensa) |
| Icedrive (Pro 2TB $21.58 año-1, lifetime 1TB $299) | ✅ activa | 5-12-2026 | ✅ página oficial |
| Internxt lifetime (1TB €190 / 2TB €290 / 5TB €390) | ✅ activa | 3-12-2026 | ⚠️ sus propias páginas discrepan (€435 vs €190) |
| Koofr **BF2026 −55%** (250GB–5TB; excluye plan 100GB) | ✅ activa | **30-11** | ✅ oficial |
| Tresorit CYBERSALE2026 (hasta 60% personal) | ✅ activa | 6-12-2026 | ⚠️ precios vía terceros |
| Proton (Unlimited 50% $77.88; Drive Plus 60% €23.88) | ✅ activa | **30-11** | ✅ oficial |
| Hetzner | ❌ sin oferta | — | ✅ negativo |
| **Hetzner 100 GB: €78/año** (mínimo €6.49/mes por bucket) vs **B2 ≈ $7.30/año** → fallback UE cuesta ~10×; su ventaja es residencia, no precio. |

**Cyber Monday 30-11:** ninguna oferta CM distinta anunciada; Koofr y Proton cierran
el 30-11 con las mismas condiciones. No hay razón para esperar al lunes salvo
esos dos cierres.

## Notas que cambian decisiones previas

1. **pCloud Crypto (add-on $150 lifetime) es inútil con rclone**: solo Crypto Folder,
   issue rclone#4053 abierto desde 2020. Nuestro cifrado es rclone-crypt; no comprar.
2. **Proton metadata (respuesta a la preocupación "semi-google"):** contenido E2E real
   (clientes open source, pentests Securitum 2021/22 de app, no de diseño cripto);
   lo que junta: IP temporal (permanente por orden/abuso), billing vía Chargebee,
   Zendesk/HubSpot, analytics de apps, atribución web con visitorId. **Sin reporte
   fundado de perfilado publicitario cruzado** — la crítica de youtubers mezcla
   ecosistema con surveillance sin evidencia de ads-tracking. El problema para
   nosotros no es privacy sino **capacidad**: backend rclone en vía muerta anunciada.
3. **Koofr operativo:** sin recurring billing (renovación manual anual; no renovar →
   vuelta a 10 GB y borrado over-quota a 30 días: riesgo de RPO a calendarizar).
   E2E real solo vía Vault (open source, incluido en free) o nuestro rclone-crypt.
4. **Internxt S3 (€7/TB/mes, IAM, Object Lock en el asistente)** es la única hipótesis
   T3 sin probar de todo el shelf. Requiere signup + prueba de key scoped + denied
   delete. Si jurisdicción UE endurece, es el primer experimento, no Hetzner.
