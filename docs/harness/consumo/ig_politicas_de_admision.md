# Admisión y calificación de Input Governance

Propuesta de #6045 en espera. La migración requiere que el Train haya registrado la revisión candidata v0.2 de #8643. Mantiene la revisión operativa previa. No despliega funciones, concede permisos ni cambia el registro de pasos, el llamador o Router.

## Qué registra el Train

El Train verifica objetivo, huella de solicitud, preflight y autoridad. La reserva acotada de procedencia sigue la declaración de D03. Se limita a IG, con techo SANDBOX_ACTIVE y sin efectos operativos. Rechaza una reserva previa, trabajo simultáneo sobre el objetivo o una preimagen diferente. Una segunda aplicación debe detenerse antes de crear otra reserva.

| Entrada | Salida candidata | Consumo tras calificación |
|---|---|---|
| Pantalla | SCREEN_PASS_POLICY | resolve_screen y execute_input_governance |
| MODULE, PROCESS, FLOW o API | OBJECT_PASS_POLICY | resolve_object y report_output |

La propuesta registra dos activos de gobernanza documental en READ_ONLY, cada uno con su versión CANDIDATE y vínculo INACTIVE en el catálogo existente. La vista efectiva debe permanecer sin cambios. El recibo de la reserva fija ambas huellas y la de la matriz. La huella de la operación y la de sus pruebas exigibles deben conservarse.

## Qué comprueba la matriz

El calificador de operaciones ejecuta las filas candidatas de una suite por medio de lf_run_strategy_matrix_suite_v1. Los inventarios de IG disponibles usan contratos de entrada diferentes. Sus casos carecen de probe_code y el evaluador devolvería UNKNOWN_PROBE_CODE. Se conservan intactos. TS-IG-OP-ADMISSION-V1 reúne las comprobaciones existentes de registro, contrato, pasos, jueces y disparadores. Su vínculo con la operación queda en CANDIDATO.

## Quiz Q11 de IG

La suite de #8647 conserva su identidad histórica. La sucesora `TS-IG-OP-ADMISSION-V2` conserva Q01 a Q10 y fija en Q11 ocho preguntas para cada uno de SCREEN, MODULE, PROCESS, FLOW y API. Usa `NATIVE_REVIEW`, `QUALITY_PACK`, `SAME_CONTEXT_NON_INDEPENDENT` e `independence_claimed=false`. El juez vigente evalúa en el mismo contexto. Un escritor técnico puede registrar esa decisión con trazabilidad propia.

El registro de V2 depende de la reserva y de las dos políticas inactivas de #8647. El Train comprueba sus huellas, crea una reserva acotada y deja el recibo `ig_quiz_receipt_sha256` en el manifiesto del actor. Verificar en PG17 aislado con `supabase/tests/lf_ig_quiz_admission_pg17.sql` dentro de la transacción de prueba tras el alta. Revertir y confirmar la conservación de los vínculos originales.

El vínculo queda en CANDIDATO. Antes de habilitarlo, la matriz y el finalizador deben consumir este modo para la revisión exacta sin invalidar otros consumidores. Diez resultados favorables deben dejar Q11 en REVIEW_REQUIRED. Verificar con G05 las evidencias de admisión, fuente vigente y vencida, aislamiento, rechazo de entregas inválidas, reparación, recibo único, reanudación y reversión. Un pase exige 40 respuestas y una sola decisión verificada para esa revisión. Una respuesta omitida o repetida bloquea el cierre. Un dictamen desfavorable impide el avance. Mantener la candidata inactiva ante deriva o desistimiento.

## Ensayo y reversión

En una transacción desechable PG17 sin TCP se usan el catálogo, la reserva, los disparadores, la vista, el calificador y la matriz con datos de prueba. Preparar ig_cases temporal y el contrato de #8643. Ensayar la declaración, su rechazo por repetición y la lectura sin efectos. Aplicar únicamente en esa sesión supabase/tests/lf_ig_admission_policies_pg17.sql. El archivo proyecta los vínculos y comprueba las cinco rutas sintéticas. La selección conserva todos los roles exigibles. Para uso funcional copia la versión elegida íntegra en PASS_POLICY. En calificación conserva los originales sin elegir una variante. Las dos políticas son el límite de esta revisión. Otras variantes requieren contrato, verificación de compatibilidad y calificación propios.

Con el catálogo de pantalla se esperan dos pasos de objeto ausentes y QUAL_FAILED. Al incorporar ambos pasos a la proyección se espera revisión pendiente. Verificar que una capacidad sin calificación bloquea antes del ticket. Revertir la transacción y comprobar ausencia de filas de ensayo. Los pasos de objeto y el cambio de admisión corresponden solo al ensayo.

Antes de una activación se requiere calificar la revisión completa, la oferta de la capacidad y el transporte autorizado. Preservar los pines de ejecuciones anteriores. Si se desiste después de la declaración, mantener las versiones sin activar, conservar el recibo y retirar la candidata por el carril gobernado. No borrar el historial.
