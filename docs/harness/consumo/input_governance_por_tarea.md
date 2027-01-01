# Propuesta de Input Governance por tarea

Candidato de #6045, F/T04. La política opcional `LF-IG-OBJECT-REVIEW-V1` usa el selector de políticas vigente. Una propuesta pide al perfil comprobar si su decisión depende de datos de entrada, su vigencia o su productor. No certifica al emisor ni ejecuta una skill.

## Entrada del plan de perfil

El plan recupera el padre activo de `EJECUCION_PERFIL_LF`. La identidad de perfil, el canal y el objeto proceden del mandato admitido. La tarea procede de `semantic_request.router_action_binding.profile_task_intent` o de la acción del mandato según el contrato existente. La descripción libre del usuario no sustituye ese dato.

| Dimensión | Criterio |
|---|---|
| Consumidor | Perfil y fuente elegibles, canal habilitado, negocio LF o SALY y competencia CURRENT de análisis de datos, procesos, seguridad, revisión de calidad o definición de producto |
| Objeto | MODULE, PROCESS, FLOW o API. La clase puede conocerse antes de resolver la identidad. Para usar datos hace falta una fuente propia |
| Tarea | Familia de acción declarada en la política. Las referencias opcionales con TASK_FAMILY_PAIR también admiten una familia inicial de dos palabras completas, por ejemplo IDENTIFICAR PRODUCTORES |
| Control negativo | Una tarea visual o un perfil de otra especialidad quedan fuera aun si la petición menciona Input Governance |

## Salida y decisión

1. Leer `content_findings` en `public.lf_profile_execution_plan_for_run_v1` en el paso 40. `INPUT_GOVERNANCE_PROPOSED` conserva tipo, política, competencia coincidente y huella de candidatas. La omisión de una skill incompatible aparece en `selection_receipt.unavailable_skills`.
2. Antes del paso 50, la sesión propietaria llama a `scripts.lf_profile_native_context.from_checkpoint` con el cursor real y los recibos seleccionados. La misma lectura autorizada recupera `input_governance_proposal` del paso 40 aprobado del padre, incluso si la decisión de skills fue NONE. La propuesta contiene política, tipo de objeto, huella, acción y límites. Al recibir una propuesta ambigua o cruzada, reconciliar el paso con su emisor. Nunca copiar el hallazgo de otro padre ni aceptar la propuesta desde el cursor.
3. Contrastar la huella con `policy_selection_request` del puente nativo. Para la misma ejecución, `lf_profile_policy_selection_finalize_v1` verifica la lista vigente y la decisión argumentada SELECTED o NONE. Si el puente devuelve otra lista, recuperar el contexto vigente. Una petición alterada o una selección fuera de la lista se rechaza.
4. Si aplica, verificar la fuente del objeto, la revisión de la capacidad, el vínculo con la operación hija y el recibo independiente del consumidor RULE_REVIEW. Si faltan, conservar la brecha. La propuesta permite continuar el análisis sin acreditar la entrada ni autorizar efectos. La política no sustituye la interfaz de objeto de #8638.
5. Las pantallas mantienen sus políticas de CONTEXT_PACK y family_reuse_catalog. No agregar los cuatro objetos a ese catálogo. No usar la propuesta como skill_code, ticket ni prueba de ejecución. La selección de una skill de pantalla permanece separada.

## Verificación y reversión

En PG17 desechable cargar las definiciones de base fijadas en la migración, el plan de once pasos y las proyecciones de prueba de perfiles, competencias y catálogos. Comprobar el rechazo de una segunda aplicación en un punto de restauración. Ejecutar `supabase/tests/lf_ig_task_proposal_pg17.sql` en la transacción aislada y revertirla íntegramente. La fixture requiere una cola vacía, servidor local sin TCP y un rol de servicio sin lectura de las políticas privadas.

En una eventual instalación por Train, cotejar las tres definiciones, sus permisos, el contrato opcional y las primeras lecturas de planes nuevos. Las ejecuciones anteriores al alta retienen su lista original. Para revertir por Train, verificar que coincidan las huellas instaladas, restaurar las tres definiciones anteriores y retirar únicamente la asignación opcional de este cambio. Conservar las decisiones y los recibos ya emitidos.
