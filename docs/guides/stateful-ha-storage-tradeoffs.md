# Estado, HA y storage compartido: por qué `git` sobre NFS es la trampa y qué hacen los forges grandes

Análisis de arquitectura, no doctrina de este repo. Responde una pregunta que aparece
siempre que alguien quiere «quitar la ventana de indisponibilidad» de un workload
stateful: **¿puedo usar `RollingUpdate` si el clúster tiene varios nodos?**

Respuesta corta: no. La cantidad de nodos no cambia el modelo de concurrencia del
estado. Lo que sigue es el porqué, con los tres caminos que existen y su costo real.

## 1. Qué es realmente el problema

Un workload stateful con **un escritor** (repo git, colas en disco, `app.ini`) tiene una
invariante: *un solo proceso dueño del estado a la vez*. Ninguna estrategia de
deployment puede romper esa invariante sin consecuencias; sólo puede elegir **cómo** se
respeta:

| Camino | Qué hace | Qué cuesta |
|---|---|---|
| `Recreate` | mata el viejo, crea el nuevo | ventana de indisponibilidad = arranque + detach/attach del volumen |
| `RollingUpdate` sobre volumen no compartible | debería ser imposible; el clúster lo permite o lo traba (ver §2) | corrupción o rollout trabado |
| Hacer el estado realmente compartible | cambio de arquitectura de datos | complejidad, y en `git` un riesgo propio (ver §3) |

## 2. Qué pasa exactamente con `RollingUpdate` según la topología

- **Un nodo**: `ReadWriteOnce` es semántica **por nodo**, no por pod. Dos pods del mismo
  nodo montan el mismo volumen sin error → dos escritores → corrupción silenciosa.
- **Varios nodos, volumen RWO**: el pod nuevo se agenda en otro nodo y el attach falla
  con `Multi-Attach error for volume "pvc-…" Volume is already used by pod(s) …`. El pod
  nuevo queda `ContainerCreating` para siempre: rollout trabado, servicio intacto. **No
  es corrupción, es indisponibilidad de la nueva versión** — más segura, igual de
  inaceptable como estrategia.
- **Varios nodos + co-locación forzada** (affinity al nodo actual): vuelve al primer
  caso. Toda «solución» que garantice que los dos pods caen en el mismo nodo garantiza
  el problema.

Conclusión parcial: multi-nodo convierte *corrupción* en *rollout trabado*. Cambia el
modo de falla, no lo elimina. La estrategia sigue al estado, no a la topología.

## 3. El camino real de HA, y por qué `git` sobre NFS es una trampa

Para tener dos instancias sirviendo hay que compartir el datadir. La opción obvia es un
volumen `ReadWriteMany` (NFS/Ganesha, o el share-manager de Longhorn). Para un
directorio de repos `git` eso trae problemas que no aparecen en una demo:

- **`flock`/`fcntl` sobre NFS**: `git` usa locks para `index`, `refs` y `gc`. Sobre NFS
  el locking es advisory y depende del servidor; sin `lockd`/NLM consistente aparecen
  `cannot lock ref` intermitentes y corrupción de `packed-refs`.
- **`mmap`**: `git` mapea archivos grandes (packs, índices). Sobre NFS, `mmap` con
  coherencia débil da lecturas obsoletas o SIGBUS si el archivo cambia de tamaño.
- **Semántica de rename/permisos/atime**: `git` depende de `rename()` atómico en el mismo
  filesystem y de bits de permiso POSIX; NFS con `root_squash`, `no_root_squash` mal
  puesto o `SELinux`/`idmap` cambia el resultado.
- **Case-sensitivity y normalización**: un repo con `README.md` y `readme.md` vive bien
  en ext4 y explota en un share con case-folding.
- **Locks de aplicación**: además de git, Forgejo/Gitea mantienen colas en disco
  (`[queue] TYPE=level`) y un `app.ini` que se reescribe; dos procesos no las comparten.

Por eso la documentación de Gitea/Forgejo advierte explícitamente sobre NFS para el
directorio de repositorios, y por eso la mayoría de los despliegues self-hosted siguen
siendo **una instancia + `Recreate` + ventana de mantenimiento**. No es falta de
ambición: es el único diseño que no arriesga los datos.

## 4. Cómo lo resuelven los grandes (la lección de arquitectura)

- **GitLab**: los repos no viven en un volumen compartido por N pods. Viven en
  **Gitaly**, un servicio que es dueño de los repositorios; el acceso pasa por RPC, así
  que hay **un dueño por repo** y la concurrencia se resuelve con leader election
  (**Praefect**). Escalan Gitaly, no «el mount».
- **Gitea/Forgejo en modo HA**: soportado con **base de datos compartida** (Postgres,
  que acá ya existe), objetos en **S3** para LFS/avatares/adjuntos, y el directorio de
  repos en almacenamiento compartido — con las advertencias de §3. Es decir: lo que se
  comparte primero es lo que *sí* es compartible (DB, objetos); el datadir git queda
  como el punto delicado.
- **Patrón general**: cuando hay que escalar escritura sobre estado que no es
  concurrente, se **introduce un dueño** (Gitaly, un shard, un coordinador) en vez de
  repartir el filesystem. Eso es arquitectura de datos; ninguna `strategy:` de
  Kubernetes lo hace por vos.

## 5. Lo que sí compra multi-nodo (para no confundir objetivos)

- tolerancia a la caída de un nodo (con `PodDisruptionBudget` y anti-affinity bien
  puestos);
- capacidad de drenar un nodo sin apagar el servicio;
- para workloads **stateless**, `RollingUpdate` con `maxUnavailable: 0` y
  `maxSurge: 1` es genuinamente cero-downtime.

Lo que **no** compra: hacer concurrente un estado que no lo es, ni reemplazar un
`Recreate` en un workload de un escritor.

## 6. Tabla de decisión (usar tal cual)

| Estado del workload | Estrategia | Nota |
|---|---|---|
| Stateless (sin volumen, o volumen efímero por pod) | `RollingUpdate`, `maxUnavailable: 0`, `maxSurge: ≥1` | readiness probe real manda |
| Stateful, un escritor, volumen RWO | `Recreate` | en multi-nodo suma detach/attach a la ventana |
| Stateful, un escritor, y querés HA | **cambiar la arquitectura de datos** (dueño del estado, DB/objetos compartidos), no la estrategia | ver §4 |
| Stateful con storage RWX real y app cluster-safe | `RollingUpdate` posible | exige análisis del filesystem (§3), no es gratis |

## 7. Cómo se verifica (no se asume)

1. Clasificar el estado: ¿volumen? ¿clase? ¿escritor único? ¿colas/locks en disco?
2. Leer la estrategia efectiva en el render (`kustomize build`/`helm template`), no en el values.
3. Si hay volumen RWO + escritor único: `Recreate` y ventana declarada.
4. Si alguien propone RWX: exigir el análisis de §3 escrito antes de tocar nada.
5. Medir la ventana real una vez (detach+attach+arranque) y registrarla; es el número que
   se usa para discutir costo.

## Referencias

- `docs/til/2026-11-13-recreate-es-la-estrategia-honesta.md` — el caso medido.
- `docs/guides/k8s-active-recall.md` — tarjetas B1/B2 (RWO por nodo).
- `.agents/skills/deployment-strategy-review/SKILL.md` — el procedimiento para auditar
  esto workload por workload.
