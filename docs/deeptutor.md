# DeepTutor — Deployment pendiente y futuro del homelab

## Estado
- **Decisión:** Confirmado como deployment pendiente y futuro.
- **Tipo:** Capa de aplicación de aprendizaje, no componente de infraestructura.
- **Propósito:** Servir como harness de lifelong-learning personalizado, profundo y a largo plazo.

---

## Rationale arquitectural

### 1. Es un producto, no un componente

DeepTutor no es una pieza más del stack de k8s. No es un PVC, un Helm chart, ni un motor de base de datos vectorial. Es una **aplicación completa** que implementa una tesis pedagógica específica: la tutoría agéntica personalizada.

Un stack de componentes (RAG engine + vector DB + LLM gateway + data sources) puede replicar la *infraestructura*. No puede replicar la *aplicación*. La diferencia es la misma que entre un motor de base de datos y un sistema de gestión de aprendizaje. DeepTutor es lo segundo.

### 2. El Trace Forest como sustrato de personalización

La memoria del estudiante no es un historial de chat ni un resumen de sesiones. Es un **Trace Forest** de tres niveles:

- **L1:** Sesión completa.
- **L2:** Pasos intermedios de planificación.
- **L3:** Registros finos de ejecución (salidas de herramientas, evidencia, validación).

Cada nodo tiene embedding denso. Esto permite recuperar no solo *qué* falló, sino *en qué paso específico* de *qué tipo de problema*, y cómo se relaciona con sesiones anteriores.

Tres agentes de memoria especializados (`D_s`, `D_w`, `D_r`) consultan activamente ese árbol para construir el perfil del estudiante. Esto no se replica con un vector database genérico. Es lógica de construcción de perfil codificada en el producto.

### 3. Bucle cerrado de tutoría

DeepTutor cierra el bucle entre **resolver** y **generar preguntas**:

- Resolución de problemas citados.
- Generación de preguntas calibradas por dificultad.
- Mastery gate por tipo de pregunta.
- Registro de aciertos/errores en Question Bank.
- Generación de la siguiente pregunta en el nivel adecuado.

Esto es diseño instruccional codificado, no retrieval. Ningún componente de infraestructura lo provee.

### 4. Capa de personalización compartida

La contribución arquitectónica de DeepTutor es una **capa de personalización compartida** por todas las features:

- Chat.
- Resolución de problemas.
- Quiz.
- Lectura inmersiva.
- Escritura colaborativa.

Esa capa no se ensambla desde piezas. Se diseña desde el principio, decidiendo que la memoria del estudiante es el sustrato común, no un módulo periférico.

### 5. Infraestructura de soporte, no al revés

El homelab, k8s, las fuentes de datos y los motores RAG se vuelven **infraestructura de soporte** para DeepTutor. No es una pieza más del stack. Es la capa de aplicación que justifica el stack.

---

## Lo que un stack de componentes no puede replicar

| Aspecto | Stack de componentes | DeepTutor |
|---|---|---|
| Memoria del estudiante | Historial de chat o resumen | Trace Forest de 3 niveles con embeddings densos |
| Perfil | Etiquetas estáticas | Construido activamente por 3 agentes de memoria |
| Bucle de aprendizaje | Resolver o generar preguntas, no ambos | Bucle cerrado resolver ↔ generar |
| Personalización | Por feature, aislada | Capa compartida por todas las features |
| Tesis pedagógica | Ausente | Tutoría agéntica personalizada |

---

## Implicaciones para el proyecto

- **DeepTutor no compite con `gentle-shell`.** `gentle-shell` es harness de desarrollo. DeepTutor es harness de aprendizaje. Distintos dominios, distintos productos.
- **DeepTutor no compite con `book-to-skill`.** `book-to-skill` es utilidad de conversión para consulta puntual dentro de un flujo de desarrollo. DeepTutor es plataforma de aprendizaje a largo plazo.
- **DeepTutor justifica la inversión en homelab.** El hardware, k8s y las fuentes de datos se vuelven infraestructura de soporte para una capa de aplicación con valor de producto.

---

## Preguntas que emergen al deployar (no de implementación)

- ¿Qué fuentes de conocimiento ingestar primero?
- ¿Cómo quiero que el mastery gate mida progreso en matemáticas versus arte?
- ¿Qué ritmo de repaso espaciado quiero para cada dominio?
- ¿Cómo integro el Trace Forest con mi PKM existente?

---

## Notas

- **Tags:** `#homelab` `#lifelong-learning` `#deeptutor` `#arquitectura` `#producto` `#pendiente`
- **Links internos:** `[[gentle-shell]]`, `[[book-to-skill]]`, `[[PKM]]`, `[[k8s]]`
- **Estado:** Decisión confirmada. Implementación futura.
- **Última actualización:** 2026-10-08