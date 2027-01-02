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

La revisión independiente obligatoria exige contrastar la fuente y la identidad de cada ámbito, el comportamiento con datos vigentes y vencidos, la exclusión de entregas inválidas, la reparación, la unicidad del recibo y la reanudación. Diez comprobaciones deterministas favorables deben dejar QUAL_QUALIFYING con Q11 en REVIEW_REQUIRED. La revisión debe seguir el contrato vigente con evidencia tipada, evaluador independiente del productor y revisión exacta. Un recibo de matriz no sustituye el juicio de producto.

## Ensayo y reversión

En una transacción desechable PG17 sin TCP se usan el catálogo, la reserva, los disparadores, la vista, el calificador y la matriz con datos de prueba. Preparar ig_cases temporal y el contrato de #8643. Ensayar la declaración, su rechazo por repetición y la lectura sin efectos. Aplicar únicamente en esa sesión supabase/tests/lf_ig_admission_policies_pg17.sql. El archivo proyecta los vínculos y comprueba las cinco rutas sintéticas. La selección conserva todos los roles exigibles. Para uso funcional copia la versión elegida íntegra en PASS_POLICY. En calificación conserva los originales sin elegir una variante. Las dos políticas son el límite de esta revisión. Otras variantes requieren contrato, verificación de compatibilidad y calificación propios.

Con el catálogo de pantalla se esperan dos pasos de objeto ausentes y QUAL_FAILED. Al incorporar ambos pasos a la proyección se espera revisión pendiente. Verificar que una capacidad sin calificación bloquea antes del ticket. Revertir la transacción y comprobar ausencia de filas de ensayo. Los pasos de objeto y el cambio de admisión corresponden solo al ensayo.

Antes de una activación se requiere calificar la revisión completa, la oferta de la capacidad y el transporte autorizado. Preservar los pines de ejecuciones anteriores. Si se desiste después de la declaración, mantener las versiones sin activar, conservar el recibo y retirar la candidata por el carril gobernado. No borrar el historial.

## Prueba de vinculación en el portador PG17 de PASE

Las altas #8643 y #8647 dejan el contrato sucesor y la matriz en estado candidato.
La operación efectiva de pantalla continúa con sus dos pasos originales.

En una revisión que cambie el caso Python de vinculación, el portador existente
`nucleo_ci/run_pg17.py` selecciona la migración de lectura de objetos de #8638
y prepara una base PG17 desechable. La prueba utiliza identidades ficticias.
Para cada uno de MODULE, PROCESS, FLOW y API verifica la entrada protegida,
el reintento con el mismo recibo, el rechazo de plan o revisión ajenos,
la selección de la interfaz fijada y la denegación de consumo sin calificación.
También exige rechazo de un ticket vencido, ausencia de recibos de calificación
y preservación de la definición y los permisos de la sobrecarga de pantalla.

En el trabajo PASE del HEAD exacto, comprobar que se ejecutó el paso de PG17
y que figura `IG_OBJECT_BINDING_PG17_PASS scope=FIXTURE_ONLY qualification=HELD`.
Un paso omitido o con `NUCLEO_CI_NOT_APPLICABLE` carece de esa evidencia.
El resultado de aislamiento no acredita fuentes de producto, autorización de
escritura, activación de la capacidad ni la revisión independiente Q11.
