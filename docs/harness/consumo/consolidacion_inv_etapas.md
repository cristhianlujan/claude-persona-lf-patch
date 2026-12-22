# INV · Lectura de un plan por etapas

## Contrato compatible de load_plan(receiver, spec)

Se retira el corte al primer error estructural de las etapas. El [lector de declaraciones](consolidacion_inv_programa.md) y el lector del plan usan el mismo ValidationReport. Los dos consumidores son la verificación inicial de etapa y la relectura previa a consumir un predecesor. El permiso se limita a leer el archivo fijado. No se modifica la admisión, clasificación de fallos, presupuesto ni autoridad.

**Entrada.** receiver aporta el repositorio y la lectura GitHub. spec procede de program_spec y fija ruta, commit, digest y etapa. El lector comprueba el archivo y su digest antes de interpretar JSON. Recorre las etapas para indexar identificadores y después resuelve dependencias, incluidas las referencias hacia adelante. Tiempo lineal en etapas y referencias, una lectura remota por llamada.

**Salida.** Diccionario de etapas por ID. Un plan con `B` dependiente de `A` es válido aunque `A` aparezca después. Ante errores estructurales se conserva el primer código en RuntimeError y el detalle se consulta en `exc.failures` con domain, code y detail.action. La variable opcional LF_VALIDATION_REPORT_DIR conserva el comportamiento de escritura local de la herramienta común.

| Código | Acción |
|---|---|
| PROGRAM_PLAN_UNREADABLE | Comprobar ruta, acceso y contenido base64 de la revisión fijada. |
| PROGRAM_PLAN_DIGEST_MISMATCH | Volver a cotejar el archivo y la referencia autorizada antes de interpretar las etapas. |
| PROGRAM_PLAN_INVALID | Corregir el JSON o los dominios indicados. Usar una lista no vacía de etapas, IDs de texto únicos y listas de referencias a IDs declarados. |
| PROGRAM_STAGE_UNKNOWN | Seleccionar una etapa declarada en el plan. |

**Ejemplo negativo.** Dos etapas con el mismo ID, una dependencia sin tipo de texto, otra inexistente y una etapa solicitada ausente producen cuatro hallazgos en la misma lectura. Una estructura no legible no se recorre. Se mantienen las reglas previas, sin exigir orden topológico ni imponer un modelo nuevo.

## Ciclo de vida y reversión

PASE ejecuta test_program_budget_in_external_pase_port con PG17 aislado y lecturas GitHub simuladas. Antes de admitir al sucesor, el caso inválido debe generar los cuatro dominios con una lectura y sin reservar. Tras admitir el programa válido, el ensayo vuelve al lector de la base del PR y verifica el primer error del plan, la misma etapa válida, la admisión idempotente y los dos intentos heredados en PG17. La revalidación posterior conserva el límite del presupuesto.

Ante diferencias, conservar la versión anterior y revisar el primer dominio divergente. Para revertir por Train, restaurar únicamente los cambios del lote en program_continuity.py y test_pase_recovery.py. La revisión anterior permanece en Git. Sin cambios de esquema, activación, perfiles ni recibos históricos.
