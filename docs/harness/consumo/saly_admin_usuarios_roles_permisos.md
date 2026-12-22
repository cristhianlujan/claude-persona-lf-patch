# SALY · Administración · Usuarios, roles y permisos

Paquete documental 2 de 3 · 22 de diciembre de 2026 · Frente 3. Candidato para Procesos y R2. No modifica identidades, perfiles, permisos ni reglas publicadas.

## Registro y alcance

En Supabase, `saly.nucleo_nodos` separa EMPRESAS y TESORERIA. Ningún nodo SALY tiene `pantalla_id` en el corte. La pantalla B2B-ADMIN-002 de `lf_ops.pantallas` está en PROPUESTA y pertenece a LF. Sus referencias de MFA e invitaciones no acreditan que SALY haya implementado esas funciones.

Las siguientes versiones proceden de `saly.nucleo_regla_versiones` y permanecen candidatas. Véanse [Tesorería](../../../supabase/migrations/20261126143501_lf_saly_nucleo_tesoreria_v1.sql), [D42 y D43](../../../supabase/migrations/20261201104857_lf_saly_nucleo_tesoreria_d42_d43_v1.sql) y [Carga masiva](../../../supabase/migrations/20261126052800_lf_saly_nucleo_carga_masiva_v1.sql).

| Referencia SALY | Decisión que debe conservar el mapa |
|---|---|
| TES-003 v1 | Administración gestiona altas, bajas y roles. Tesorería consume el permiso. |
| TES-002 v2, TES-068 v1 y TES-069 v1 · D-06 | Una identidad ordinaria no hereda acceso a otro portal. La excepción corresponde al superadministrador acreditado de SALY. |
| TES-058 v1 · D-42 | Consulta visualiza. Operador además abona, rechaza y carga archivos. Jefe agrega configuración bancaria, reaperturas y reconsideración. Evaluar el permiso efectivo por acción. |
| TES-023 v2 y TES-094 v2 | Una persona con todos los permisos requeridos puede gestionar y confirmar un abono. No extender automáticamente el Checker de B2B. |
| CMO-022 v1 · D-24 | Si falta Checker, la empresa solicita el cambio a SALY. La vinculación operativa sigue pendiente. |
| TES-095 y TES-096 v1 | La reapertura requiere permiso y saldo del máximo parametrizado. El rol por sí solo no basta. |
| RGL-013 v1 · SALY-DEC-56 | Para crear una excepción o un saldo extraordinario se exige permiso específico, identidad, motivo, alcance y evidencia. El rol no acredita ese permiso. |

## Catálogo inicial por portal

Fuente complementaria del dueño, `ADENDA_DECISIONES_NEGOCIO_SALY_2026-11-24_v4.0.md`, §§5 y 9 ter. Login identifica a la persona. Cada portal debe resolver por separado su autorización.

| Portal | Perfil o acción | Límite de evidencia |
|---|---|---|
| Administración | Altas, bajas y asignación de roles. Soporte se propone como perfil interno. | D-27 es una decisión técnica reversible sin probar. No crea otro portal ni atribuye permisos a Soporte. |
| Empresas | Solicitar cambio de perfil cuando falta Checker. | CMO-022 no autoriza al solicitante a concederse el permiso. |
| Tesorería | Consulta, Operador y Jefe según TES-058. Confirmar y reabrir requieren comprobar la acción. | No heredar permisos del portal Empresas. |
| Colaboradores | Acceso separado por identidad y portal. | No se acreditó un catálogo de roles de este portal. |

## Contrato propuesto

**Entrada.** Pedido SALY, actor que administra, usuario afectado, portal, empresa cuando aplique, acción, rol de referencia, permisos efectivos y evidencia de asignación previa.

1. Separar la identidad del usuario de sus asignaciones. Identificar portal y empresa sin inferirlos del correo.
2. Para alta, cambio o baja, presentar el estado anterior y la diferencia solicitada. Separar el perfil base de las excepciones por acción.
3. Contrastar el resultado para el portal afectado y para otro portal de control. Para la baja, comprobar por separado las demás asignaciones.
4. Devolver la matriz anterior y propuesta, diferencias por acción, fuente de autoridad y motivos no resueltos. No ejecutar el cambio desde este paquete.

| Prueba para Procesos | Resultado esperado según las candidatas |
|---|---|
| Usuario ordinario con acceso únicamente a EMPRESAS | No obtiene acceso a TESORERIA por compartir correo. |
| Operador sin permiso de confirmar | El rol no autoriza la confirmación. |
| Permisos completos de gestión y confirmación | Tesorería no requiere por defecto una segunda persona. |
| Reapertura con permiso y máximo agotado | No reabrir. Informar el límite vigente. |
| Operador solicita un saldo extraordinario sin permiso específico | Rechazar aunque tenga rol operativo. Mostrar los requisitos faltantes de RGL-013. |
| Empresa sin Checker | Derivar el cambio a SALY. No concederlo por defecto. |

**Pendientes.** Confirmar quién asigna y revoca por portal, la precedencia de permisos en conflicto y el efecto de una baja sobre sesiones abiertas. La matriz es un entregable de análisis. R2 debe citar el juicio y el recibo de cada versión antes de marcarla publicada. Revertir una propuesta recuperando la matriz anterior, sin borrar el historial.

## Procesos · SALY · 22 de diciembre de 2026

`EXEC-PROFILE-GATE2-0D02B57F4363FBFC46DE9AF2` · COMPLETED · 11/11 pasos con evidencia. Entrada #6640, [mapa y validación](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6655), revisión #6661 y [cierre](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/51009090640). PASS_REVIEWED_CURRENT_CONTEXT con el mismo productor y sin llamada adicional. Resultado documental, sin publicación de reglas.

| Decisión | Continuación | Devolución con motivo |
|---|---|---|
| AMBITO | Vínculo y autoridad acreditados en ese portal y empresa | Si falta cualquiera, documentar el alcance ausente y excluir la asignación |
| ACCION | Acción acreditada dentro de límites | Acción sin permiso o fuera de límites, devolver con motivo |

Casos previstos para revisión, sin ejecución operativa.

- Cambio autorizado dentro del portal → Documentar diferencia y evidencia.
- Consulta solicita ajuste sin permiso → Observar ACCION.
- Identidad en otra empresa → Observar AMBITO.
- Repetición del alta → Comparar con asignación previa, sin duplicar.
