# SALY · Mantenimiento de parámetros

Corte 22/12/2026. Propuesta documental. Sin efectos. El proceso es un borrador manual pendiente de corrida propia de Procesos y juicio.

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

1. Consulta filtra ámbito, clave y fecha. Mostrar versión y estado sin edición. El operador de Tesorería no adquiere permiso de configuración por cargar archivos.
2. Administrador de tarifas y bancos (MAB-009) o Jefe habilitado para bancos (TES-058) abre borrador si la acción está concedida. Para otras claves exigir permiso acreditado. PAR-001 ante denegación.
3. Capturar valor, unidad, motivo, inicio y versión de partida. Contrastar tipo, rango y dueño con catálogo y ONB-030. Mostrar todos los errores y permitir corregir el borrador. PAR-002 ante concurrencia.
4. Revisor con autoridad por confirmar contrasta antes y después, dependencias y fecha. Un rechazo mantiene la versión previa. Aprobación deja pendiente de publicación por la ruta autorizada. Sin publicador acreditado conservar propuesta.
5. Tras publicación futura verificar por lectura clave, inicio y valor. Antes de su vigencia conservar la anterior aplicable. Ante discrepancia aislar la operación dependiente, recuperar versión acreditada y tramitar rectificación con nueva vigencia. Conservar actor, motivo, resultado y referencia de cambio.

Referencias documentadas de Administración y conciliación en TES-058/056. Sin evidencia de editor desplegado. Diseñar lista de permisos (PAR-001), formulario y comparación histórica (PAR-002, ONB-030), vista previa de impacto en tarifas (TES-074 a 077), reaperturas (TES-096) y consumo publicado (MAB-009).

En lote, evaluar todos los controles deterministas por registro antes del procedimiento de juicio existente. Resultado APROBADO o RECHAZADO con todos los motivos, campo y acción. Conservar los aprobados y corregir solo rechazados. La aprobación del registro no publica cambios.

## Reglas candidatas de control

Cada hecho expresa una anomalía. Si es falso continúa el resto de controles. Si falta evidencia, recuperar la fuente indicada y volver a evaluar antes de aprobar. Códigos locales sujetos a homologación.

|Código|Condición|Efecto y salida|Autoridad o base|Parámetros|Pruebas propuestas, positivo / negativo|
|---|---|---|---|---|---|
|SALY-PAR-001|Actor intenta editar fuera de su acción habilitada|Rechazar y remitir a Administración para asignación|TES-058 y MAB-009 en sus ámbitos|rol, acción, ámbito, permiso efectivo|Jefe habilitado configura banco / Consulta intenta guardar|
|SALY-PAR-002|La versión base cambió o el inicio ya existe para esa clave|Rechazar, recargar y comparar contra la última versión|Propuesta sobre config_global_unique_version|scope, config_key, valid_from, base|inicio libre con base actual / misma vigencia o base obsoleta|

## Datos de alta propuestos

[Contrato #6588](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/efc8c96776f2555bcab7bd139f23ae9ce7066f85/docs/harness/consumo/reglas_como_datos.md). Fragmento catalogo de primera propuesta para negocio saly. Verificar padre y colisiones antes de cursar. ADELANTO es el ámbito existente propuesto, sin extender automáticamente a otros ámbitos. Cada fila de reglas usa el hecho y caso de la misma posición. Alta con versión 0 y hash nulo solo para códigos nuevos. Falta ratificar la autoridad de las propuestas y validar el paquete con G05.

```json
{
  "nodos": [
    {
      "codigo": "MANTENIMIENTO_PARAMETROS",
      "padre": "ADELANTO",
      "nota": "Mantenimiento de parámetros para SALY"
    }
  ],
  "familias": [
    {
      "codigo": "MANTENIMIENTO_PARAMETROS",
      "dominio": "NEGOCIO",
      "tipo": "NEGOCIO",
      "origen": "NUEVA",
      "estado": "EN_FORMACION",
      "descripcion": "Mantenimiento de parámetros para SALY"
    }
  ],
  "hechos": [
    {
      "codigo": "PAR_PERMISO",
      "tipo_dato": "boolean",
      "unidad": "ninguna",
      "descripcion": "Actor intenta editar fuera de su acción habilitada"
    },
    {
      "codigo": "PAR_CONFLICTO",
      "tipo_dato": "boolean",
      "unidad": "ninguna",
      "descripcion": "La versión base cambió o el inicio ya existe para esa clave"
    }
  ],
  "vocabulario": [
    {
      "familia": "MANTENIMIENTO_PARAMETROS",
      "hecho": "PAR_PERMISO",
      "origen": "CURADO"
    },
    {
      "familia": "MANTENIMIENTO_PARAMETROS",
      "hecho": "PAR_CONFLICTO",
      "origen": "CURADO"
    }
  ],
  "casuisticas": [
    {
      "familia": "MANTENIMIENTO_PARAMETROS",
      "naturaleza": "CONDUCTA",
      "codigo": "PAR_PERMISO",
      "descripcion": "Actor intenta editar fuera de su acción habilitada"
    },
    {
      "familia": "MANTENIMIENTO_PARAMETROS",
      "naturaleza": "CONDUCTA",
      "codigo": "PAR_CONFLICTO",
      "descripcion": "La versión base cambió o el inicio ya existe para esa clave"
    }
  ]
}
```

## Dependencias y vacíos para el dueño

- ¿Quién aprueba y quién publica? Ejemplo de cambio de tarifa Niubiz por administrador. No asumir que el mismo actor puede publicarlo.
- ¿Qué catálogo contiene tarifas, bancos y gastos excluidos? El corte de TESORERIA solo muestra MAX_REAPERTURAS y RETENCION_EVIDENCIA_ANIOS. MOTOR_ABONOS contiene MANUAL_EXPORT_MIN_AGE_MINUTES y RETRY_INTERVAL_MINUTES. No crear claves por inferencia. Ejemplo de exclusión pendiente de vinculación, ITF.
- ¿Qué fecha aplica al trabajo en curso? Ejemplo de reapertura solicitada antes de reducir el máximo y resuelta después. Probar conteo inferior al máximo y conteo igual al máximo según TES-096.
- ¿Dónde se acredita el historial administrativo? config_global distingue versiones por inicio, sin campos propios de actor y motivo. Ejemplo de rectificación de una tarifa futura. Recuperar recibo autorizado antes de declararla trazable.

## Lectura reproducible

```sql
select c.scope,c.config_key,c.value_type,c.value_status,c.valid_from,p.dueno,p.hecho
from saly.config_global c left join saly.nucleo_parametros p using(scope,config_key)
order by 1,2,5;
select regla,version,autoridad,descripcion,estado from saly.nucleo_regla_versiones
where regla ~ '^SALY-(ONB-030|MAB-009|TES-0(56|58|7[4567]|96))$';
```
