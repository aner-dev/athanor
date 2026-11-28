# Physical credentials — papel, offline, air-gapped

> **Qué es esto:** el registro de QUÉ credenciales viven en papel/offline, con QUÉ
> formato y DÓNDE se guardan. **Nunca contiene valores.** Un valor en este archivo,
> en git, en el chat o en un password manager sincronizado rompe el air-gap por
> definición. La lista de clases de backup vive en
> `docs/conventions/backup-classes.md` (B9); el transporte cifrado en
> `docs/conventions/cloud-storage-transport.md` (T13/T14); la ceremonia del espejo
> en `docs/guides/offsite-crypt-ceremony.md`.

## 1. Qué cuenta como physical credential

Todo secreto cuya pérdida vuelve un backup ilegible o un fondo irrecuperable,
**y que no puede reconstruirse desde el cluster**:

| # | Credencial | Clase | Origen | Para qué sirve sin cluster |
|---|-----------|-------|--------|---------------------------|
| P1 | rclone-crypt passphrase del espejo offsite (`athanor-backups` → B2) | C4 | diescreada offline por el owner (diceware 6+ palabras) | descifrar cualquier objeto del bucket sin OpenBao |
| P2 | Ente master + recovery key (fotos C2 en ente.io) | C4 | app de Ente al crear la cuenta | abrir el silo hosted en un dispositivo fresco (B9) |
| P3 | Vaultwarden master password + 2FA recovery | C4 | owner | abrir la bóveda sin Authelia ni cluster |
| P4 | OpenBao unseal / recovery shares (si aplica) | C4 | ceremonia de init | desellar OpenBao en fierro nuevo |
| P5 | SOPS/age identity (host-plane) | C4 | `age-keygen` offline | descifrar manifiestos sin el host |
| P6 | GPG master + subkeys de firma de commits | C4 | owner | seguir firmando si se pierde la workstation |
| P7 | Seeds / passphrases de criptomonedas (BIP-39 + passphrase 25ª si aplica) | C4* | wallets | recuperar fondos sin ningún dispositivo |
| P8 | Recovery codes sueltos (Proton, GitHub, Forgejo break-glass) | C4 | cada servicio | entrar cuando el 2FA primario murió |

\* P7 no es backup del homelab en sentido estricto, pero comparte custodia y
formato: si vive en papel, vive acá registrado (nunca el valor).

## 2. Formato físico (igual para todas)

- **Medio:** papel (bolígrafo, no impresora con memoria) o placa metálica para
  P7. Nada de fotos del papel, nada de "copia en el Drive por las dudas".
- **Rotulado de cada hoja:** nombre (`P1`–`P8`), fecha de creación,
  `ath-anor` + qué abre. Sin rotular, un papel es basura en una emergencia.
- **Dos copias, dos ubicaciones físicas distintas** (casa + fuera de casa).
  Una sola copia es un single point of failure con tinta.
- **KeePassXC ≠ air-gap.** El manager vive en dispositivos del mismo dominio
  de falla que el cluster. Puede *duplicar* una P-credencial para uso diario,
  jamás ser su *única* copia: la copia que cuenta es la que sobrevive a todos
  los discos muertos a la vez.
- **Rotación:** si una P-credencial se expone (foto, chat, manager sincronizado
  comprometido), se rota el secreto **y** se reemplaza el papel. Tacharlo no
  alcanza: el papel viejo se destruye (fuego/triturado).

## 3. Reglas de custodia

1. **Nadie dicta una P-credencial en voz alta a un agente, ni la pega en el
   chat.** El ingreso a herramientas (`obscure`, `age-keygen`) es por stdin del
   owner, nunca por transcript (T10).
2. **B9 es la prueba:** cada P-credencial con rol offsite (P1, P2) se prueba
   abriendo **un objeto real en un dispositivo fresco**, con owner + fecha
   registrados. Sin drill, la copia es fe declarada.
3. **Inventario anual:** una vez al año se verifica que cada papel existe, se
   lee y sigue abriendo lo que dice abrir. El recordatorio vive en el calendario
   del owner, no en el cluster (el cluster no puede recordarte lo que lo
   reemplaza).
4. **Herencia:** alguien más tiene que poder encontrar y entender los papeles
   sin vos. Nombre del sobre, instrucciones de una página, sin jerga.

## 4. Qué NO va en papel

- Tokens rotables y scoped (B2 keys con/sin delete, app passwords, API tokens):
  viven en OpenBao + contrato, se revocan y re-emiten. Solo se vuelven P4-style
  si su pérdida es irreversible.
- Contraseñas de servicios con "forgot password" funcional y 2FA vivo: el email
  + el 2FA son la recuperación, no el papel (pero los *recovery codes* sí: P8).
