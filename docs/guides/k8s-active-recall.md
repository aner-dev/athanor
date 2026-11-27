# Active recall — mecánica de Kubernetes que se pregunta de verdad

Documento de estudio, no de operación. Cada tarjeta es una pregunta con respuesta
verificable, no un resumen. Fallar una tarjeta es información: anotá la fecha y volvé
en el intervalo corto.

## Cómo se usa

1. Tapá la respuesta. Contestá **en voz alta**, sin mirar, con tus palabras.
2. Recién después leé la respuesta. Si no coincidió en lo esencial, la tarjeta cuenta
   como fallada, aunque hayas acertado la mitad.
3. Intervalos (spaced repetition simple): fallada → **1 día**; acertada → **3 días**;
   acertada otra vez → **7 días**; otra → **21 días**; otra → **60 días**.
4. Una pasada por sesión, máximo 12 tarjetas. El objetivo es recuperación, no lectura.
5. Cuando una tarjeta se responde bien tres veces seguidas sin dudar, se puede retirar
   del mazo activo (queda archivada al final).

## A. Deployment strategies

**A1. `RollingUpdate` vs `Recreate`: ¿cuál es la diferencia de ORDEN?**
Rolling: crea pods nuevos, espera a que estén `Ready`, **y recién ahí** termina los
viejos, en tandas acotadas por `maxSurge`/`maxUnavailable`. Recreate: termina **todos**
los pods viejos primero y después crea los nuevos. En Recreate el solapamiento es cero
por construcción.

**A2. ¿`RollingUpdate` termina pods viejos?**
Sí. Termina pods viejos siempre — lo que cambia es **cuándo**: después de que el nuevo
pod esté `Ready`. `kubectl rollout restart` no crea una estrategia nueva: cambia el
template (anotación con el hash del ReplicaSet) y dispara exactamente la misma
mecánica.

**A3. Con `replicas: 1`, ¿qué hace falta para tener cero downtime en un rollout?**
`maxSurge: 1` y `maxUnavailable: 0`: se levanta un pod extra, y el viejo sólo se
termina cuando el nuevo pasa readiness. Si `maxUnavailable` fuera 1 (o el default
25% redondeado a 1), el viejo se mata antes de que el nuevo esté listo → hay ventana
de caída.

**A4. ¿Quién decide que un pod nuevo está «bueno»?**
La **readiness probe**. Sin readiness probe, un pod se considera `Ready` en cuanto sus
containers arrancan: eso es precisamente cómo se despliega una versión que arranca y
todavía no puede servir. Startup probe protege el arranque lento (no lo confundas: no
gatea el tráfico de la misma forma); liveness reinicia un proceso colgado.

**A5. ¿Kubernetes hace rollback automático de un Deployment que no progresa?**
**No.** `progressDeadlineSeconds` sólo marca la condición `Progressing=False`
(`ProgressDeadlineExceeded`) y deja de reintentar. El Deployment queda en ese estado
para siempre. El rollback automático lo hace otra capa: en este repo,
`HelmRelease.spec.upgrade.remediation` del helm-controller de Flux.

**A6. Un pod con `RollingUpdate` queda en `Init:CrashLoopBackOff`. ¿Se cae el
servicio?**
No necesariamente: si hay pods viejos `Ready`, siguen sirviendo y el rollout queda
trabado. El síntoma es «el release no avanza», no una caída. Con `Recreate`, el mismo
error es caída total, porque los viejos ya murieron.

**A7. ¿Por qué un workload stateful elige `Recreate`?**
Porque sólo un proceso puede ser dueño del estado a la vez (datadir, colas, archivos de
config). Dos procesos concurrentes sobre el mismo estado ⇒ corrupción o split-brain, que
es peor que una ventana de indisponibilidad: no se detecta rápido y no se deshace.

## B. Volúmenes y estado

**B1. ¿`ReadWriteOnce` significa «un pod»?**
No. Significa «un **nodo**». En un clúster de un nodo, dos pods del mismo nodo pueden
montar el mismo PVC RWO. El clásico `Multi-Attach error for volume … is already used by
pod` aparece cuando el segundo pod está en **otro** nodo.

**B2. Consecuencia directa de B1 en este homelab.**
Que `RollingUpdate` sobre un PVC RWO de un nodo **va a funcionar**: los dos pods montan,
los dos escriben, y el problema deja de ser de disponibilidad para volverse de
integridad de datos. Por eso el flag de estrategia no es el lugar donde se arregla esto.

## C. Ciclo de vida del pod

**C1. Un init container falla. ¿Qué estado ves y qué implica?**
`Init:CrashLoopBackOff`, según el `restartPolicy` del pod (siempre `Always` en un
Deployment). El pod **nunca** llega a `Ready`: los containers principales no arrancan
hasta que los init terminan con éxito. Con `Recreate`, eso significa servicio caído.

**C2. ¿Ayuda `terminationGracePeriodSeconds` o un `preStop` acá?**
No. Esos protegen el **apagado ordenado** de un proceso que ya está sirviendo. El
problema fue el **encendido**: el pod nuevo nunca llegó a correr el proceso principal.

**C3. `helm upgrade` con timeout vencido: ¿revierte?**
Depende de la config del controlador, no de Helm por sí solo. En Flux:
`spec.upgrade.remediation.strategy: rollback` + `retries`. Sin eso, el release queda
`Stalled`/`Unknown` y espera intervención humana.

## D. Identificadores y errores mentirosos

**D1. Un CLI rechaza un valor de enum con un mensaje que habla de permisos o de estado.
¿Cuál es la primera hipótesis?**
El valor, no el permiso. Un identificador no reconocido (típicamente case-sensitive,
p. ej. `openIdConnect` vs `openidConnect`) deja el objeto a medio construir y la
validación siguiente se queja de otra cosa. En Forgejo 17: `provider` mal escrito
produce `auth source is not activated`.

**D2. ¿Qué prueba `helm template` y qué NO prueba?**
Prueba que el chart renderiza los valores que escribiste. No prueba que el binario
dentro del contenedor los acepte, ni que el flujo funcione con red, DNS, TLS o
políticas. Para un CLI de arranque: se ejecuta. Para un flujo de red: k3d.

## E. Disponibilidad y costo (para responder en una entrevista)

**E1. Presupuesto de error por «nueve».**
99% → 7,2 h/mes. 99,9% → 43,8 min/mes. 99,95% → 21,9 min/mes. 99,99% → 4,3 min/mes.

**E2. Fórmula de costo de un incidente.**
`minutos × personas bloqueadas × costo cargado/minuto + minutos de ingeniería +
créditos de SLA`. Lo que más pesa casi nunca es la duración: es el **blast radius** y
el **MTTD**.

**E3. ¿Qué dos preguntas ordenan cualquier decisión de deployment?**
(1) ¿Qué se rompe si el pod nuevo no arranca? (2) ¿Qué se rompe si el pod viejo y el
nuevo conviven un rato? Ninguna de las dos se contesta mirando el YAML: se contestan
mirando el estado del workload.
