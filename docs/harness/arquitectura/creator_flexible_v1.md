---
title: Arquitectura del Harness para un Profile Creator flexible
fecha: 2026-12-16 (Lima)
autor: Claude (diseño, solo lectura; nada construido)
fuentes: Supabase mhwmirqcgxxukpctffuv (public.lf_operation_*, lf_skill_*, lf_capability_*, private.lf_component_*), repo claude-persona-lf-patch (estándar, rama draft/lf-evidence-lifecycle-consolidation-v1 para A–O)
---

# Arquitectura del Harness para un Profile Creator flexible

## 0. Lo que ya existe (y por qué hoy es rígido)
| Pieza | Existe en | Qué la vuelve rígida |
|---|---|---|
| Pasos | `lf_operation_steps` (40 activos), `lf_operation_step_contracts` (40), `lf_operation_step_judge_bindings` (40) | Ya hay `execution_order` separado de `step_order` (huecos de 10; el paso 7 corre en 30 y el 39 en 315), así que reordenar ya es dato. Pero los 40 contratos dicen `next_if_pass = NEXT_BY_EXECUTION_ORDER` y `input_required` solo nombra entradas genéricas (`profile_request_packet`, `operation_steps`, una lectura): no hay aristas. `lf_operation_revision_sha256_v1` hashea registro + contratos + todos los pasos juntos: cualquier cambio cambia la revisión entera. `lf_operation_execution_steps` tiene PK `(execution_id, step_order)`. |
| Habilidades (capacidades) | `lf_capability_registry` (47), `lf_capability_version_registry`, `lf_capability_current`, `lf_capability_binding` (77, todas `INITIAL`) | Versionado semver y binding por ejecución ya existen; el Creator no las emite como referencias, las escribe dentro del perfil. |
| Skills | `lf_skill_catalog_v1` (17 READY), `lf_skill_selection_registry_v1` (12 descriptores), `lf_skill_selector_policy_v1` (27 filas, 10 perfiles), recibos de selección e invocación | La política es una fila por par perfil×skill y `lf_profile_skill_selection_prepare_context_v1` tiene una lista literal de skills (`IN ('INPUT_GOVERNANCE_CONTEXT_PACK','PROFILE_UPDATE_APPLY',…)`). Una skill nueva no aparece para nadie sin escribir filas y tocar la función. |
| Componentes versionados | `private.lf_component_types_v1` (EVALUATOR, FACT_PRODUCER, OPERATION), revisions, activations (2), succession (L09), aliases | Sirve tal cual; agregar un tipo es una fila con sus resolvers. |
| Reglas | Núcleo `plataforma.nucleo_*` (diseño aprobado de reglas como datos) | Falta la ruta gobernada para proponer/promover sin migración. |

Conclusión: no hace falta ninguna tabla nueva para pasos ni skills. Faltan **tres tipos de componente**, **dos columnas de dato** y **cambiar tres funciones** que hoy tienen literales.

## 1. Pasos como datos
- **Un paso = un componente** de tipo nuevo `OPERATION_STEP` en `lf_component_types_v1` (código `CREACION_PERFIL_LF/intake`, etc.). Su revisión = fila de `lf_operation_steps` + contrato + binding de juez. Así hereda gratis versiones tipo API (L09): menor si pasa las pruebas de la anterior con el mismo resultado, mayor si cambia alguno.
- **Orden**: sigue siendo `execution_order` (dato). Insertar un paso = fila con un orden en el hueco; reordenar = cambiar el número. `step_order` queda como identidad estable, no como posición.
- **Dependencias reales**: en `lf_operation_step_contracts.input_required` cada entrada pasa a declarar productor: `{"key":"decision_matrix","from_step":"decision_matrix","major":1}`. `next_if_pass` se deriva del grafo (el orden solo desempata). Las entradas genéricas actuales se aceptan como "depende de todos los anteriores" mientras se declaran: nada se rompe el día 1.
- **Revisión por paso (Merkle)**: `rev(paso) = sha256(revisión del componente del paso + rev(pasos de los que consume))`. `rev(operación)` = hash de la lista ordenada de `rev(paso)`; la función `lf_operation_revision_sha256_v1` conserva nombre y firma, así los consumidores no cambian. Cambiar un paso invalida solo ese paso y sus descendientes; el ledger `lf_operation_step_attempts_v1` ya permite reusar el resto (sin reusar solo por hash: el juez se vuelve a correr si su binding cambió).
- **Ejecución**: la PK `(execution_id, step_order)` se mantiene; el pin por paso va en el recibo del intento, no en la PK.
- **Restricciones del dueño como reglas del Núcleo** (familia `CREATOR_STEP`, nodo `MODULO.CREATOR`, cada una con acción de corrección):
  - Grafo acíclico y toda entrada con productor activo. *Corrige:* declarar `from_step` o agregar el productor.
  - Todo paso cognitivo tiene binding de juez y el juez no baja de severidad. *Corrige:* agregar el binding o un juez equivalente por sucesión mayor.
  - Los 40 pasos actuales no se pueden quitar: retirar uno exige sucesor declarado en `lf_component_succession_v1`. *Corrige:* declarar el sucesor que cubre la obligación.

## 2. Catálogo de habilidades y skills con enlace tardío
Dos cosas distintas que hoy se confunden:
- **Habilidad** = capacidad que el perfil trae al nacer (`lf_capability_registry`). El perfil guarda `capability_code@major`, no el texto; recibe las menores solas (L09) y una mayor coexiste hasta que el perfil se suscribe.
- **Skill** = herramienta anexable en cualquier momento (`lf_skill_catalog_v1` + descriptor en `lf_skill_selection_registry_v1`). Su implementación se registra como componente de tipo nuevo `SKILL`.

**Enlace tardío**: la política deja de ser una fila por skill y pasa a ser una **suscripción por criterio**. Se reusa `lf_skill_selector_policy_v1` con `skill_code='*'` (o un prefijo) y el criterio en `applicability_contract` (canales, efectos permitidos, dominio, etiquetas del descriptor). La resolución, en tiempo de ejecución, es: skills READY con descriptor vigente ∩ criterio de la suscripción ∩ reglas del Núcleo aplicables al nodo del perfil. Se borra la lista literal de `prepare_context`. Las filas explícitas actuales siguen valiendo (una fila puntual gana sobre el comodín, y `enabled=false` excluye).

**Admisión de una skill nueva** (sin migración, por la ruta gobernada del Núcleo):
1. Se propone descriptor + revisión `SKILL` + pruebas.
2. Capa determinista primero: esquema G05 del descriptor y del output, efectos declarados, handler existe, pruebas pasan.
3. Reglas del Núcleo deciden por efecto: `READ_ONLY` entra en sombra y luego exigible sola; efectos de escritura piden decisión del dueño (`owner_decision_required`, columna que ya existe). Cada rechazo trae su código y acción.
4. Activación en `lf_component_activations_v1` con `consumer_scope` = GLOBAL, canal o perfil. Retiro = deprecación con fecha.

## 3. Cómo nace un perfil flexible
El Creator no escribe habilidades ni skills dentro del perfil. En el cierre del perfil (pasos de manifest y github_write) emite cuatro datos:
1. Referencias a habilidades `capability_code@major`, con su binding inicial.
2. Una suscripción de skills por criterio (la del punto 2), derivada de la clasificación del perfil (canal, dominio, efectos permitidos). Si el perfil pide skills concretas, también se escriben, como filas explícitas.
3. Un nodo `PERFIL.<código>` en el Núcleo que HEREDA de su ámbito, para que reglas nuevas le lleguen sin tocar el perfil.
4. Su autoridad de autoactualización (`lf_profile_write_authority_v1.self_update_allowed`) limitada a "agregar o quitar suscripciones", que es dato, no reescritura del perfil.

Una skill que entra mañana: si cumple el criterio de la suscripción, el perfil ya la ve en su próxima selección (recibo en `lf_profile_skill_selection_receipt_v1`). Si no lo cumple, el perfil la puede pedir con la misma autoridad, en cualquier momento, también durante su creación. Nada vuelve a pasar por el Creator.

## 4. Qué falta construir, en orden y ubicado en A–O
Cada uno en su PR, sin frenar D06/D07 (ninguno toca su código).

| # | Pieza | Bloque | Depende de |
|---|---|---|---|
| 1 | Ruta gobernada para proponer/promover reglas del Núcleo (ya aprobada en reglas como datos) | O, N | — |
| 2 | Tipos `OPERATION_STEP` y `SKILL` en `lf_component_types_v1` con sus resolvers | A, B | L09 publicado |
| 3 | `from_step` en `input_required` + función que deriva el grafo y valida acíclico | A, D | 2 |
| 4 | Revisión Merkle por paso detrás de `lf_operation_revision_sha256_v1` (sin cambiar firma) + adaptar `lf_creator_pinned_context_v1` (sus 2 hashes fijos pasan a pins por paso) | A, E, I | 3 |
| 5 | Reglas `CREATOR_STEP` en `MODULO.CREATOR` (acíclico, juez obligatorio, sucesor para retirar) | O | 1, 3 |
| 6 | Suscripción por criterio en el selector y eliminar la lista literal de `prepare_context` | C | 2 |
| 7 | Admisión de skills nuevas por la ruta del Núcleo (G05 primero, efecto decide) | B, O, N | 1, 6 |
| 8 | Habilidades como referencias `@major` en el perfil + nodo `PERFIL.*` | F, G | 2 |
| 9 | Recibo de enlace tardío y métrica: cuántas skills ve cada perfil y desde cuándo | H, M | 6 |

## 5. Interfaz que consume el Creator (el Creator se construye en otro proyecto)
Todas son lecturas o llamadas tipadas; ninguna requiere conocer tablas.
- `creator_plan_v1(operation_code)` → pasos activos con `execution_order`, grafo, revisión por paso y juez de cada uno.
- `creator_step_invalidated_v1(execution_id)` → qué pasos debe rehacer tras un cambio (solo el paso y sus descendientes).
- `capability_resolve_v1(profile_spec)` → habilidades aplicables como `code@major`.
- `skill_resolve_v1(profile_code | profile_spec, channel)` → skills visibles ahora, con motivo (suscripción o fila explícita) y efecto.
- `profile_subscribe_v1(profile_code, criterio | skill_code)` → agrega o quita una suscripción; devuelve recibo o error del Núcleo con su acción.
- `component_propose_v1(tipo, revisión, pruebas)` → para que el Creator proponga un paso o skill nueva por la misma ruta que cualquier otro productor.
Errores: siempre código + acción (nucleo_errores), nunca un bloqueo sin salida.

## 6. Riesgos y cómo se corrigen
- El primer cálculo Merkle cambia la revisión de CREACION_PERFIL_LF aunque nada cambió: se publica como sucesión **menor** verificada (mismo resultado en las pruebas), así las calificaciones vigentes no se pierden.
- La suscripción por comodín puede mostrar demasiadas skills: el criterio por efecto y canal la acota, y `enabled=false` excluye una puntual.
- Si una regla `CREATOR_STEP` traba la operativa: se depreca con una llamada (interruptor de salida del Núcleo).
