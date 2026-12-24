# Dimensiones por perfil

Cada tema que hay que revisar antes de programar (visual, accesibilidad, datos, etc.) tiene un responsable, y el perfil que lo recibe lo contesta. Un tema sin respuesta detiene la entrega.

## Quién contesta qué

| Dimensión | Responsabilidad | Perfil |
|---|---|---|
| `ALCANCE`, `REGLAS` | `PROGRAMMING_ANALYSIS` | Analista |
| `RECORRIDO` | `EXPERIENCE_DEFINITION` | UX |
| `VISUAL` | `VISUAL_DEFINITION` | UI |
| `ACCESIBILIDAD` | `ACCESSIBILITY_DEFINITION` | UI |
| `DATOS` | `DATA_ANALYSIS` | Datos |
| `SEGURIDAD` | `SECURITY_ANALYSIS` | Seguridad |
| `SERVICIOS` | `PROGRAMMING_IMPLEMENTATION` | Ninguno: la define quien programa |
| `RAPIDEZ_Y_FALLAS` | `OPERATIONAL_LIMITS_DEFINITION` | Procesos |
| `PUESTA_EN_MARCHA` | `LAUNCH_DEFINITION` | Procesos |

El Analista (`collector`) recibe las diez, con el responsable de cada una. Producto tiene el campo, pero hoy no le toca ninguna.

## Dónde llega

`context_capsule.business_context.dimensions`, en el paso 45:

```json
[{"dimension": "DATOS", "question": "¿Qué se guarda, por cuánto tiempo y qué exige la ley?"}]
```

## Cómo se contesta

Campo `dimension_answers` en la raíz de la salida, una fila por dimensión recibida:

```json
[{"dimension": "DATOS", "answer": "FALTA", "detail": "No está definido cuánto se guarda el historial",
  "source_refs": [], "defined_by": ["DATA_ANALYSIS"], "blocks": ["S3"]}]
```

| `answer` | Además necesita |
|---|---|
| `DEFINIDA` | `source_refs` con al menos una fuente |
| `FALTA` | `defined_by` y `blocks` con al menos un valor |
| `NO_APLICA` | El motivo en `detail`. No se admite en `ALCANCE` ni `REGLAS` |

## Errores

| Código | Paso | Qué hacer |
|---|---|---|
| `DELIVERABLE_REQUIRED:dimension_answers.<código>` | 70 | Contestar esa dimensión completa y reenviar al paso 50 |
| `DECLARE_DIMENSION_ANSWERS` (`B16`) | Al crear o actualizar | `lf_profile_pack.py fleet` agrega el campo |

No se exige nada si la ejecución no recibió dimensiones o si el perfil declara que no puede entregar (`DELIVERABLE_NOT_DUE`).

## Cambiarlo

- Preguntas y responsables: fila nueva de `ANALYSIS_DIMENSIONS` en `plataforma.config_global` (`NUCLEO`, `JSON`, `REAL`).
- Qué perfil responde: `private.lf_profile_capability_registry_v1`. Para sumar un perfil nuevo, agregar también su carpeta en `skills/profile_creator/kit/dimension_answers.json`.
- Encender o apagar todo: fila más reciente con `"enabled": true` o `false`. Nace apagada.
- Los códigos son los de `skills/programming_analysis/contracts/dimensiones.json`; cambiar los dos juntos.
