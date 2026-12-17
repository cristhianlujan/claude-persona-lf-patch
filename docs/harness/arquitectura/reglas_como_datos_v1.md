---
title: Arquitectura de reglas como datos (D06 y demás conceptos)
fecha: 2026-12-16 (Lima)
autor: Claude (diseño, solo lectura; nada construido)
fuentes: Supabase mhwmirqcgxxukpctffuv (esquemas plataforma, private, public), repo claude-persona-lf-patch (runner.py, PR #6026)
---

# Arquitectura de reglas como datos

## 0. Hallazgo que decide todo
No hace falta ninguna tabla nueva. El Núcleo de plataforma (`plataforma.nucleo_*`) ya es un motor de reglas completo, con identidad, versión, alcance, pruebas, juicio, promoción, deprecación y un catálogo de errores con acción de corrección:

| Pieza del modelo | Ya existe en | Estado hoy |
|---|---|---|
| Regla (identidad) | `nucleo_reglas` (codigo, familia, naturaleza, estado, capa_ejecucion) | 43 reglas, todas CONDUCTA |
| Versión | `nucleo_regla_versiones` (condicion jsonb sobre hechos y parámetros, efecto, autoridad, publicada_desde, exigible_desde, vigente_hasta, hash, impacto, ficha) | todas PUBLICADA; efecto solo BLOQUEAR (texto libre, sin check) |
| Alcance | `nucleo_nodos` (árbol GLOBAL > AMBITO > MODULO > COMPONENTE) + `nucleo_aplicaciones` (modo HEREDA / FIJA / SOLO_AQUI) | 14 nodos (GLOBAL + 13 ETAPA.*); solo se usa FIJA |
| Tipo de concepto | `nucleo_familias` (min_pruebas, tipo, dominio) | 16 familias técnicas |
| Vocabulario de hechos | `nucleo_hechos`, `nucleo_familia_vocabulario`; valores por `lf_execution_facts_v1` | 171 hechos; 20 resueltos |
| Parámetros ajustables | `nucleo_parametros` (scope, config_key, min, max, dueño) | 4 |
| Pruebas | `nucleo_regla_pruebas`, `nucleo_casuisticas` | 1142 pruebas |
| Admisión y auditoría | puertas en `nucleo_contratos`: proponer v3, promover, juicio, descartar, deprecar, revalidación, cola; registros en evaluaciones, juicios, decisiones, deprecaciones | funciones solo ejecutables por `postgres` (hoy se escribe por migración) |
| Guía de falla | `nucleo_errores` (codigo, puerta, significado, **accion**) con check de acción ≥ 10 caracteres | 46 códigos, prefijo NUCLEO_ obligatorio |

## 1. Dónde vive cada cosa
- **Núcleo (plataforma) = qué se decide.** Toda regla del Harness (estados de enforcement, guías de falla, controles de PASE, admisión) es una fila de regla con su versión. Es el único PDP.
- **Transversal (D06, D07, helper validation_report) = dónde se aplica.** Son PEP: piden el paquete vigente de su nodo (`nucleo_consumo_paquete_v1` / `lf_normative_consume_current_v1`), aplican el efecto y dejan recibo. No contienen reglas literales.
- **Registro modular `private.lf_component_*` = el código que produce hechos o evalúa** (tipos FACT_PRODUCER y EVALUATOR), versionado tipo API (L09). No guarda reglas.
- **G05 `lf_typed_evidence_schema_registry_v3` = la forma de la evidencia.** Valida que los hechos y recibos tengan la forma declarada. No decide.

Regla práctica: si cambia *cuándo* se bloquea o se espera, es dato del Núcleo; si cambia *cómo se mide* un hecho, es una revisión de componente; si cambia *la forma* de un payload, es un esquema G05.

## 2. Modelo general de una regla
- **Identidad**: `codigo` estable + `familia` (el concepto: ENFORCEMENT_STATE, FAILURE_GUIDE, PASE_CONTROL, ADMISSION…; una familia nueva es una fila, no una tabla).
- **Tipo**: `naturaleza` CONDUCTA (decide) o DEFINICION (vocabulario); `capa_ejecucion` para saber si es determinista (se evalúa antes) o cognitiva (juez), según la regla ya aprobada de D07.
- **Alcance**: nodo del árbol + modo. Propuesta: nodos MODULO.D06, MODULO.D07, MODULO.PASE, MODULO.CREATOR colgando de su ETAPA.*; HEREDA permite que una regla de etapa llegue a todos sus módulos sin repetirla.
- **Versión**: condición (AST sobre hechos y parámetros), efecto, autoridad, vigencia y hash. Equivalencia tipo API: si la nueva versión pasa todas las pruebas de la anterior con el mismo resultado es **menor** y reemplaza sola; si cambia algún resultado es **mayor**, coexiste y entra con `exigible_desde`.
- **Resultado**: efecto + código de resultado + acción. Efectos propuestos: PERMITIR, BLOQUEAR, ESPERAR (no terminal: re-consultar), CORREGIR (devuelve acción). Toda regla que bloquea o espera debe apuntar a un código con acción: así se cumple "toda restricción dice cómo corregirse".

## 3. Política de admisión de reglas
1. **Propone** cualquiera (GPT, Claude, Codex o el propio PEP cuando ve un caso no cubierto) con `nucleo_regla_proponer_v1`: condición, efecto, nodo, código de resultado con acción y pruebas.
2. **Validación determinista**, en la misma llamada: hechos y parámetros existen en el vocabulario de la familia; esquema G05 de la ficha y de la evidencia que consume; pruebas ≥ `min_pruebas` y todas pasan; sin contradicción con otra regla vigente del mismo nodo; acción de corrección presente. Si falla, devuelve un error de `nucleo_errores` con su acción.
3. **Juicio** (`nucleo_juicio_registrar_v1`) solo si la familia o el impacto lo piden, con revisor distinto al productor.
4. **Activación sin código**: `nucleo_regla_promover_v1` publica con nota ≥ umbral automático. Entra primero en sombra (publicada, no exigible: el PEP solo registra) y pasa a exigible en la fecha de `exigible_desde`. Entre el umbral de revisión y el automático va a la cola del dueño; solo ahí hay intervención humana.
5. **Retiro sin código**: `nucleo_regla_deprecar_v1` (vigente_hasta) o descarte. Es también el interruptor de salida si una regla traba la operativa.
6. **Auditoría**: evaluaciones, juicios, decisiones, hash de versión y hash del paquete consumido quedan en el recibo del PEP.

**Ruta sin pasos manuales**: hoy esas funciones solo las ejecuta `postgres`, por eso cada regla exige migración y Train. Hace falta una sola ruta gobernada (acción del Edge con autoridad OIDC, mismo patrón que `LF_HARNESS_LIFECYCLE_REQUEST_V1`) que llame proponer y promover. Después de eso, agregar una regla es una llamada, no un PR.

**Cómo evita la rigidez de la admisión actual**: `lf_operation_direct_root_admit_v1` exige un evento de migración del Train, alcance literal con SHAs, solo SKILL y el sha256 de su propio cuerpo. En este modelo la referencia es (regla, versión mayor) resuelta por el paquete vigente; el hash se guarda en el recibo para auditar, pero nunca se exige en la condición. El alcance sale de `nucleo_aplicaciones` y no de literales dentro de funciones.

## 4. Extensiones mínimas (sin tablas nuevas)
- E1: vocabulario de efecto (PERMITIR, BLOQUEAR, ESPERAR, CORREGIR), como check o lista de valores.
- E2: `nucleo_errores` acepta códigos de resultado por familia (hoy obliga al prefijo NUCLEO_); la puerta indica el PEP.
- E3: nodos MODULO.* para D06, D07, PASE y Creator.
- E4: ruta gobernada de proponer y promover (sección 3).
- E5: los PEP tratan un resultado no clasificado como ESPERAR acotado más un reporte, nunca como cierre de turno. Es el último cambio de código por esta causa.

## 5. Qué migrar y en qué orden
**Primer caso: CI_PENDING** (D06 cerró el turno porque la corrida de CI aún no existía o seguía en ejecución).
- Hechos: `ci_run_exists`, `ci_run_status`, `ci_run_head_matches`, `ci_wait_minutes` (los produce el PEP o un FACT_PRODUCER; se declaran en `nucleo_hechos`).
- Regla `ENF.CI_PENDING` v1, familia ENFORCEMENT_STATE, nodo MODULO.D06 (HEREDA): sin corrida o estado distinto de completed → ESPERAR, código CI_PENDING, acción "re-consultar cada D06.CI_POLL_SECONDS; no cerrar el turno".
- Regla hermana `ENF.CI_STALLED`: espera mayor a D06.CI_PENDING_MAX_MIN → CORREGIR, acción "revisar el workflow o re-ejecutar los jobs fallidos".
- 4 pruebas: sin corrida, en cola, en ejecución y completada (no aplica).

**Inventario de código duro a migrar después**
1. Códigos `require(...)` de D06/D07 en `runner.py` (terminal_readback, ciclos de espera de recuperación).
2. Controles de PASE (A4_BLOCK y similares).
3. Admisión: `lf_operation_direct_root_admit_v1` y la lista literal de 11 perfiles de `lf_profile_integral_admission_v1`; absorbe el piloto #5935.
4. Creator: los 2 hashes fijos de `lf_creator_pinned_context_v1` y las reglas ZERO_COST, NATIVE, lotes, padre-hijo y jueces, que hoy solo están en código.
5. Plazos: `lf_harness_deadline_policy_v1` pasa a `nucleo_parametros`.

**Orden en el plan A–O (sin frenar D06/D07 en curso)**
- T03–T04, bloques D/O (admisión): E1, E2, E3 y CI_PENDING cargada en sombra. Solo datos y checks; no toca el código de D06.
- T04, bloque I: cuando terminen las corridas actuales de D06/D07, E5 y el consumo del paquete en D06 (mismo criterio que la migración de D07 al helper). CI_PENDING pasa a exigible.
- T04, L06 (admisión escalable): E4 y migración de la admisión directa e integral; cierra #5935.
- T05, L07 (Creator): hashes fijos y reglas del Creator.
- Después: controles de PASE y plazos.

## 6. Riesgos y pendientes de verificar
- Funciones del Núcleo solo para `postgres`: sin E4, "sin código" sigue siendo "sin código del PEP, pero con migración".
- `nucleo_decisiones` está vacía y los 88 juicios son del mismo contexto (GPT-6.2): para familias de riesgo hace falta un revisor independiente.
- Solo 20 de 171 hechos se resuelven hoy: cada regla nueva debe traer su productor de hechos o se queda indeterminada.
