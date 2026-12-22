# Matriz de competencias

Una competencia está demostrada solo con una ejecución real y su revisión. Hoy todas tienen, como máximo, prueba local con ejemplos escritos a mano.

| Competencia | Qué debe demostrar | Caso | Estado |
|---|---|---|---|
| Saber qué es una fila | Evita totales inflados | Reporte y abono SALY | Prueba local |
| Ver lo que falta | Encuentra filas excluidas y vacíos | Reporte | Prueba local |
| Fechas | Corte del día y vigencias reales | Reporte | Prueba local |
| Saldo simultáneo | Exige reserva; no confía en una clave única | Abono SALY | Prueba local |
| Movimiento interrumpido | Trata la falta de respuesta como resultado incierto | Abono SALY | Prueba local |
| Corrección después del cierre | Movimiento nuevo que apunta al original | Abono SALY | Prueba local |
| Saldo reconstruible | Repite el cálculo a una fecha | Abono SALY | Prueba local |
| Conciliación | Cuadra con una fuente externa | Abono SALY | Prueba local |
| Reversa y datos actuales | Prueba con filas actuales, nuevas y al deshacer | Portal de ejemplo | Prueba local |
| Volumen y rendimiento | Lee un plan de ejecución con datos reales | Pendiente | Sin probar |
| Migración con datos | Paso de lo actual a lo nuevo sin perder escrituras | Pendiente | Sin probar |

## Quién concluye sobre cada tema
Los perfiles comparten la evidencia y cada conclusión tiene un solo responsable.

| Tema | Procesos | Datos | Seguridad | Agente de Programación |
|---|---|---|---|---|
| Regla de negocio | **Concluye** | Aporta datos que la contradicen | Aporta el riesgo | Aporta dónde se aplica |
| Integridad y conteos | Define el resultado esperado | **Concluye** | Aporta el abuso posible | Aporta quién escribe |
| Permiso real | — | Calcula qué puede hacer cada rol | **Concluye** si debe poder | Aporta accesos del código |
| Quién autoriza | Define el paso del proceso | Aporta quién lo hizo | **Concluye** | Aporta dónde se valida |
| Separación entre empresas | Define el alcance | Aporta cómo se separan las filas | **Concluye** | Aporta dónde se filtra |
| Dos operaciones a la vez | Define cuál debe ganar | **Concluye** cómo se garantiza | Aporta el abuso | Aporta los puntos de entrada |
| Auditoría | Define la necesidad | Aporta conservación e integridad | **Concluye** qué se registra | Aporta dónde se genera |

Si dos perfiles no coinciden, queda un `disagreement` abierto y A9 no se cierra. Nadie elige por votación.
