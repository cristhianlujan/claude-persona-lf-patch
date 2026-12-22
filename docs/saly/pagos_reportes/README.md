# SALY Empresas · Pagos y Reportes

Corte documental del 22/12/2026. El negocio procede de cada pedido. Procesos describe propuestas para revisión funcional. Sus resultados no acreditan que las pantallas estén publicadas ni que las pruebas de producto se hayan ejecutado.

| Módulo | Pedido, RAW y revisión en GitHub | Ejecución de Procesos | Evento de admisión | Estado |
|---|---|---|---|---|
| [Pagos](Pagos.md) | #6643 → #6658 → #6662 | EXEC-PROFILE-GATE2-33674D5A91878D0BCEB6E0F2 | 23465 | COMPLETED 11/11 |
| [Reportes](Reportes.md) | #6644 → #6663 → #6666 | EXEC-PROFILE-GATE2-72044494AE9EB3891563236A | 23480 | COMPLETED 11/11 |

## Recorrido de auditoría

1. Leer las decisiones originales enlazadas en cada ficha. Comparar con Referencias.json, lectura de saly.nucleo_regla_versiones de 13 candidatas con versión y hash de versión. TES-080 v1 descartada se excluye. Ninguna fila de referencia se propone de nuevo.
2. Pagos.json y Reportes.json conservan la salida de cada perfil con decisiones, excepciones, reversión y cinco escenarios por módulo. Validación local con esquema y evaluador de process_architect, revisión en el mismo contexto sin independencia declarada. Comparar cada objeto con el RAW del paso execute_profile mediante SHA-256 de JSONB textual UTF-8.

| Salida | SHA-256 de JSONB |
|---|---|
| Pagos | eec6c515aeb1b9a3a8cfc5ee94dce2fa2ecbcf801fe049c2dee4c903eeef0d10 |
| Reportes | aeed5f9a5f631fb5e92528145d545ebd8961783fdbbf6f1ede2aa896bcee4c33 |

3. Altas.json es preparación para #6588. Dos propuestas de alcance, con códigos tentativos y pruebas booleanas. HOME-D08 limita el portal. D-03 añade la selección de entrada que no describe TES-084. D-36 se cubre por referencia a TES-043 y TES-047. Sin revisiones de versiones existentes. No enviar hasta resolver los pendientes de cada fila. Si hay equivalencia, citarla y retirar la propuesta. Las altas nuevas mantienen versión esperada cero y hash nulo.
4. Verificar los archivos desde esa carpeta con `sha256sum -c SHA256SUMS`. Las huellas de archivo incluyen formato. No sustituyen las de JSONB ni las del paquete de una revisión. Sin cambios de web, datos de negocio ni infraestructura.
