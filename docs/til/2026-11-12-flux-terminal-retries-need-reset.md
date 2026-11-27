# Un install fallido de Flux no se perdona solo: `--reset`

## Contexto

2026-11-12, post-merge de #397. El pod de qui nació en
`CreateContainerConfigError: secret "qui-secrets" not found` porque
`bao:converge` no había escrito el payload (un `preserve` ajeno frenaba todo
el converge — otro TIL). El install de Helm esperó 5 minutos a un readiness
que nunca llegó y marcó el release `failed`. Cuando el Secret apareció
(force-sync del ExternalSecret) y el pod pasó a 1/1, el HelmRelease seguía
rojo: `RetriesExceeded: Failed to install after 1 attempt(s)`, y el
helm-controller lo remataba con `terminal error: exceeded maximum retries:
cannot remediate failed release`. Flux no lo iba a reintentar jamás por su
cuenta: el presupuesto de remediación estaba agotado y el error es terminal
por diseño.

## La sorpresa

El workload estaba sano (endpoints ready, 200 directo al pod) pero el plano
declarativo lo daba por muerto — y tenía razón desde su punto de vista: nadie
le dijo que el presupuesto se renueva. El desbloqueo es un flag, no un fix:

```sh
flux reconcile hr qui -n qbittorrent --reset   # resetea el contador de fallos
# => applied revision 5.3.0+0e13b1456564 ... UpgradeSucceeded v2
```

`--reset` no reinstala a ciegas: habilita a Flux a volver a intentar la
remediación, que con la causa ya resuelta converge sola. El orden importa:
primero la causa (el Secret), después el contador. Al revés es quemar el
presupuesto de nuevo.

## Qué hacer la próxima vez

1. `CreateContainerConfigError` + `RetriesExceeded` + `exceeded maximum
   retries` = cadena completa: causa (secret), efecto (install), lock
   (terminal). Atacar el lock sin la causa no sirve.
2. `flux reconcile hr <name> -n <ns> --reset` es el unstick canónico del lock
   terminal. `--force` es otra cosa (fuerza install/upgrade); acá no hacía
   falta.
3. El force-sync del ExternalSecret
   (`kubectl annotate externalsecret <es> force-sync=$(date +%s) --overwrite`)
   adelanta el re-fetch sin esperar el `refreshInterval` (1h en qui).
4. Si el pod ya está 1/1 pero el release sigue `failed`, no tocar el workload:
   el problema es el record en el storage de Helm, no los objetos vivos.
