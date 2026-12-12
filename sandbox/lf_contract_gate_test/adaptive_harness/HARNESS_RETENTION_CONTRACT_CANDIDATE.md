# Persistencia mínima y retención de Harness — candidato

Estado: candidato de sandbox; no activa limpieza ni autoriza borrar. Reutilizar el procedimiento operativo de retención existente y su patrón dry-run/apply/readback. El procedimiento vigente no cubre las tablas Harness; su ampliación requiere gobernanza y validación propias, sin otro scheduler ni catálogo.

## Contrato de persistencia

- Una ejecución nueva tiene un identificador canónico, revisión, estado, tiempos y checkpoint de recuperación. Reanudar o reparar mantiene ese identificador; registra un intento nuevo, no otro RUN.
- Reutilizar el registro de ejecución, pasos e intentos, ledger de evidencia, pins y recibos de transición existentes. No duplicar contenido: referenciar fuente, revisión, hash verificable y autoridad. Conservar el mínimo material indispensable para reproducir y recuperar, no sólo un hash sin objeto disponible.
- La evidencia de un run de CI/transportes de ensayo no equivale a un RUN cognitivo persistido por un recorder autorizado.
- Consolidar al cierre un resumen compacto de resultados, intentos, reutilización, errores, métricas observadas, evidencia crítica y aprendizaje; preservar aprobaciones, material necesario para auditoría y dependencias activas. Desconocido no equivale a cero.
- Los elementos de tránsito (claim, colas y checkpoints reemplazables) son temporales. Un resultado exitoso no requiere duplicar logs completos. Conservar detalle necesario de fallos, discrepancias y auditorías según política vigente.
- Resolver la política de retención por clase de dato, riesgo, dependencia, entorno, versión y autoridad. Sin política vigente, conservar. No fijar días, cuotas ni identificadores de corridas en lógica.

## Cierre y depuración

Resolver cierre canónico y ausencia de leases, dependencias, recuperaciones, referencias de auditoría y retenciones obligatorias. Un claim SUPERSEDED no acredita cierre del RUN. El retiro gobernado requiere readback de su archivo y protección histórica. Consolidar y verificar resumen/recibos antes de proponer candidatos. Ejecutar inventario read-only, fijar el lote exacto y la política, revisar impacto; solo la autoridad de limpieza vigente puede aplicar, con readback de conteos, bytes y digest del lote y comprobación de integridad. Separar espacio lógico de recuperación física; no ejecutar VACUUM FULL ni cambios de cron como parte de este candidato.

El archivo `harness_retention_readback_candidate.sql` clasifica tránsito, no decide plazos ni elegibilidad para eliminación. REVIEW_CLOSED_TRANSIT sólo abre revisión; no concede autoridad. Antes de extender el procedimiento oficial, verificar también referencias lógicas, no sólo FK, y recuperación de evidencia. No borrar RUN ni intentos por el mero estado de cola.

El inventario de lectura conserva el hash de observación y el hash del lote revisable con sus identificadores ordenados; no escribe un registro adicional. Un cambio de identidad, estado o cronología invalida la comparación. La cronología incompleta o contradictoria se preserva. Sin candidatos revisables se emite la acción `PRESERVE_TRANSIT_AND_CONTINUE_ELIGIBLE_WORK`; con candidatos, `RESOLVE_EXISTING_RETENTION_POLICY_AND_DEPENDENCIES`. Ninguna salida autoriza eliminación ni cierre del Harness.
