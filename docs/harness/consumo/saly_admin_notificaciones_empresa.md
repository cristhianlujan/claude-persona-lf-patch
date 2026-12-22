# SALY · Administración · Notificaciones por empresa

Paquete documental 3 de 3 · 22 de diciembre de 2026 · Frente 3. Propuesta para Procesos y formalización por R2. Sin envío de mensajes, habilitación de canales ni cambios de configuración.

## Superficies y autoridad

La versión 1 de SALY-TES-091 describe dos superficies. En Administración, la pestaña de la empresa mantiene la configuración. La pantalla global de Notificaciones permite consultarla. En `saly.nucleo_nodos` no hay identificadores de pantalla vinculados y no se acreditó una tabla operativa de destinos por empresa. El inventario registra el contrato candidato, no una interfaz desplegada.

| Referencia en saly.nucleo_regla_versiones | Alcance comprobado |
|---|---|
| SALY-TES-090 v1 y SALY-TES-091 v1 · D-08 | Solo SALY configura cada empresa, incluida la copia oculta a otro correo. La empresa no edita. La consulta global no escribe. |
| SALY-TES-031 v1 | Un rechazo se comunica al colaborador y al administrador de la empresa. |
| SALY-TES-019 v2 | Cada cierre por cruce masivo genera y envía un voucher con el formato individual de TES-027 v2. |
| SALY-MAB-034 v1 | Un fallo de webhook no modifica el resultado financiero ni permite repetir el abono. |
| SALY-TES-052 v1 | Propuesta técnica sin probar sobre trazabilidad, idempotencia y reintento. Cita TES-098, ausente del catálogo consultado. No asumir su contenido. |

Fuentes del repositorio para cotejo con el registro de versiones de Supabase. Véanse [Tesorería](../../../supabase/migrations/20261126143501_lf_saly_nucleo_tesoreria_v1.sql), [revisión](../../../supabase/migrations/20261130185540_lf_saly_nucleo_tesoreria_revision_v1.sql) y [Motor de Abonos](../../../supabase/migrations/20261201014715_lf_saly_nucleo_motor_abonos_d41_v1.sql).

La adenda `ADENDA_DECISIONES_NEGOCIO_SALY_2026-11-24_v4.0.md`, §7, distingue la decisión D-08 de dos propuestas técnicas sin probar. El dueño confirmó la autoridad exclusiva de SALY, la pestaña por empresa y la consulta global. Que esa pestaña sea el único canal posible de edición y el detalle de la auditoría de cambios siguen como propuestas.

## Recorrido para revisión

**Entrada.** Empresa, actor SALY, evento, referencia de solicitud, versión de configuración y destinatarios por función. Usar referencias de prueba al presentar casos, sin direcciones reales.

1. Identificar la empresa y la fuente del cambio. Comparar la configuración anterior y propuesta, incluida la copia oculta cuando corresponda.
2. Verificar que la consulta global refleja la configuración de esa empresa sin exponer la edición. Comprobar otra empresa como control.
3. Para cada evento, separar la decisión financiera del resultado de entrega. No inventar el destinatario si la configuración falta.
4. Entregar una matriz empresa–evento–destinatario, origen de cada valor, discrepancias y evidencia del resultado. Un reintento de entrega no vuelve a ejecutar la operación financiera.

| Caso de aceptación | Resultado que debe demostrarse |
|---|---|
| Empresa intenta editar o se intenta escribir en la consulta global | La configuración no cambia. Identificar al administrador SALY como responsable. |
| SALY cambia la copia oculta de A | La consulta de A refleja el cambio y B conserva su valor anterior. |
| Rechazo de una solicitud | Se distinguen el colaborador y el administrador de esa empresa. |
| Falla de entrega posterior al abono | Se conserva el resultado financiero. El incidente pertenece a la entrega. |
| Falta un destino o se repite un evento | Documentar la excepción. No asumir un canal alternativo ni declarar entrega. |

**Pendientes para R2.** Aclarar la referencia TES-098, acreditar el origen de destinatarios y definir el tratamiento de configuración ausente, los canales, plazos y límites de reintento. No iniciar una espera operativa. Para corregir la propuesta, comparar la versión anterior y restituir sus referencias sin reenviar mensajes. El juicio y la publicación requieren evidencia separada.

[Adenda v4.2 §7, D-08](https://docs.google.com/document/d/1hXEEO2BoPpCdvVlrhwuVn3mLs16OBOeG/edit?usp=drivesdk&ouid=108327621156335707815&rtpof=true&sd=true). Solo SALY configura las notificaciones por empresa, incluida la copia oculta. La vista global es de consulta. La edición exclusivamente desde la pestaña y el detalle de auditoría figuran como supuestos sin probar.

## Procesos · SALY · 22 de diciembre de 2026

`EXEC-PROFILE-GATE2-AB5691F2E8B8784EAC4CAD19` · COMPLETED · 11/11 pasos con evidencia. Entrada #6641, [mapa y validación](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6659), revisión #6664 y [cierre](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/51009394666). PASS_REVIEWED_CURRENT_CONTEXT con el mismo productor y sin llamada adicional. Resultado documental, sin publicación de reglas.

| Decisión | Continuación | Devolución con motivo |
|---|---|---|
| AUTORIDAD | Operador autorizado para esa empresa y acción | Sin permiso de edición conservar vista de consulta y documentar motivo |
| ALCANCE | Cada destino está respaldado por empresa y evento | Ante destino ajeno o fuente incompleta excluir envío y escalar la diferencia |

Casos previstos para revisión, sin ejecución operativa.

- Rechazo con destinatarios acreditados → Documentar aviso a ambas partes.
- Consulta intenta editar → Observar AUTORIDAD.
- Copia oculta de otra empresa → Observar ALCANCE.
- Webhook repetido → Conciliar entrega, sin repetir abono.
