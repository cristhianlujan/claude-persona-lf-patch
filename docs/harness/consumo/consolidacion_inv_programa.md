# INV · Declaración de programa por etapas

## Contrato y alcance

`program_spec(config)` de `sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/program_continuity.py` · versión compatible. Consumidores: verify_program_stage y el lector de continuidad de PASE. Sin programa ni predecesores devuelve None. Con declaración válida devuelve el programa normalizado, closes_stage por defecto false y predecesores ordenados por exit_comment_id. No consulta GitHub, consume reservas, decide políticas ni concede autoridad. G05 precede a toda lectura del plan.

Se depreca la interrupción en el primer campo inválido de este lector. Se preservan predicados, límite y orden de los dos códigos principales. La lectura de recibos, los permisos y las reglas de recuperación quedan fuera. No se agregan estados ni tiempos de espera.

| Entrada o error | Acción |
|---|---|
| PROGRAM_PREDECESSOR_WITHOUT_PROGRAM | Declarar program o retirar predecessors. |
| PROGRAM_SPEC_INVALID | Usar plan_path relativo sin segmentos padre, plan_ref de 40 hex minúsculas, plan_sha256 de 64, stage_id válido y solo el booleano opcional closes_stage. |
| PROGRAM_PREDECESSOR_INVALID | Usar lista acotada por MAX_PREDECESSORS, con exit_comment_id entero positivo único y receipt_sha256 de 64 hex minúsculas. |

Ejemplo válido en Python: `program_spec({"program":{"plan_path":"plan.json","plan_ref":"a"*40,"plan_sha256":"b"*64,"stage_id":"S1"}})`. Una referencia y digest mal formados junto con un segundo comentario repetido y su digest inválido producen cuatro fallos. El consumidor anterior puede seguir capturando RuntimeError y leyendo el primer código. El consumidor detallado lee `exc.failures` con domain, code y detail.action. Un objeto de tipo inválido no se desreferencia y una lista excesiva se rechaza sin recorrerla. El reporte común escribe JSON solo si se configura LF_VALIDATION_REPORT_DIR.

## Prueba y reversión

PASE ejecuta test_program_budget_in_external_pase_port con el contenedor PG17 aislado. Declara una etapa inicial y otra con predecesor. El caso inválido debe fallar antes de la lectura externa. Tras la admisión válida se carga el lector de la base del PR en el directorio temporal y se vuelve a verificar el mismo programa. Exigir igual material, admisión idempotente sin comentario adicional y dos intentos heredados en PG17. La prueba continúa con el lector candidato, tercer intento revalidado y cuarto denegado. Los comentarios de GitHub son simulados. La admisión y el presupuesto se verifican en PG17.

Para revertir por Train restaurar el lector y el ensayo del lote en un PR de reversión conservando cambios posteriores. No se revierte el libro de intentos ni se reinician operaciones. Ante diferencias descartar el candidato y mantener la revisión vigente. La evidencia histórica continúa en Git y en #6045.
