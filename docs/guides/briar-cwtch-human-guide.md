# Briar + Cwtch — Guía humana (vs Simplex)

> Estado: research 2026-11-28. Veredicto: **no desplegar en el homelab**. Usalos como **clientes**. Simplex sigue siendo tu relay ya desplegado en `apps/simplex/`.

## Veredicto en 30 segundos

- **SimpleX:** ya lo tenés casi terminado en `apps/simplex/production/` (SMP+XFTP v7.1.0, tailnet-only). Es tu opción general: многоплатформа, grupos, multi-device controlado, relay propio = custodia pero sin mezcla de metadata.
- **Briar:** P2P real, Tor por defecto, anda sin internet (Bluetooth/WiFi directo). Pero **entró en maintenance mode 2026-07-09**: solo fixes esenciales, sin backups, sin multi-device, desktop beta con faltantes. No hay nada que desplegar en k8s. Como mucho, un **Mailbox** en un celu viejo o una PC/RPi siempre prendida, fuera del cluster.
- **Cwtch:** metadata-resistant sobre Tor v3, servidores "untrusted/discardable" que cualquiera puede correr. Cliente para Android/Windows/Linux/macOS, sin iOS. El server existe (Go/Docker `openpriv/cwtch-server`) pero **sin chart Helm, sin federación, sin discovery**, y los mensajes caídos se detectan pero **no se recuperan**. Solo vale la pena si necesitás anonimato del vínculo y tus contactos aceptan camino solo-Tor.

El video de Hated One puntúa **proveedores**, y el 10/10 de Briar/Cwtch es en el eje Tor/detectabilidad. No es "mejor en todo". Fuente local previa: `docs/research/2026-11-27-messaging-privacy-ssot-hated-one.md`.

## Qué instalar (cliente, recomendado)

### Briar
- Android: APK desde https://briarproject.org/download/ (F-Droid/Play según disponibilidad). Es la versión completa: Tor, Bluetooth, WiFi/LAN, RSS vía Tor, mensajes que desaparecen.
- Desktop (Linux/Windows/macOS): https://briarproject.org/download-briar-desktop/ — hoy 0.6.5-beta (2026-02-20). **No tiene** Bluetooth, ni agregar contacto cercano, ni RSS, ni mensajes efímeros. Sirve como segundo cliente, no como reemplazo del celu.
- Agregar contacto: presencial con QR (lo más seguro) o link `briar://` remoto — ojo, **expira en 48 h**. Si no se acepta en ventana, generá otro.
- Limitaciones que tenés que asumir: sin backup, sin multi-device (issue #110 abierto), sin iOS, batería/datos altos por Tor siempre activo, agregar contactos a distancia es friccionado.

### Cwtch
- Descargas: https://docs.cwtch.im/download/ — Android APK directo, Windows installer firmado, Linux tar/deb/APT, macOS DMG. **Sin iOS**. Cada plataforma trae su Tor embebido; en Android corre como foreground service.
- Identidad = dirección onion v3 de 56 caracteres. No hay directorio global de nombres: **verificá la pubkey completa** del contacto, el display name no prueba nada.
- 1:1: ambos online la primera vez (uno hospeda el onion). Grupos: necesitan un Server (ver abajo). Invitación = Group Key + Server elegido.
- Experimental **Hybrid Groups** (1.17.x): usa infra *trusted* donde el host SÍ ve mensajes/metadata. No lo uses para nada sensible; el daemon standalone figura como "upcoming".

## Cuándo SÍ pondrías infra (fuera del homelab)

### Briar Mailbox — solo si necesitás buzón offline para vos
No es un relay para amigos. Es **tu** buffer personal: guarda mensajes cifrados cuando tu celu está offline y los reenvía cuando volvés. Requiere que vos estés online para que se reenvíen los grupales.

- Opción oficial: un Android 4.3+ viejo siempre enchufado y con Tor: https://briarproject.org/download-briar-mailbox/
- Opción host: CLI Linux (sitio dice x86_64; el README documenta build aarch64 del jar) o Docker buildeado de fuente (`briar-mailbox/Dockerfile`: Java 11, `VOLUME /root`). No hay imagen publicada estable que puedas pinnear a ciegas — buildeá vos y pineá el SHA.
- Detalle fino: blobs cifrados en disco, pero **lista de contactos y metadata de mensajes en DB sin cifrar**. No lo pongas en disco ajeno.
- Como es onion service Tor, **no necesitás IP pública ni VPS** por diseño.
- Pareo por QR, un solo dueño. No hace relay entre contactos ni sirve a extraños (non-goals declarados).

**Trigger:** solo si tu celu pasa horas offline y te pierden mensajes. Si no, no lo corras.

### Cwtch Server — solo si vas a hostear un grupo
- Qué es: message board no confiable donde los clientes bajan *todo* y filtran lo que pueden descifrar. Sin registro global, trust por key bundles con TOFU.
- Cómo: Go build o `docker run ... -v /var/lib/cwtch/server01:/var/lib/cwtch --restart always openpriv/cwtch-server` (ver https://hub.docker.com/r/openpriv/cwtch-server, config `serverConfig.json`/encrypted config en pkg.go.dev `cwtch.im/server` v1.7.0). **No hay Helm/k8s upstream.**
- Costos reales: el ancho de banda escala con cantidad de grupos aunque estén idle; uptime/retención los definís vos; **discovery de servidores es problema abierto** (tenés que pasar el bundle por fuera); mensajes dropeados se detectan, no se recuperan.
- Dónde: si algún día lo necesitás, en **host fuera del lab** (Docker en host, no HelmRelease), con su propio ADR/lane. Hoy el trigger no existe: sin demanda de grupo, sin contactos con Cwtch, no lo despliegues.

## Matriz rápida

| Eje | SimpleX (tu relay) | Briar | Cwtch |
|---|---|---|---|
| IDs | Sin IDs, colas unidireccionales por conversación | Nick + pubkey firma, link `briar://`/QR | Onion v3, sin registro global |
| Red | Tu SMP+XFTP tailnet-only, con custodia (ves queue IDs/IPs, guardás ciphertext) | Tor por defecto + mesh offline BT/WiFi | Todo Tor v3, servidores untrusted |
| Offline | Store-and-forward en tu relay | Mailbox propio (un solo dueño) | Server guarda, sin recovery si cae |
| Multi-device | Sí controlado (móvil autoritativo, desktop = controlador LAN); mismo perfil en N devices no | No | Sin evidencia primaria a v1.17.2 |
| Backup | Sí (según tu operatoria) | No (conflicto con forward secrecy) | Revisar por release |
| iOS | Sí | No (improbable) | No |
| Auditorías | Trail of Bits 2022/2024/2026 | Cure53 2017 (FAQ menciona fondeo 2023 sin reporte hallado) | Handbook + changelog 1.17.2 fix DoS |
| Estado 2026 | Activo, v7.1.0 pineado | Maintenance mode 2026-07-09, Android 1.5.24 (2026-10-30), Desktop 0.6.5-beta, Mailbox 1.0.9 (2024-08-07, repo activo) | Activo, UI v1.17.2 (2026-10-02), core v0.32.1 (2026-09-24 pre) |

## Recomendación operativa

1. Terminá Simplex. Es lo único que justifica un workload k8s hoy.
2. Instalá Briar y Cwtch como **clientes** y probalos con 1-2 contactos dispuestos. Sin contactos, no hay ROI que calcular.
3. Recién si aparece el trigger (apagones/mesh → Briar; anonimato del vínculo Tor-only → Cwtch; hospedar grupo → Cwtch Server en host), abrí el ADR/lane correspondiente. No antes.

## Fuentes primarias

- https://briarproject.org/how-it-works/ · https://briarproject.org/manual/ · https://briarproject.org/download-briar-desktop/ · https://briarproject.org/download-briar-mailbox/ · https://briarproject.org/news/2026-maintenance-mode/
- Specs: `BQP/BHP/BRP/BTP/BSP.md` en `briar/briar` (raw master), `Mailbox-Architecture`, `API.md`, `FAQ`, `briar-headless/README.md`, `briar-mailbox/Dockerfile` en code.briarproject.org
- https://cwtch.im/ · https://docs.cwtch.im/download/ · https://docs.cwtch.im/changelog/ · https://docs.cwtch.im/blog/cwtch-1-17/
- https://docs.openprivacy.ca/cwtch-security-handbook/ (`connectivity.html`, `cwtch-overview.html`, `groups.html`, `key_bundles.html`, `risk.html`, `open-questions.html`, `server.html`)
- https://git.openprivacy.ca/cwtch.im/tapir · https://git.openprivacy.ca/cwtch.im/cwtch-ui · Docker `openpriv/cwtch-server`
- https://simplex.chat/docs/simplex.md · https://simplex.chat/docs/server.md · linked-devices
- Local: `apps/simplex/base/`, `apps/kustomization.yaml:41`, `docs/research/2026-11-27-messaging-privacy-ssot-hated-one.md`, `docs/adr/157-friend-onboarding-tailnet-only.md`
