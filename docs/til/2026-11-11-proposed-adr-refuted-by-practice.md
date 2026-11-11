# Un ADR `Proposed` que la práctica contradice es peor que ningún ADR

## Contexto

ADR-080 ("Read-Only Observer Identity for AI Agents") decidió un modelo de ojos sin
manos: un ServiceAccount lector sin subresources, con una denegación estructural de
`pods/exec`, `pods/portforward`, `pods/attach` y `*/proxy`.

Nunca fue vinculante. Su `Status` decía `Proposed`, y `docs/adr/INDEX.md` lo listaba
como "pending acceptance". Nada en el repo estaba obligado a cumplirlo.

Igual así, las skills que el harness usa a diario ya ordenaban exactamente lo contrario:
`headscale-operator` manda todo por `kubectl -n headscale-system exec sts/headscale-sample
-c headscale -- headscale <args>`, y `bao-operator` lee el digest de un consumidor con
`kubectl -n <ns> exec deploy/<app> -- sh -c '...'`. No como excepción, como acceso
canónico: "there is no local `headscale` binary".

## La sorpresa

El repo seguía cumpliendo 080 en el único lugar que nadie mira: la nada. Y no se notaba,
porque un `Proposed` no tiene gate. `scripts/check-adr.sh` valida vocabulario de status,
unicidad de NNN, links bidireccionales e INDEX contra archivo — **no** valida que el
status sea coherente con el código. `Proposed` pasa la verificación estando equivocado,
y encima se lee como autoridad.

El fracaso real no fue 080. Fue que `Proposed` funciona como aparcadero: se escribe una
regla fuerte, el mundo se mueve, y nadie marchita la regla porque nadie falla por no
marchitarla. Un lector nuevo encuentra un ADR que prohíbe `exec` y una skill que lo
ordena, y tiene que adivinar cuál gana. Ese lector no aprende a respetar el ADR set;
aprende a ignorarlo.

El precio de la contradicción también apareció medido: la alternativa al exec read-only
no era seguridad, era relay humano — el agente dicta el comando, el humano lo corre y
pega la salida. Más lento, menos auditable (el comando que produjo el veredicto no queda
escrito en ningún lado), y con un humano copiando output de terminal.

## Qué hacer la próxima vez

- **Cuando escribas un ADR que prohíbe algo que la prática ya necesita, la pregunta no
  es "cuán fuerte suena", es "qué gate lo hace cumplir".** Si la respuesta es "el
  status", no existe.
- **Una denegación estructural es más frágil que un allowlist.** Una clase read-only
  nombrada por lane tiene un dueño (la skill) y un review (cualquiera que la edite). Un
  "nunca bajo ninguna circunstancia" no tiene dueño y por eso nadie lo mantiene.
- **El status es un claim, no una protección.** Al superseder, cambiá archivo + fila del
  INDEX + sección de chains en el mismo commit, y corré `scripts/check-adr.sh`: el script
  valida la forma de la relación, nunca la honestidad del status.
- **Grep de coherencia al escribir doctrina:** si vas a prohibir un verbo, buscá el verbo
  en `.agents/skills/` antes de publicar. Las skills son el runtime real; los ADR son el
  plano. Cuando difieren, el runtime gana y la doctrina muere.
