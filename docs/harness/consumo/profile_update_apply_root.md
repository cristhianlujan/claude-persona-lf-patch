# PROFILE_UPDATE_APPLY · destino registrado

El invocador del perfil envía target_code y target_path por la vía gobernada. Edge aporta el contexto verificado. No se acepta contexto de confianza del cliente.

Si lf_activos.ruta_esperada apunta a profiles/<slug>/SKILL.md, enviar exactamente ese archivo. La raíz entregada a la hija es profiles/<slug>. Si identifica una carpeta, enviar un archivo de esa carpeta. El prefijo se compara literalmente y se rechazan segmentos . y ..

Ante SKILL_TARGET_NOT_OWNED_BY_PROFILE, releer el activo vigente y corregir el destino en el mismo padre. No abrir otra ejecución si ya existe una hija. Verificar la raíz en server_trust_context.target_root_path y el blob inicial antes de escribir. Se mantienen las decisiones de autoridad, autoactualización, Router y publicación por Train.

## Mantenimiento del perfil

En PROFILE_UPDATE, ACT-0001 devuelve la operación ACTUALIZACION_PERFIL_LF con adapters vacío. El Router no invoca adaptadores ni autoriza escrituras. La operación conserva sus requisitos de autoridad, contratos y políticas.

La inspección sigue mostrando los vínculos. La ejecución y el refresco conservan la comprobación de runtime. Ante BLOCK_ADAPTER_RUNTIME_NOT_AUTHORIZED, revisar el alcance y la autorización del adaptador antes de ejecutar. No usar una actualización para ejecutar el perfil.
