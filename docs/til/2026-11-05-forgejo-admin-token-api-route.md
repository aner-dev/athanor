# La ruta admin de tokens de Forgejo sí deja mintear sin password

## Contexto

La doctrina del repo decía algo tranquilizador y costoso. En
`docs/conventions/forgejo-token-lifecycle.md` quedó escrito que "con solo un
token, el agente no puede mintear", y esa frase era load-bearing: justificaba
pedirle al humano una corrida con password, o meterse al pod de Forgejo con
`kubectl exec` para crear el token desde adentro.

Aceptamos el workaround porque la frase venía de un doc, no de una verificación.
Cada mint costaba un acto humano o una escritura al cluster.

## La sorpresa

La frase es cierta solo para una ruta: `POST /api/v1/users/:name/tokens`, que
exige Basic auth con el PASSWORD del usuario. Un token usado como password ahí
se rechaza por diseño (codeberg.org/forgejo/forgejo/pulls/9070). Pero Forgejo
17.0.1 trae además una familia ADMIN, verificada en el tag `v17.0.1`: el archivo
`routers/api/v1/admin/user_token.go` y su registro en `routers/api/v1/api.go`
exponen `POST|GET /api/v1/admin/users/{username}/tokens` y
`DELETE /api/v1/admin/users/{username}/tokens/{id}`.

Esas rutas se autentican con un PAT de admin y NO piden Basic auth. O sea: un
agente con un PAT admin puede mintear Y borrar un token con scopes acotados sin
password, sin UI y sin tocar el cluster. El wrapper `scripts/host-mint.sh`
reemplazó así los dos caminos caros: el del password y el del `kubectl exec`
dentro del pod.

## Qué hacer la próxima vez

- Cuando la doctrina diga "la API no puede hacer X", rechequeala contra el
  ROUTER de la versión que corremos, no contra el doc. Preguntate qué endpoint
  exacto y con qué modo de auth antes de aceptar un workaround.
- Si el workaround cuesta un acto humano o una escritura al cluster, esa
  pregunta es obligatoria: es el precio el que la vuelve load-bearing.
- Fijá la evidencia al lado de la afirmación: archivo del router, tag
  verificado, y qué auth mode usa cada ruta. Un link al PR que lo explica vale
  más que un párrafo de doctrina.
