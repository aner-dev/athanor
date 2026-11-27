# Salir de las nubes — guía humana, paso a paso

**Fecha de referencia:** 2026-11-26. **Esto lo hacés vos:** cada borrado de acá es humano y
**irreversible**. Ningún script de este repo lo hace, ninguno lo va a hacer, y no hay "deshacer".
El *por qué* técnico y las fuentes están en [cloud-exit-data-export.md](cloud-exit-data-export.md);
esta página es sólo el *qué hacer*.

**Regla de oro:** una cuenta no se borra hasta que su export está abierto y **verificado** en tu disco.
Exportar no es un paso previo, es el paso que hace que el borrado sea seguro.

El orden va de lo reversible a lo irreversible: inventario → export → desacople → dispositivos →
cierre → carta → re-auditoría. No saltees fases "porque ya sabés".

---

## Fase 0 — inventario (no se borra nada)

**1. Armá la lista de cuentas.** Clic: un archivo tuyo (gestor de notas, no el repo) con una fila por
cuenta: cuenta, email de login, teléfono de recuperación, para qué la usás.
**No:** no borres todavía ni la cuenta que "hace años no uso" — puede ser el login de otra cosa.
**Cómo sabés que funcionó:** cada fila tiene login y una fecha al lado.

**2. Mapeá qué depende de qué.** Clic: buscá en tu correo `sign in with google`, `sign in with apple`,
`welcome to`, `verify your email` y anotá qué servicio usa qué cuenta como login.
**No:** no tomes "no encontré nada" como prueba — una búsqueda vacía no prueba nada (falso limpio).
**Cómo sabés que funcionó:** cada servicio anotado tiene una decisión escrita: migrar, cerrar o dejar
con login nuevo.

**3. Contá quién más está adentro.** Clic: anotá los álbumes compartidos, la biblioteca familiar, los
canales de WhatsApp donde sos admin, y las Pages que administrás **sólo vos**.
**No:** no asumas que "es mi cuenta, es mi data" — lo que está en la cuenta de otro es copia que no
podés recuperar.

## Fase 1 — exportar y verificar (todavía reversible)

**4. Takeout, servicio por servicio.** Clic: `takeout.google.com` → destildá "Seleccionar todo" →
tildá uno por uno → formato `.zip` → "Exportar una vez".
**No:** el link de descarga **vence**; no lo pidas y lo dejes para la semana que viene.
**Cómo sabés que funcionó:** el `.zip` bajó, se abre, y adentro está el manifest con el inventario de
lo que pediste.

**5. Fotos de Google a tu servidor.** Clic: importá el Takeout a tu **Ente self-hosted** (el importador de la app de escritorio o de la CLI oficial de Ente; confirmá el importador exacto en la doc de Ente antes de empezar) antes de tocar nada en
Google.
**No:** no importes sin los `.json` al lado del archivo — sin eso perdés fechas, álbumes y descripción.
**Cómo sabés que funcionó:** la cantidad de fotos del Takeout y la que reporta tu Ente self-hosted coinciden (contá, no
mires).

**6. Apple.** Clic: `privacy.apple.com` → "Obtener una copia de tus datos", y/o
`icloud_photos_downloader` para la fototeca.
**No:** no pidas la copia y borres la cuenta el mismo día — la copia tarda días en estar lista.
**Cómo sabés que funcionó:** abriste la copia y hay fotos legibles, no sólo nombres de archivo.

**7. WhatsApp.** Clic: en cada chat → "Exportar chat" → con archivos → guardalo.
**No:** no cuentes con el backup de Google Drive como export: **borrar la cuenta de WhatsApp destruye
ese backup**.
**Cómo sabés que funcionó:** el `.txt` + los archivos abren fuera del teléfono.

**8. X.** Clic: Configuración → "Descargar un archivo de tus datos".
**No:** no lo pidas después de desactivar la cuenta.
**Cómo sabés que funcionó:** el archivo se descomprime y trae `data/` con tus tweets y la lista de
apps conectadas.

**9. Verificación antes de seguir.** Dos copias de cada export: una en `athanor-vault` (ADR-047) y una
fuera del cluster. **No** pases a la fase 2 sin esto.

## Fase 2 — desacoplar (acá se rompe todo si lo hacés al revés)

**10. X primero: revocá las apps y cambiá la contraseña.** Clic: Configuración → Seguridad y acceso a
la cuenta → Aplicaciones y sesiones → revocá **todas**; después cambiá la contraseña.
**No:** no desactives la cuenta antes de esto. Una app vieja con sesión guardada vuelve a entrar y la
cuenta revive sola, sin avisarte.
**Cómo sabés que funcionó:** la lista de apps conectadas está vacía y te volvió a pedir login en todos
los dispositivos.

**11. Sacá "Iniciar sesión con Google/Apple", app por app.** Clic: en cada servicio → cuenta →
seguridad → cambiar método de acceso → email + contraseña propios.
**No:** no cambies el método sin tener la contraseña nueva guardada y probada en **otro** dispositivo:
si te equivocás te quedás afuera en el mismo movimiento.
**Cómo sabés que funcionó:** cerrás sesión en ese servicio y entrás con email + contraseña, no con el
botón de Google/Apple.

**12. Cambiá el identificador donde tu email *es* el usuario.** Clic: en el servicio, cambiá el identificador
de acceso, no el "email de contacto".
**No:** cambiar el email de contacto no alcanza si tu Gmail es el usuario.
**Cómo sabés que funcionó:** el servicio te muestra el identificador nuevo en su pantalla de cuenta.

**13. Reemplazá las direcciones de recuperación de todo lo que te queda.** Clic: banco, gobierno,
trabajo, y cualquier cosa que te mande códigos al Gmail que vas a cerrar.
**No:** no dejes ninguna recuperación apuntando a una cuenta de la fase 4 — el día que la cierres, el
código de recuperación no llega a ningún lado y te quedás afuera del resto.

**14. Transferí lo que queda a tu nombre.** Clic: Meta → transferir o borrar las Pages y activos que
administrás sólo vos; WhatsApp → nombrar otro admin en cada canal.
**No:** no intentes borrar una cuenta que es dueña única de un activo: el flujo te lo va a bloquear a
mitad de camino.

**15. Cancelá suscripciones y AppleCare.** Clic: suscripciones de cada cuenta + AppleCare.
**No:** no lo dejes para después del borrado — no se puede reembolsar nada de una cuenta que ya no
existe.

## Fase 3 — dispositivos (antes de borrar Apple)

**16. Cerrá sesión de iCloud en todos los dispositivos y apagá "Buscar".** Clic: Ajustes → tu nombre →
cerrar sesión; y Ajustes → tu nombre → Buscar → apagar "Buscar mi iPhone".
**No:** no borres la cuenta con un dispositivo todavía atado: el **Bloqueo de activación no se puede
desactivar después del borrado**, y el equipo queda trabado contra una cuenta que ya no existe.
**Cómo sabés que funcionó:** la lista de dispositivos de iCloud no tiene ninguno tuyo, y cada equipo
dice `Bloqueo de activación: desactivado`. Contá los dispositivos a mano: Mac, iPad, Watch, Apple TV,
el iPhone de repuesto del cajón.

## Fase 4 — cerrar (irreversible: este es el orden)

Antes de la primera cuenta: tené escritas las cartas de la fase 5. Después del cierre te quedás sin
canal para reclamar.

**17. WhatsApp — gracia 0.** Clic: app → Configuración → Cuenta → Borrar mi cuenta → tu número.
**No:** no lo hagas si el paso 7 no está verificado. El backup de Drive muere acá.
**Cómo sabés que funcionó:** no podés volver a entrar, y desde otro teléfono tu número ya no aparece
como cuenta de WhatsApp.

**18. Meta/Facebook — 30 días, se cancela si volvés a entrar.** Clic: Accounts Center → Detalles
personales → Propiedad y control de la cuenta → Desactivación o eliminación → elegí el perfil →
Borrar cuenta.
**No:** no inicies sesión durante los 30 días, ni desde el teléfono ni desde la app de Instagram: eso
cancela el borrado.
**Cómo sabés que funcionó:** anotaste la fecha del pedido y la fecha que te muestra la pantalla; a los
30 días el login falla.

**19. X — 30 días.** Clic: Configuración → Tu cuenta → Desactivar tu cuenta.
**No:** no dejes ninguna app conectada (paso 10) — revive la cuenta dentro de la ventana.
**Cómo sabés que funcionó:** el login falla, no llegan mails de la cuenta, y a los 30 días el handle ya
no existe.

**20. Google — sin gracia, es final.** Clic: `myaccount.google.com/deleteaccount` → contraseña +
segundo factor → confirmar.
**No:** confirmes sin el export verificado del paso 9: no hay ventana de arrepentimiento.
**Cómo sabés que funcionó:** el login falla, no llega más correo al Gmail (mandate un mail de prueba
desde otra cuenta antes), y el calendario/drive dejan de responder.

**21. Apple — gracia corta, con fecha impresa.** Clic: `privacy.apple.com` → Borrar tu cuenta (o
Ajustes → tu nombre → Borrar cuenta).
**No:** no borres con AppleCare o suscripciones abiertas, ni con un dispositivo sin cerrar sesión
(fase 3).
**Cómo sabés que funcionó:** guardá el mail de confirmación con la fecha de borrado que imprime Apple.
Esa fecha es la que vale.

## Fase 5 — la carta

**22. Qué ley citás hoy.** Clic: escribí la solicitud como **Ley 19.628 art. 12** (información,
modificación y **cancelación** de tus datos) dirigida al responsable del tratamiento; si no contestan o
contestan mal, **art. 16** (recurso de habeas data).
**No:** no cites la Ley 21.719 como si hoy te diera un derecho: no está vigente. Entra en vigencia el
**2027-10-15** (la Ley 21.855, publicada en el Diario Oficial el 2026-11-23, corrió la fecha desde el
2026-12-01).
**Cómo sabés que funcionó:** tenés el texto fechado y el comprobante de envío.

**23. Mandala por un canal que sobreviva al cierre.** Clic: un email que siga siendo tuyo + el
formulario de privacidad de la plataforma.
**No:** no la mandes por el chat de la cuenta que vas a cerrar: cuando la cierres, perdés el hilo y la
prueba.

**24. Guardá los recibos.** Clic: captura con fecha de cada confirmación de borrado, mail de acuse y
número de ticket.
**No:** no borres esa carpeta cuando "ya está todo listo" — es lo único que prueba qué hiciste y cuándo.

## Fase 6 — re-auditar

**25. Reintentá el login a los 7, 30 y 90 días.** Clic: probá entrar en cada cuenta cerrada.
**No:** no lo pruebes desde una app que ya tenía la sesión guardada: desinstalala o cerrá sesión antes,
si no el resultado no significa nada.
**Cómo sabés que funcionó:** **el login falla**. Un login exitoso es un fallo: la cuenta está viva.

**26. Mirá el correo que te quedó.** Clic: revisá si llega algo dirigido a la dirección vieja.
**No:** no ignores un mail de "tu cuenta será eliminada": significa que el proceso se detuvo.

**27. Actualizá el inventario.** Clic: cada fila del paso 1 queda en cerrada / pendiente / bloqueada,
con fecha.
**No:** no cierres la lista con un "creo que ya está". Cerrada es con login fallido y fecha.

---

> **Por qué no se automatiza el borrado**
>
> - No existe una API de consumidor con permiso para borrar una cuenta. Las APIs que dan de baja
>   usuarios son de **tenant** (Workspace Admin, Data Transfer, Vault, Business Manager) y una cuenta
>   personal no es un tenant.
> - Cada plataforma exige una **autenticación fresca** (contraseña + un segundo factor distinto en cada
>   una) y bloquea el automation con chequeos de dispositivo y límites de uso.
> - Un bot que lo hiciera tendría que guardar tus credenciales y tu segundo factor: cambiás un problema
>   de privacidad por uno peor.
> - Lo que sí se automatiza es **exportar e inventariar** (el importador de Ente, `icloud_photos_downloader`,
>   Takeout, parseo de los JSON, listas de apps conectadas). El clic final es tuyo, y tiene que serlo:
>   es el único paso que no tiene vuelta.

## Referencias

- El *por qué* completo, con las fuentes y las fechas: [cloud-exit-data-export.md](cloud-exit-data-export.md).
- Dónde va la copia local de lo irreemplazable:
  [ADR-047](../adr/047-rustfs-s3-buckets-naming-convention.md) (`athanor-vault`).
- Un export no es un backup: [ADR-082](../adr/082-velero-kopia-backup-plane.md) (rclone es transporte).
