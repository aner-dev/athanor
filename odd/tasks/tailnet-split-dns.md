# Split-DNS para `*.athanor.local` vía tailnet (PLANNING → READY TO EXECUTE)

Status: ready. Decision validada contra código de headscale v0.29.4. Este
documento es la spec que el worker ejecuta; no escribir nada fuera de las
superficies listadas.

## Specs

- **S1** — `dns.nameservers.split` es `map[string][]string` en v0.29.4
  (`hscontrol/types/config.go:160-163`, leído por `viper.GetStringMapStringSlice`
  en `:911`). El key es **`split`**, no `split_domains`.
- **S2** — Con `override_local_dns: false`, los resolvers globales van a
  `FallbackResolvers` y los split a `Routes` (`config.go:1005-1012`): el
  cliente NO sufre secuestro de DNS. Es el modo seguro; NO cambiar a `true`.
- **S3** — Gate vivo: `navidrome.athanor.local` debe resolverse vía Blocky
  (`.242`) desde el celular **fuera de la LAN**; `google.com` debe seguir
  resolviendo por el DNS local del dispositivo.
- **S4** — El host NO debe aceptar DNS (`accept-dns=false` ya aplicado en
  `/etc/resolv.conf` recovery). Repetir el desastre del resolv.conf está
  prohibido.
- **S5** —ROI alto: el usuario va a usar muchos servicios `*.athanor.local`;
  la IP directa es frágil. Sin exposición pública nueva.

## Tasks

| ID | S# | Route | Commit |
| --- | --- | --- | --- |
| T1 | S1,S2 | ADR-146: Split-DNS como policy de tailnet, related ADR-064/026/137; sin superseder | `docs(adr): split DNS for tailnet internal names` |
| T2 | S1,S2 | `apps/headscale/base/headscale-server.yaml`: agregar `dns.nameservers.split.athanor.local = [192.168.100.242]` con comentario de evidencia v0.29.4 | `feat(headscale): split athanor.local to Blocky` |
| T3 | S3,S4 | Skills: `headscale-operator` (shape de split, override=false), `tailscale-enroll` (verificación de DNS en cliente), `docs/conventions/dns-subdomains.md` (split-DNS section), `docs/guides/tailnet-live-state.md` | `docs(tailnet): split DNS operator contract` |
| T4 | S3 | Gates L1-L4 + verificación por efecto desde el celular; TIL si aparece un discriminador nuevo | `test(tailnet): split DNS verification` |

## Fuera de alcance

- VPS, HAProxy, CF Tunnel, exposición pública `.fyi`.
- `accept-dns=true` en el host (S4).
- Cambiar `override_local_dns`.

## Log

- **L1** (2026-11-24): "voy a usar muchisimos servicios *.athanor.local, asi que ROI altisimo! ... abrí ese ODD para Split DNS ... ejecutalo con un subagente directamente".
- **L2** (2026-11-24): validación read-only — `config-example.yaml:350` key `split: {}`; `config.go:160-163` `Nameservers.Split map[string][]string`; `:911` `GetStringMapStringSlice`; `:1005-1012` fallback vs routes con `override_local_dns:false`. Blocky HA vivo en `.242` (TIL 2026-11-28 Quad9 poison).
- **L3** (2026-11-24): ejecución delegada a worker con superficies explícitas; verificación inline por el parent. Worker frenó por ADR-139 ya ocupado (`139-games-leg-retirement.md`); número realocado a **146** (máximo existente 145) antes de reintentar.
