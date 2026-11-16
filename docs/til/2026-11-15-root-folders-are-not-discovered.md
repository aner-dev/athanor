---
tags: [arr, radarr, storage]
---

# Radarr no descubre root folders (y crear el directorio no alcanza)

## Contexto

El init container del envelope crea `/data/media/movies` en el claim, igual que hace qBittorrent con
`torrents/*`. El pod arrancó sano, la carpeta existía, permisos `568:568` correctos… y Radarr no tenía
dónde importar: `GET /api/v3/rootfolder` devolvía `[]`.

Un **root folder** no es un directorio que el manager encuentre: es una declaración que el manager
guarda. Mientras no se la digan (por API o por UI), la biblioteca no existe para él, Manual Import no
ofrece destino y no hay nada que reconciliar.

## Por qué importa

El molde del init container hace creer que el estado del filesystem **es** el estado de la app. Para
*configuración* no lo es: el filesystem es condición necesaria, no suficiente. Es la misma familia de
error que asumir que porque la key está en una env, la app ya la acepta.

## Qué queda

- Todo directorio que el manager deba conocer va **también** en la configuración declarada. En Radarr
  vive como `rootFolder` en `apps/media/radarr/profiles/hd-bluray-web.spec.json` y lo reconcilia
  `mise run radarr:profiles`, idempotente.
- La verificación no es `ls` en el pod: es `GET /api/v3/rootfolder` devolviendo el path con
  `accessible: true`.
- Y debe estar dentro del mount único `/data`: si el path cae en otro filesystem, el import deja de
  ser hardlink.
