# Ejecución de Input Governance por objeto

La revisión v0.2 de EJECUCION_INPUT_GOVERNANCE_LF se registra como CANDIDATO_READ_ONLY. La migración archiva la revisión vigente por Train y conserva el contrato de pantalla v0.1, los identificadores de ambos pasos y los vínculos de juez. Registrar esta revisión no activa la variante, ni habilita un perfil, una ruta o un despliegue.

## Entrada, ejecución y recepción

La política opcional del perfil puede sugerir IG. Para solicitar ejecución se requiere una decisión admisible y una hija autorizada, con revisión de operación y conjunto de pasos fijados. La oferta INPUT_GOVERNANCE_OBJECT_V1 se descubre en modo PINNED y se comprueba la calificación de esa misma huella. La fuente debe pertenecer a la hija y conservar su pin ARTIFACT ig_source.

| Consumidor | Sujeto y autoridad | Evidencia |
|---|---|---|
| Pantalla | Sin ig_subject. La operación directa conserva MANUAL y el flujo de perfil conserva CONTEXT_PACK | Mantener pantalla_id, screen_code, consumer y las huellas existentes por paso |
| RULE_REVIEW | El padre de perfil fija negocio, objeto y ámbito resuelto. La hija conserva manifest.ig_subject y checkpoint_payload.ig_source. Se admiten MODULE, PROCESS, FLOW y API | La identidad contiene execution_id de la hija, instancia, tipo, codigo, alcance_ref y sha256. Se rechazan mezcla con pantalla, cambio de padre, ticket ajeno y revisión obsoleta |

La oferta y el ticket vinculan el objeto a la ejecución. Solo el transporte autorizado consume el ticket de un uso. La evidencia durable conserva huellas, sin ticket en claro ni copia del documento.

1. El paso 10 conserva el identificador resolve_screen por compatibilidad. Para una hija de objeto, fn_input_governance_execute(jsonb,text,uuid) verifica el ticket consumido, el pin, la interfaz y la fuente. OBJECT_REVIEW_REQUIRED pide la revisión. Se fija la identidad, revisión, consumidor y huellas de fuente y ticket.
2. El curador vigente prepara la propuesta. El paso 20 execute_input_governance requiere la misma resolución anterior. fn_input_governance_validator_commit_v1 contrasta la propuesta fresca y el consumidor coteja la huella de recibo con el resultado observado. Una propuesta divergente o un resultado desfavorable impiden registrar el paso como limpio.
3. El resultado VALIDATED conserva continuation_allowed=false y effect_authority=false. El cierre de la hija, la recepción independiente del perfil y su juicio mantienen sus propias condiciones. Un reintento con la misma evidencia se reconoce mientras la autorización está vigente.

## Ensayo aislado y transición

En una transacción PG17 desechable sin TCP, proyectar el catálogo y la revisión base. Usar el registro de operación, emisor y consumo de tickets, las tres funciones de objeto de #8638 y las definiciones fijadas de lectura y registro. El ensayo sustituye las autoridades externas de Train, selección, oferta, calificación y admisión por datos sintéticos. La prueba no da por existentes esas condiciones en el piloto.

Crear en la sesión las tablas temporales ig_cases(kind text,parent text,child text,subject jsonb,ticket uuid) e ig_outcome(kind text,scenario text,passed boolean). Aplicar la migración en el ensayo y simular el fin del actor Train. Usar lf_operation_candidate_revision_material_v1 para la proyección. Con una referencia vigente en otro contrato al registrador se exige IG_SHARED_RECORDER_PINNED. Comprobar esa negativa en un punto de restauración de la fixture. Nunca eliminar referencias reales para continuar.

En la fixture independiente sin esos vínculos, ejecutar supabase/tests/lf_ig_object_execution_projection_pg17.sql. Introducir un padre y una hija por tipo con sus pines y una fuente vigente con entradas, salidas, dependencias y brechas. Poblar ig_cases con las identidades y los tickets emitidos por lf_profile_skill_runtime_ticket_issue_v1 sin consumirlos. Ejecutar supabase/tests/lf_ig_object_execution_contract_pg17.sql, recoger todos los resultados y revertir la transacción completa. El SQL de prueba queda fuera de la migración.

Antes del corte, los responsables de creación y ejecución de perfiles deben reconciliar las revisiones de sus productores del registrador compartido o conservar esa definición intacta. Calificar por separado las revisiones afectadas y comprobar los pines de cada sesión abierta. La transición del manejador de pantalla, la oferta calificada, el enlace del perfil y el retorno del transporte son dependencias distintas. No usar la simulación como autorización para publicar o desplegar. Para desistir antes del corte, conservar v0.1 y dejar la candidata sin activar. Tras un eventual corte, recuperar por Train la revisión archivada y comprobar los pasos y sus permisos sin trasladar juicios ni reescribir recibos.
