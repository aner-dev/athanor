# App credential defaults (harness)

Status: Accepted (operational refinement of ADR-088 human-ceremony path).

## Regla

1. **Username default: `admin`.** Toda app que pida un usuario inicial usa `admin`
   salvo que el operador nombre otro. Sin inventar `user`/`test`/nombres por app.
2. **Password default: `openssl rand -hex 16`.** 32 hex chars de garbage, sin
   significado, sin reutilización entre apps.
3. **El agente nunca ve el valor.** Generación directo a archivo 0600 en /tmp
   (`umask 077; openssl rand -hex 16 > /tmp/.<app>-admin-pw`): stdout queda
   vacío, el transcript nunca lleva material. Nada en argv (no `echo $PW`),
   nada en chat, nada en Engram.
4. **Hash sin exponer:** bcrypt via imagen containerizada leyendo de stdin, nunca
   de argv: `podman run --rm -i docker.io/httpd:2.4 htpasswd -nBi admin < /tmp/.<app>-admin-pw > /tmp/<app>-users-htpasswd`.
5. **El operador guarda en KeePassXC a mano.** Lee `/tmp/.<app>-admin-pw` en su
   shell (`cat` local) y lo archiva. Recién entonces avisa y el agente shreddea:
   `shred -u /tmp/.<app>-admin-pw /tmp/<app>-users-htpasswd*`.
6. **Contrato:** `generator: human-ceremony`, `rotationClass: manual`,
   `rotationOwner: operator`. La ceremonia (`contract:ceremony`) mueve el valor
   por stdin-redirect, nunca impreso.

## Por qué no al revés

El humano generando a mano produce `admin123` reutilizado; el agente mostrando el
valor lo filtra al transcript indexado. Generar-a-archivo + KeePassXC-manual
separa: aleatoriedad de máquina, custodia humana.
