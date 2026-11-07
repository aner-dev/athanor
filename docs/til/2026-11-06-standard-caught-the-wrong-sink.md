# El estándar atajó un diseño roto (y salió con tres huecos)

## Contexto

2026-11-06, cierre del incidente del Gateway. El guard que repone la marca de
`CILIUM_PRE_mangle` necesitaba avisar cuando repara, y para eso había que elegir
un sink de alertas. La propuesta que escribí fue:

```sh
doas sh -c "printf 'NTFY_URL=%s\n' 'https://ntfy.athanor.local/<topic>' > /etc/cilium-pre-mangle-guard.env"
```

El humano pidió leer `docs/conventions/watcher-scripts.md` antes de pegar. La
sección *Alert-path independence* dice, con esas palabras, que un watcher de
caída del gateway que alerta a través del gateway está roto por diseño, y que la
salud del cluster va a un sink **externo** (`ntfy.sh` con topic inescrutable),
nunca al ntfy in-cluster detrás del Gateway.

O sea: el estándar atajó exactamente el error que yo estaba por cometer, y lo
atajó con una regla escrita meses antes, no con criterio fresco. El incidente que
motivaba la alerta era una caída del Gateway: el aviso habría viajado por el
camino caído.

## La sorpresa

Un estándar que ataja un error no siempre está completo: hay que distinguir
"previno" de "cubre". Tres cosas que el estándar no decía y que este mismo día
mordieron, todas del mismo tipo — **un aviso que no sale y nadie lo nota**:

1. **El entorno no sobrevive la escalada.** La regla 4 dice que el topic es
   runtime config "crontab environment". Para un job que cruza `doas`/`sudo` eso
   es falso: la escalada resetea el entorno, la variable no llega y el script cae
   en la rama "endpoint faltante" — que convierte la alerta en una línea de log.
   Justo el fallo que la regla 4 existe para impedir.
2. **La entrada de cron se pega, y se parte.** La línea que había que instalar
   medía 128 caracteres. En el host hay evidencia real: la primera línea de
   `~/.local/state/cilium-49297.log` es `crontab: invalid option -- '-'`, el
   resto de una línea partida al pegarla. Ese watcher viene saliendo con código 2
   sin avisar.
3. **La verificación filtra lo que verifica.** ntfy responde al publish con un
   JSON que **incluye el nombre del topic**. El comando de prueba imprime la
   respuesta, así que la capacidad termina en el scrollback y en el historial de
   la shell. Es la misma clase de error que leer un `Secret` con
   `-o jsonpath='{.data}'`: el instrumento se lleva el dato.

## Qué hacer la próxima vez

1. Antes de elegir sink, escribí la frase de una línea: *¿este aviso llega si el
   dominio que vigila está caído?* Si la respuesta depende del propio dominio, el
   sink está mal.
2. Si el job escala privilegios, el endpoint va en un archivo que el proceso abre
   como root, nunca en el entorno de cron.
3. La entrada de cron es un archivo versionado que se instala con un comando
   corto, no una línea pegada. Y sin sufijo con punto en `/etc/cron.d`: cronie
   ignora esos nombres.
4. Para verificar, imprimí la forma y no el valor (`-o /dev/null -w '%{http_code}'`).
5. Si tu watcher alguna vez escribió `ERROR: NTFY_URL is required`, no está
   "esperando configuración": está caído desde ese día, y su silencio no es salud.

Los tres huecos quedaron cubiertos en `docs/conventions/watcher-scripts.md`
(2026-11-06) para que el próximo que diseñe un aviso los lea antes, no después.
