# D06: referencias de origen del productor por RUN (candidato aislado)

## Alcance autorizado
- Consumidor MODULO.D06, productor vigente ci_wait_age_seconds, LF_CI_WAIT_AGE_V1 (campos aditivos).
- Reutiliza el resolver privado existente y la prueba de calificación/activación de Component Registry PG17. No endpoint, grant, credencial, tabla, nuevo workflow, Router, publicación ni efecto.
- El candidato se instala exclusivamente dentro de una transacción desechable y se revierte. No habilita el transporte real en producción. No modifica el readback de Creator.
- Fuente: private.lf_component_activations_v1, public.lf_qualification_receipts y manifiesto lf_component_activation_readback_v1 de Train completado; los IDs y SHA-256 son referencias para resolver la evidencia, no nuevos recibos. Los valores de la prueba provienen del replay de las migraciones reales de calificación/activación; los RUN/exec/step son fixtures explícitos.

## Contrato y criterios
1. El pin debe ser CURRENT y válido mediante los controles existentes; resolver y contrato/digest exactos. La activación histórica por sí sola no es CURRENT.
2. Una referencia transporta el triple execution_id, step_id, run_id y hash de la transición D06 verificada, IDs de calificación y activación, Train y suite, hash de las fuentes y digest del conjunto. No toma esos hashes como recibos nuevos ni confunde integridad con autoridad.
3. Recibos sólo se referencian si las fuentes exactas, los Train COMPLETED, prueba normalizada y manifest de activación coinciden. El valor original y su semántica unknown/no efecto se conservan; falta de source_refs implica evidencia de transporte ausente, no autorización. El consumidor final debe exigir referencias revalidadas.
4. Pruebas PG17: vínculo exacto; fuentes/digest; ejecución/step/RUN ajenos; digest manipulado; manifest obsoleto/ausente; transición inválida; Train incompleto; Creator sin cambio; rollback. La prueba no sustituye G05, el PASE ni el juez vigente. G05 de la observación (ci-run-observation/v1) se mantiene previo a evaluación; no se declara un nuevo tipo de evidencia acreditado.
5. La resolución en vivo por carrier de D06 y la sucesión/consumo normativo tienen candidaturas separadas; un PASS de este lote no prueba que D06 haya abandonado LEGACY ni consume un RUN real.

## Reparación
Si falla CURRENT/pin, corregir la cadena legítima del registro. Si falla el vínculo, recuperar la misma transición y RUN sin inventar datos. Si falta prueba/Train, recuperar el recibo vigente por fuente autorizada. Si falla compatibilidad/rollback, restaurar la definición y ejecutar de nuevo el carrier PG17 existente.
