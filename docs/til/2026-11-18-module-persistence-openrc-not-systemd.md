# En Artix con OpenRC la persistencia de módulos vive en `/etc/conf.d/modules`; `/etc/modules-load.d` no lo lee nadie

Host: `athanor-node-01` (Artix Linux, OpenRC, kernel `7.1.9-artix1-2`). Aprendido corrigiendo el paso de persistencia de `ntsync` en `docs/guides/ps1-dry-run.md` (PR #643).

## Context

`/dev/ntsync` es prerrequisito de Proton/DXVK en este host y el módulo ya estaba compilado
(`ntsync.ko.zst`). Se cargó a mano con `modprobe ntsync` y funcionó; faltaba que sobreviviera un
reboot. El patrón que se copió, el habitual de Arch/systemd, fue:

```bash
echo ntsync | sudo tee /etc/modules-load.d/ntsync.conf
```

`modules-load.d` es un mecanismo de **systemd** (`systemd-modules-load.service`). Este host no
corre systemd: `pacman -Qq | grep -cx systemd` → `0`, no existe la unit, y `/etc/modules-load.d/`
no existe como directorio.

## Surprise

El comando falla en el acto, y esa es la parte buena:

```
tee: /etc/modules-load.d/ntsync.conf: No such file or directory
```

La parte peligrosa es el "arreglo" obvio. Con `mkdir -p /etc/modules-load.d` el archivo se escribe
sin error y **nadie lo lee nunca**: el módulo no vuelve tras el reboot, no hay síntoma, y la carga
manual previa (`modprobe ntsync` sí funcionó) deja la sensación de que el paso quedó resuelto. Es
una dependencia invisible, el mismo modo de falla que un cron que escribe estado que ningún scrape
consume.

El canal real es OpenRC, y ya estaba ahí desde antes:

```
$ rg -n '^modules=' /etc/conf.d/modules
modules="overlay br_netfilter iscsi_tcp usbhid wireguard nfs"
$ rc-update show | grep -w modules
                modules | boot
```

Ese `usbhid` de la lista es la prueba de que el canal funciona y de que el precedente estaba mal:
`docs/til/2026-06-24-hardware-mouse-connectivity-udev-issue.md` documentó `usbhid` por
`modules-load.d`, archivo que en este host nunca existió. La remediación de aquel incidente
funcionó por otro motivo.

## Next time

Se agrega el módulo a la lista existente, sin duplicar en una segunda corrida:

```bash
grep -qw ntsync /etc/conf.d/modules || sudo sed -i 's/^modules="\(.*\)"$/modules="\1 ntsync"/' /etc/conf.d/modules
rg -n '^modules=' /etc/conf.d/modules
```

- **La prueba es el próximo reboot**, no el servicio: `test -e /dev/ntsync` después de reiniciar.
  `rc-service modules restart` recarga todo lo listado y no demuestra persistencia — el mismo error
  de método que verificar una env con `printenv` en un contenedor nacido antes del cambio.
- **Antes de documentar el escritor, verificá el lector.** Un archivo de configuración que nadie
  consume no configura nada. La distro decide el canal; copiar un snippet de Arch a Artix es
  exactamente donde se pierde esa diferencia.
