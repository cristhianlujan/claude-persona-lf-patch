# LF_PROCESS_FLOW_MAP v0.1

Estado: CANDIDATO / READ_ONLY / NO_HABILITADO; LF únicamente.

## Purpose
Documentar un mapa AS-IS de un proceso LF con base en definiciones canónicas, no en una secuencia inventada de pantallas. Entregar transiciones, permisos, controles y vacíos trazables al consumidor de diagnóstico de controles.

## Activation
Cuando se solicita mapear un proceso LF y existen fuentes de pantallas y transiciones autorizadas, con revisión verificable. No seleccionar para cambiar un estado, política, deuda, pago, permiso, o definir TO-BE.

## Procedure
1. Resolver negocio y ámbito exacto, obtener fuentes por lectura gobernada; rechazar otro negocio o mutación.
2. Verificar referencias y revisión; si faltan datos devolver NEEDS_SOURCE_CONTEXT. No interpretar el orden de pantallas como transición.
3. Normalizar cada transición con origen, destino, acción, permiso, comentario, idempotencia, auditoría y estado de definición. Conservar cada fila sin excluir excepciones.
4. Entregar vistas de pantalla y perfiles permitidos por separado. Un perfil permitido no es responsable operativo. No inferir persona ni ejecución.
5. Etiquetar fuente candidata/propuesta como diseño no probado; no certificar producción ni cumplimiento.
6. Retornar mapa, incidencias y referencias al criterio de análisis de brechas. El consumidor controla el handoff.

## Boundary
Solo metadatos LF. No PII, parámetros financieros, escrituras, activación, promoción, decisiones de producto, ni efectos. Los ejemplos/fixtures son ensayo local, no A08. La invocación real requiere catálogo, descriptor CURRENT y asociación autorizada, más resolución de origen por el servicio, no confiar en evidencia enviada por el cliente.

## Outcomes
MAP_READY_WITH_FINDINGS, MAP_READY, NEEDS_SOURCE_CONTEXT, BLOCKED_SCOPE, RETURN_TO_WORKER. No convertir un hallazgo en éxito productivo.

