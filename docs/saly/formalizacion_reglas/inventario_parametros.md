# SALY · Inventario de parámetros

Corte 22/12/2026. Propuesta documental. Sin efectos. El diagnóstico de Procesos y su recibo se detallan al final.

## Fuentes y alcance

[12_Homologacion_Parametros_Onboarding_SALY.md](https://docs.google.com/document/d/1xauDwGTB6epKv2jlOU6ckQoKHbk7sk3u/edit?usp=drivesdk&ouid=108327621156335707815&rtpof=true&sd=true) · [SALY_Tesoreria_v0.4_CERRADAS.md](https://docs.google.com/document/d/1iVlfbfcd1KZ3FGlW0-7xVD0l8tluYOes/edit?usp=drivesdk&ouid=108327621156335707815&rtpof=true&sd=true) · [SALY_Motor_Abonos_19_observaciones_respaldo_2026-12-03.md](https://docs.google.com/document/d/1S0TyZXLAtcYkYznnrWDH1xKi0CQT1AYk/edit?usp=drivesdk&ouid=108327621156335707815&rtpof=true&sd=true)

Supabase de SALY, lectura reproducible en el SQL inferior. Prevalece el inventario actual frente al corte anterior de Drive. Referencias existentes de saly.nucleo_regla_versiones, todas CANDIDATA v1. No volver a darlas de alta.

|Código|Autoridad|Criterio existente|
|---|---|---|
|SALY-TES-074|TES-ABONO-20261123|La tarifa informada para Niubiz débito por tarjeta es 0,75% del monto, mínimo S/ 0,35 y máximo S/ 3,00, sin IGV; es un dato de configuración modificable, no lógica fija.|
|SALY-TES-075|TES-ABONO-20261123|La tarifa informada para Niubiz Yape por código de aprobación es 2% del monto, sin IGV; dato de configuración modificable.|
|SALY-TES-076|TES-ABONO-20261123|La tarifa informada para Ligo por CCI es S/ 1,70 por abono, sin IGV; dato de configuración modificable.|
|SALY-TES-077|TES-ABONO-20261123|La tarifa informada para Alfin Fintech por CCI es S/ 1,80 por abono, sin IGV; dato de configuración modificable.|
|SALY-ONB-030|ONB-20261130-FINAL|Consumir config_global SALY vigente REAL, tipo/unidad/autoridad/alcance correctos; no constantes ni defaults ni duplicados, no importar LF/Overall. Ausente/inválido bloquea operación dependiente, no crear valores pendientes.|
|SALY-TES-096|D-37|Bloquear una nueva reapertura cuando se alcanzó el máximo configurado por solicitud (valor inicial 2). No fijar el máximo en lógica de aplicación.|
|SALY-MAB-009|MAB-D41-20261130|Un administrador actualiza tarifas y bancos habilitados; el motor solo consume la versión publicada.|
|SALY-TES-056|D-42-D43-TES|Cruzar uno a uno por número de operación, monto y fecha. ITF, mantenimiento y comisiones bancarias propias del banco son gasto bancario, en lista configurable, y no cuentan como descuadre. Lo que no cruza queda como excepción; cerrar el día solo al resolverlas. Abono complementado se concilia según TES-100. Resultados contradictorios de proveedores se etiquetan exactamente Discrepancia, término compartido con el Motor según D-43.|
|SALY-TES-058|D-42|Perfiles base: Consulta solo visualiza; Operador abona, rechaza y carga archivos; Jefe todo lo anterior más configurar bancos, reabrir abonos y bandeja de reconsideración. Los permisos se ajustan por acción desde Administración; no exigir segunda persona según D-05. El perfil base no sustituye permiso efectivo; TES-095 y 023 siguen vigentes.|

## Proceso propuesto y pantallas

1. Consulta con permiso de lectura en el ámbito solicitado abre el listado. Sin permiso, denegar y solicitar acceso en Administración. TES-058 describe Tesorería, no otorga acceso global.
2. Analista fija fecha de corte, cruza ámbito y clave con el catálogo de dueños, ordena vigencias y distingue historia de versión aplicable. INV-001 controla el recuento.
3. Responsable revisa dueño, habilitación de edición y fuente. INV-002 separa pendientes. Una fila incompleta sigue visible como hallazgo, sin habilitar uso operativo.
4. Entregar listado conciliado con fecha, historial y excepciones. Actualizar el corte tras cualquier corrección.

Existentes como nodos de consumo, sin acreditar interfaz administrativa desplegada, ONBOARDING (ONB-030), MOTOR_ABONOS (MAB-009), TESORERIA_CONCILIACION (TES-056). Diseñar listado por dueño y corte (INV-001), detalle de historial y permisos (INV-002).

En lote, evaluar todos los controles deterministas por registro antes del procedimiento de juicio existente. Resultado APROBADO o RECHAZADO con todos los motivos, campo y acción. Conservar los aprobados y corregir solo rechazados. La aprobación del registro no publica cambios.

## Reglas candidatas de control

Cada hecho expresa una anomalía. Si es falso continúa el resto de controles. Si falta evidencia, recuperar la fuente indicada y volver a evaluar antes de aprobar. Códigos locales sujetos a homologación.

|Código|Condición|Efecto y salida|Autoridad o base|Parámetros|Pruebas propuestas, positivo / negativo|
|---|---|---|---|---|---|
|SALY-INV-001|El listado confunde versiones y claves|Rechazar corte y reagrupar por ámbito y clave|Propuesta sobre config_global_unique_version|scope, config_key, valid_from|dos versiones cuentan una clave / dos claves para ese par|
|SALY-INV-002|Se atribuye un dueño o editor sin respaldo|Rechazar atribución y pedir designación o permiso|Propuesta sobre ONB-030 y TES-058|dueno, acción, ámbito|dueño acreditado y editor pendiente / equiparar dueño con editor|

## Datos de alta propuestos

[Contrato #6588](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/efc8c96776f2555bcab7bd139f23ae9ce7066f85/docs/harness/consumo/reglas_como_datos.md). Fragmento catalogo de primera propuesta para negocio saly. Verificar padre y colisiones antes de cursar. ADELANTO es el ámbito existente propuesto, sin extender automáticamente a otros ámbitos. Cada fila de reglas usa el hecho y caso de la misma posición. Alta con versión 0 y hash nulo solo para códigos nuevos. Falta ratificar la autoridad de las propuestas y validar el paquete con G05.

```json
{
  "nodos": [
    {
      "codigo": "INVENTARIO_PARAMETROS",
      "padre": "ADELANTO",
      "nota": "Inventario de parámetros para SALY"
    }
  ],
  "familias": [
    {
      "codigo": "INVENTARIO_PARAMETROS",
      "dominio": "NEGOCIO",
      "tipo": "NEGOCIO",
      "origen": "NUEVA",
      "estado": "EN_FORMACION",
      "descripcion": "Inventario de parámetros para SALY"
    }
  ],
  "hechos": [
    {
      "codigo": "INV_CONTEO",
      "tipo_dato": "boolean",
      "unidad": "ninguna",
      "descripcion": "El listado confunde versiones y claves"
    },
    {
      "codigo": "INV_SIN_DUENO",
      "tipo_dato": "boolean",
      "unidad": "ninguna",
      "descripcion": "Se atribuye un dueño o editor sin respaldo"
    }
  ],
  "vocabulario": [
    {
      "familia": "INVENTARIO_PARAMETROS",
      "hecho": "INV_CONTEO",
      "origen": "CURADO"
    },
    {
      "familia": "INVENTARIO_PARAMETROS",
      "hecho": "INV_SIN_DUENO",
      "origen": "CURADO"
    }
  ],
  "casuisticas": [
    {
      "familia": "INVENTARIO_PARAMETROS",
      "naturaleza": "CONDUCTA",
      "codigo": "INV_CONTEO",
      "descripcion": "El listado confunde versiones y claves"
    },
    {
      "familia": "INVENTARIO_PARAMETROS",
      "naturaleza": "CONDUCTA",
      "codigo": "INV_SIN_DUENO",
      "descripcion": "Se atribuye un dueño o editor sin respaldo"
    }
  ]
}
```

## Inventario por dueño

81 versiones, 78 pares únicos (51 de PRODUCTO y 27 sin dueño identificado). PRODUCTO consta en 51 versiones, 30 sin vínculo de dueño. 49 tienen hecho asociado. Inicio UTC. H es historia sustituida. R identifica último REAL observado, sin certificar autorización. Editor ND significa sin permiso individual acreditado. MAB-009 habilita al administrador para tarifas y bancos, no concede edición de los temporizadores. TES-058 tampoco acredita edición de límites. Se omiten valores operativos.

|Dueño|Ámbito|Clave|Tipo|Inicio UTC|Versión|Editor|Hecho|
|---|---|---|---|---|---|---|---|
|PRODUCTO|AUDIT|ONBOARDING_COMPLETED_LOG_OPERATIONAL_RETENTION_DAYS|INTEGER|2026-11-30 16:50:27.656004+00|R|ND|onb_fin_055_edad_audit_ok_op|
|PRODUCTO|AUDIT|ONBOARDING_COMPLETED_LOG_RETENTION_YEARS|INTEGER|2026-11-30 16:50:27.656004+00|R|ND|onb_fin_055_edad_audit_ok_total|
|PRODUCTO|AUDIT|ONBOARDING_INCOMPLETE_LOG_RETENTION_DAYS|INTEGER|2026-11-30 16:50:27.656004+00|R|ND|onb_fin_055_edad_audit_inc_op|
|PRODUCTO|AUDIT|ONBOARDING_INCOMPLETE_LOG_TOTAL_RETENTION_DAYS|INTEGER|2026-11-30 16:50:27.656004+00|R|ND|onb_fin_055_edad_audit_inc_total|
|PRODUCTO|AUTH|BIO_IDLE_TIMEOUT_MINUTES|INTEGER|2026-11-30 16:50:27.656004+00|R|ND|onb_fin_036_inactividad_minutos|
|PRODUCTO|AUTH|ONBOARDING_DEVICE_BLOCK_DURATION_MINUTES|INTEGER|2026-11-30 16:50:27.656004+00|R|ND|onb_l1_bloqueo_dispositivo_edad|
|PRODUCTO|AUTH|ONBOARDING_DEVICE_MAX_QUERIES|INTEGER|2026-11-30 16:50:27.656004+00|R|ND|onb_l1_consultas_dispositivo_ventana|
|PRODUCTO|AUTH|ONBOARDING_DEVICE_WINDOW_MINUTES|INTEGER|2026-11-30 16:50:27.656004+00|R|ND|onb_l1_ventana_dispositivo_aplicada|
|PRODUCTO|AUTH|OTP_COOLDOWN_SECONDS|INTEGER|2026-11-30 15:40:30.606093+00|R|ND|otp_segundos_desde_agotamiento|
|PRODUCTO|AUTH|OTP_EMAIL_DELIVERY_METHOD|TEXT|2026-11-30 16:50:27.656004+00|R|ND|onb_l2_medio_entrega|
|PRODUCTO|AUTH|OTP_EXPIRATION_MINUTES|INTEGER|2026-11-30 15:40:30.606093+00|R|ND|otp_edad_minutos|
|PRODUCTO|AUTH|OTP_GLOBAL_BLOCK_DURATION_MINUTES|INTEGER|2026-11-30 16:50:27.656004+00|R|ND|onb_l2_edad_bloqueo_global|
|PRODUCTO|AUTH|OTP_GLOBAL_BLOCK_ENABLED|BOOLEAN|2026-11-30 16:50:27.656004+00|R|ND|onb_l2_global_flag_config|
|PRODUCTO|AUTH|OTP_GLOBAL_MAX_FAILED_ATTEMPTS|INTEGER|2026-11-30 16:50:27.656004+00|R|ND|onb_l2_fallidos_globales|
|PRODUCTO|AUTH|OTP_GLOBAL_WINDOW_MINUTES|INTEGER|2026-11-30 16:50:27.656004+00|R|ND|onb_l2_ventana_global_aplicada|
|PRODUCTO|AUTH|OTP_LENGTH|INTEGER|2026-11-30 15:40:30.606093+00|R|ND|otp_longitud_ingresada|
|PRODUCTO|AUTH|OTP_MAX_ATTEMPTS|INTEGER|2026-11-30 15:40:30.606093+00|R|ND|otp_intentos_fallidos|
|PRODUCTO|AUTH|OTP_MAX_RESENDS|INTEGER|2026-11-30 15:40:30.606093+00|R|ND|otp_reenvios_confirmados|
|PRODUCTO|AUTH|OTP_PHONE_FALLBACK_DELIVERY_METHOD|TEXT|2026-11-30 16:50:27.656004+00|R|ND|onb_l2_medio_entrega|
|PRODUCTO|AUTH|OTP_PHONE_FALLBACK_ENABLED|BOOLEAN|2026-11-30 16:50:27.656004+00|R|ND|onb_l2_fallback_flag_config|
|PRODUCTO|AUTH|OTP_PHONE_PRIMARY_DELIVERY_METHOD|TEXT|2026-11-30 16:50:27.656004+00|R|ND|onb_l2_medio_entrega|
|PRODUCTO|AUTH|OTP_RESEND_WAIT_SECONDS|INTEGER|2026-11-30 15:40:30.606093+00|R|ND|otp_segundos_desde_envio|
|PRODUCTO|AUTH|PASSWORD_MIN_LENGTH|INTEGER|2026-11-30 15:40:30.606093+00|R|ND|pwd_longitud|
|PRODUCTO|AUTH|PASSWORD_MIN_LOWERCASE|INTEGER|2026-11-30 15:40:30.606093+00|R|ND|pwd_minusculas|
|PRODUCTO|AUTH|PASSWORD_MIN_NUMBERS|INTEGER|2026-11-30 15:40:30.606093+00|R|ND|pwd_numeros|
|PRODUCTO|AUTH|PASSWORD_MIN_SPECIAL|INTEGER|2026-11-30 15:40:30.606093+00|R|ND|pwd_especiales_permitidos|
|PRODUCTO|AUTH|PASSWORD_MIN_UPPERCASE|INTEGER|2026-11-30 15:40:30.606093+00|R|ND|pwd_mayusculas|
|PRODUCTO|AUTH|SAME_DEVICE_REQUIRED|BOOLEAN|2026-11-30 16:50:27.656004+00|R|ND|onb_fin_036_flag_mismo_dispositivo|
|PRODUCTO|BIOMETRIA|INCOMPLETE_RETENTION_DAYS|INTEGER|2026-11-30 16:50:27.656004+00|R|ND|onb_fin_025_edad_incompleta|
|PRODUCTO|BIOMETRIA|MAX_MATCH_ATTEMPTS|INTEGER|2026-11-30 15:40:30.606093+00|R|ND|bio_match_fallidos_confirmados|
|PRODUCTO|BIOMETRIA|SUCCESS_POST_END_OPERATIONAL_DAYS|INTEGER|2026-11-30 16:50:27.656004+00|R|ND|onb_fin_026_dias_post_termino|
|PRODUCTO|BIOMETRIA|SUCCESS_RETENTION_MAX_YEARS|INTEGER|2026-11-30 16:50:27.656004+00|R|ND|onb_fin_026_edad_exito_aniversarios|
|PRODUCTO|BIOMETRIA|VALIDATION_COST_USD_DEFAULT|DECIMAL|2026-12-01 09:46:06.414324+00|R|ND|onb_d42_costo_aplicado_usd|
|PRODUCTO|CALENDARIO|CONFIG_CHANGE_DEFAULT|TEXT|2026-11-21 11:19:06.827101+00|R|ND|calendar_config_change_default|
|PRODUCTO|CALENDARIO|ON_MISSING_DAY|TEXT|2026-11-21 11:19:06.827101+00|R|ND|calendar_on_missing_day|
|PRODUCTO|LEGAL|CONTRACT_POST_END_OPERATIONAL_DAYS|INTEGER|2026-11-30 16:50:27.656004+00|R|ND|onb_fin_055_edad_contrato_post|
|PRODUCTO|LEGAL|CONTRACT_RETENTION_YEARS|INTEGER|2026-11-30 16:50:27.656004+00|R|ND|onb_fin_055_edad_contrato_total|
|PRODUCTO|MOTOR_ABONOS|MANUAL_EXPORT_MIN_AGE_MINUTES|INTEGER|2026-12-01 11:25:40.245518+00|R|ND|—|
|PRODUCTO|MOTOR_ABONOS|RETRY_INTERVAL_MINUTES|INTEGER|2026-12-01 11:25:40.245518+00|R|ND|—|
|PRODUCTO|MOTOR_DISPONIBLE|ASSIGNMENT_CAP_PCT_DEFAULT|DECIMAL|2026-11-21 11:19:06.827101+00|R|ND|assignment_cap_pct_default|
|PRODUCTO|MOTOR_DISPONIBLE|CURVE_TYPES|JSON|2026-11-21 11:19:06.827101+00|R|ND|curve_types_catalogo|
|PRODUCTO|ONBOARDING|ATTEMPT_VALIDITY_HOURS|INTEGER|2026-11-30 16:50:27.656004+00|R|ND|onb_fin_036_edad_intento_horas|
|PRODUCTO|ONBOARDING|CARD_REGISTRATION_ENABLED|BOOLEAN|2026-11-30 16:50:27.656004+00|R|ND|onb_l3_card_registration_config|
|PRODUCTO|ONBOARDING|CARD_SKIP_ON_ERROR_ALLOWED|BOOLEAN|2026-11-30 16:50:27.656004+00|R|ND|onb_l3_card_skip_config|
|PRODUCTO|ONBOARDING|INCOMPLETE_DATA_RETENTION_DAYS|INTEGER|2026-11-30 16:50:27.656004+00|R|ND|onb_fin_055_edad_datos_inc_op|
|PRODUCTO|ONBOARDING|INCOMPLETE_DATA_TOTAL_RETENTION_DAYS|INTEGER|2026-11-30 16:50:27.656004+00|R|ND|onb_fin_055_edad_datos_inc_total|
|PRODUCTO|VALIDACION|CE_MAX_LENGTH|INTEGER|2026-11-30 15:40:30.606093+00|R|ND|ce_longitud_max_evaluada|
|PRODUCTO|VALIDACION|CE_MIN_LENGTH|INTEGER|2026-11-30 15:40:30.606093+00|R|ND|ce_longitud_min_evaluada|
|PRODUCTO|VALIDACION|EMAIL_MAX_LENGTH|INTEGER|2026-11-30 15:40:30.606093+00|R|ND|correo_longitud|
|PRODUCTO|VALIDACION|PASSPORT_MAX_LENGTH|INTEGER|2026-11-30 15:40:30.606093+00|R|ND|pasaporte_longitud_max_evaluada|
|PRODUCTO|VALIDACION|PASSPORT_MIN_LENGTH|INTEGER|2026-11-30 15:40:30.606093+00|R|ND|pasaporte_longitud_min_evaluada|
|Pendiente|CREATIVE_FACTORY|LEASE_SECONDS|INTEGER|2026-11-23 01:15:23.887709+00|R|ND|—|
|Pendiente|CREATIVE_FACTORY|MAX_ATTEMPTS|INTEGER|2026-11-23 01:15:23.887709+00|R|ND|—|
|Pendiente|CREATIVE_FACTORY|QUEUE_MAX|INTEGER|2026-11-23 01:15:23.887709+00|R|ND|—|
|Pendiente|CREATIVE_FACTORY|QUEUE_TIMEOUT_SECONDS|INTEGER|2026-11-23 01:15:23.887709+00|R|ND|—|
|Pendiente|CREATIVE_FACTORY_LF|EXECUTION_WINDOW_SECONDS|INTEGER|2026-11-28 16:54:38.779474+00|R|ND|—|
|Pendiente|CREATIVE_FACTORY_LF|PROMPT_SEAL_AGENT_REFS|JSON|2026-11-28 16:54:38.779474+00|R|ND|—|
|Pendiente|CREATIVE_FACTORY_SALY|FROZEN_ORDER_IDS|JSON|2026-11-29 22:41:49.100583+00|R|ND|—|
|Pendiente|NUCLEO|AMBITOS_BACKEND|JSON|2026-11-21 01:11:39.148905+00|R|ND|—|
|Pendiente|NUCLEO|AMBITOS_PANTALLA|JSON|2026-11-21 01:11:39.148905+00|R|ND|—|
|Pendiente|NUCLEO|EFECTOS_CONDUCTA|JSON|2026-11-21 01:11:39.148905+00|R|ND|—|
|Pendiente|NUCLEO|EFECTOS_DEFINICION|JSON|2026-11-21 01:11:39.148905+00|R|ND|—|
|Pendiente|NUCLEO|LITERALES_PERMITIDOS|JSON|2026-11-21 01:11:39.148905+00|R|ND|—|
|Pendiente|NUCLEO|PLAZO_IMPLEMENTACION_DIAS|INTEGER|2026-11-21 01:11:39.148905+00|H FICTICIO|ND|—|
|Pendiente|NUCLEO|PLAZO_IMPLEMENTACION_DIAS|INTEGER|2026-11-21 04:21:31.672122+00|R|ND|—|
|Pendiente|NUCLEO_EVAL|DIAS_FRESCURA|INTEGER|2026-11-21 01:11:39.148905+00|R|ND|—|
|Pendiente|NUCLEO_EVAL|FAMILIAS_SIEMPRE_MANUAL|JSON|2026-11-21 01:11:39.148905+00|H REAL|ND|—|
|Pendiente|NUCLEO_EVAL|FAMILIAS_SIEMPRE_MANUAL|JSON|2026-11-21 04:21:31.672122+00|R|ND|—|
|Pendiente|NUCLEO_EVAL|FRESCURA_VENCIDA|DECIMAL|2026-11-21 01:11:39.148905+00|R|ND|—|
|Pendiente|NUCLEO_EVAL|PESO_CALIDAD|INTEGER|2026-11-21 01:11:39.148905+00|R|ND|—|
|Pendiente|NUCLEO_EVAL|PESO_FRESCURA|INTEGER|2026-11-21 01:11:39.148905+00|R|ND|—|
|Pendiente|NUCLEO_EVAL|PESO_JUICIO|INTEGER|2026-11-21 01:11:39.148905+00|R|ND|—|
|Pendiente|NUCLEO_EVAL|PESO_PROFUNDIDAD|INTEGER|2026-11-21 01:11:39.148905+00|R|ND|—|
|Pendiente|NUCLEO_EVAL|PESO_SEMANTICA|INTEGER|2026-11-21 01:11:39.148905+00|R|ND|—|
|Pendiente|NUCLEO_EVAL|TIPOS_SIEMPRE_MANUAL|JSON|2026-11-21 01:11:39.148905+00|H REAL|ND|—|
|Pendiente|NUCLEO_EVAL|TIPOS_SIEMPRE_MANUAL|JSON|2026-11-21 04:21:31.672122+00|R|ND|—|
|Pendiente|NUCLEO_EVAL|UMBRAL_AUTO|INTEGER|2026-11-21 01:11:39.148905+00|R|ND|—|
|Pendiente|NUCLEO_EVAL|UMBRAL_DIMENSION|DECIMAL|2026-11-21 01:11:39.148905+00|R|ND|—|
|Pendiente|NUCLEO_EVAL|UMBRAL_MANUAL|INTEGER|2026-11-21 01:11:39.148905+00|R|ND|—|
|Pendiente|TESORERIA|MAX_REAPERTURAS|INTEGER|2026-12-01 01:15:38.746823+00|R|ND|—|
|Pendiente|TESORERIA|RETENCION_EVIDENCIA_ANIOS|INTEGER|2026-12-01 01:15:38.746823+00|R|ND|—|

## Vacíos para el dueño

### Designación pendiente de 27 dueños funcionales por clave

Son 27 claves sin dueño registrado en nucleo_parametros, no necesariamente 27 personas. Las tres versiones históricas se cuentan una sola vez con su clave. Para cada par indicar área responsable y acción de edición autorizada. Ejemplo concreto, TES-096 consume TESORERIA.MAX_REAPERTURAS. El permiso de reabrir un abono no acredita permiso para cambiar el límite.

|Ámbito|Claves|Identificadores sin dueño|
|---|---:|---|
|CREATIVE_FACTORY|4|LEASE_SECONDS, MAX_ATTEMPTS, QUEUE_MAX, QUEUE_TIMEOUT_SECONDS|
|CREATIVE_FACTORY_LF|2|EXECUTION_WINDOW_SECONDS, PROMPT_SEAL_AGENT_REFS|
|CREATIVE_FACTORY_SALY|1|FROZEN_ORDER_IDS|
|NUCLEO|6|AMBITOS_BACKEND, AMBITOS_PANTALLA, EFECTOS_CONDUCTA, EFECTOS_DEFINICION, LITERALES_PERMITIDOS, PLAZO_IMPLEMENTACION_DIAS|
|NUCLEO_EVAL|12|DIAS_FRESCURA, FAMILIAS_SIEMPRE_MANUAL, FRESCURA_VENCIDA, PESO_CALIDAD, PESO_FRESCURA, PESO_JUICIO, PESO_PROFUNDIDAD, PESO_SEMANTICA, TIPOS_SIEMPRE_MANUAL, UMBRAL_AUTO, UMBRAL_DIMENSION, UMBRAL_MANUAL|
|TESORERIA|2|MAX_REAPERTURAS, RETENCION_EVIDENCIA_ANIOS|

### Otras decisiones
- ¿Quién puede editar por acción? Ejemplo PRODUCTO figura como dueño de OTP_LENGTH, sin editor individual demostrado.
- ¿Qué ámbito agrupa parámetros transversales? Ejemplo CREATIVE_FACTORY_LF aparece en el inventario SALY, sin habilitar su consumo comercial.

## Lectura reproducible

```sql
select count(*) versiones,count(distinct (scope,config_key)) claves from saly.config_global;
select c.scope,c.config_key,c.value_type,c.value_status,c.valid_from,p.dueno,p.hecho
from saly.config_global c left join saly.nucleo_parametros p using(scope,config_key)
order by 1,2,5;
select regla,version,autoridad,descripcion,estado from saly.nucleo_regla_versiones
where regla ~ '^SALY-(ONB-030|MAB-009|TES-0(56|58|7[4567]|96))$';
```


## Resultado de Procesos · 22/12/2026

SALY · ACT-0001 → [BEGIN](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6684) → [RAW](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6685) → [V3](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6686). El Harness registró 11/11, COMPLETED y recibo terminal READY. G05 del diagnóstico y juez V3 en el mismo contexto con PASS. Sin escritura de negocio ni promoción.

Ejecución `EXEC-PROFILE-GATE2-92DEB8937A827247EF1F7937` · [recibo del juez](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/51079883366).

SHA-256 del recibo terminal `b1479f547e59b49556ba247f058113853513cad763c7d48ce44247acc6350c5c`.

**Dictamen funcional · RETURN_TO_ORCHESTRATOR**. Faltan alta y padre confirmados del módulo, 27 dueños, permisos por acción y alcance transversal. Devolver al orquestador para designación y evidencia. Ninguna alta ni edición autorizada.

Lectura del 22/12/2026 en saly.config_global y saly.nucleo_parametros por scope y config_key: 81 versiones, 78 claves, 51 con PRODUCTO y 27 sin dueño. 49 filas con hecho. Hoy se cruza inventario, catálogo e historia en lectura. No se acreditó una pantalla administrativa ni permiso de edición individual. Fuente documental candidata #6608 @36d1ed3af2fa16dd8b491ec9e8f4f4b3f1a4733a (docs/saly/formalizacion_reglas/inventario_parametros.md). El contexto del paso 40 preserva SALY Administración Inventario de parámetros. El lector da AMBIGUOUS_SUBJECT / BLOCK_ASSET_NOT_FOUND. ADELANTO existe como ámbito, no consta INVENTARIO_PARAMETROS como módulo, padre propuesto sin ratificar. No se deduce cobertura efectiva.

Reutilizar historial y catálogo. Mantener visibles los huecos y separar versión REAL observada de vigencia autorizada. SALY-ONB-030, MAB-009 y TES-058 son referencias candidatas con alcance limitado. INV-001/002 son propuestas.

### Rutas propuestas para revisión

|Desde|Condición|Destino|Ruta|
|---|---|---|---|
|SOLICITUD|Petición recibida|ACCESO|Normal|
|ACCESO|Lectura acreditada para el ámbito|CRUCE|Normal|
|ACCESO|Sin permiso o ámbito no verificable|DENEGADO|Excepción|
|CRUCE|Corte o incidencia de lectura registrado|VALIDAR|Normal|
|VALIDAR|Todas las filas conciliadas y fuentes completas|LISTADO|Normal|
|VALIDAR|Uno o más rechazos, datos ausentes o conflicto|REVISAR|Excepción|
|REVISAR|Revisión realizada o pendiente registrada|ESTADO|Normal|
|ESTADO|Corrección acreditada con nueva revisión, refrescar corte y reevaluar afectados|CRUCE|Normal|
|ESTADO|No hay revisión nueva verificable|OBSERVADO|Excepción|

### Verificación propuesta, sin ejecución de negocio

- Lectura válida y clave con dueño y fuente → Mostrar historia sin inferir edición.
- Dos versiones del mismo par → Dos filas históricas, una clave.
- Ámbito no autorizado → Denegar sin revelar contenido.
- Sin dueño y dos defectos de origen → Conservar todos los motivos y no usar la fila.
- Corte interrumpido o timeout → Conservar último corte sin certificar el parcial.
- Nuevo soporte para un rechazo → Revisar solo afectados y conservar historial.
- Asistencia de IA ausente → Mismos controles deterministas, duda a responsable.

Ante divergencia, Analista retira el listado propuesto y conserva el corte anterior y motivos. No hay mutación que revertir.
