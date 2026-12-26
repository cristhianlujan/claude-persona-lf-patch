# SALY · Mantenimiento de producto

Corte 22/12/2026. Propuesta documental. Sin efectos. El diagnóstico de Procesos y su recibo se detallan al final.

## Fuentes y alcance

[SALY_ADELANTO_RECOMENDACION_INTELIGENTE_COMISIONES_V1.0](https://docs.google.com/document/d/1TiVVN68aH05mY_mol-lr0umJimkFTKEshHY8QzzH_ig/edit?usp=drivesdk) · [SALY_PLUS_ACCESO_ANTICIPADO_V1.0](https://docs.google.com/document/d/1XJevht7bZXMGSDGq-0dYkXEwRMUNWAl7FxwGy2JrU2M/edit?usp=drivesdk)

Supabase de SALY, lectura reproducible en el SQL inferior. 

## Proceso propuesto y pantallas

1. Responsable de Producto con permiso acreditado selecciona empresa, producto, plan y vigencia. Sin permiso, devolver a Administración. SALY-DEC-011 vigente delimita el MVP a adelantos de sueldo. Convenios quedan como evolución, sin activación.
2. Editor prepara borrador versionado de curva, ciclo, topes y límites. Para Plus registrar active, anticipation_days, day_count_type, anchor_type, anchor_ref, plan_code o membership_code, product_code, company_scope, valid_from, valid_to, exceptions, conflict_policy y block_override_policy. Si falta el rango de Planeamiento, pedir definición antes de habilitar Plus.
3. Simular SALY-DEC-049 y SALY-RGL-014. Plus activo desplaza la curva N días dentro del mismo período. Acotar la base por el máximo asignado sin elevar assignment_cap ni accrual_cap. Aplicar consumos, reservas, límites, bloqueos y excepciones acreditadas. Sin Plus usar curva estándar. Respetar la opción más restrictiva salvo excepción expresa. Probar LINEAR, STEPS e INSTANT y fin de ciclo. RGL-001 a 007 y 011 a 013 cubren curva, topes, ventanas, precisión, reconstrucción y permisos. Usar cálculo decimal, floor final y mínimo cero.
4. Revisor contrasta la simulación con PRD-001 y la tarifa con PRD-002. Rechazo devuelve a borrador. Aprobación queda pendiente de publicador autorizado. Comparar versión, hash y reconstrucción al corte antes de habilitar consumo. Si difieren recuperar la versión acreditada y repetir simulación.
5. Salida propuesta con versión, vigencia, alcance, tarifa, actor, evidencia y traza. Conservar historial. No cambiar el monto que eligió el colaborador.

Drive describe solicitud de adelanto y recomendación, sin acreditar su despliegue. No se verificó un mantenedor existente. Diseñar ficha de plan y simulador (DEC-049, PRD-001), editor de tarifario y vista de comisión (PRD-002, MOSTRAR_COMISION_CON_IGV) e historial (RGL-012).

En lote, evaluar todos los controles deterministas por registro antes del procedimiento de juicio existente. Resultado APROBADO o RECHAZADO con todos los motivos, campo y acción. Conservar los aprobados y corregir solo rechazados. La aprobación del registro no publica cambios.

## Reglas candidatas de control

Cada hecho expresa una anomalía. Si es falso continúa el resto de controles. Si falta evidencia, recuperar la fuente indicada y volver a evaluar antes de aprobar. Códigos locales sujetos a homologación.

|Código|Condición|Efecto y salida|Autoridad o base|Parámetros|Pruebas propuestas, positivo / negativo|
|---|---|---|---|---|---|
|SALY-PRD-001|La simulación carece de versión, hash o evidencia para reconstruir el resultado|Rechazar revisión y reconstruir con el mismo corte|Propuesta de revisión basada en SALY-RGL-012|as_of, cycle, config_version, config_hash, engine_version, trace|reconstrucción idéntica / falta hash|
|SALY-PRD-002|El importe elegible no resuelve exactamente un tramo aplicable|Rechazar cálculo y aclarar frontera o cobertura|Propuesta sobre tarifario NARANJA del dueño|schedule_label, amount_from, amount_to, inclusividad, vigencia|importe interior 40 / frontera 50 sin convención|

## Datos de alta propuestos

[Contrato #6588](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/efc8c96776f2555bcab7bd139f23ae9ce7066f85/docs/harness/consumo/reglas_como_datos.md). Fragmento catalogo de primera propuesta para negocio saly. Verificar padre y colisiones antes de cursar. ADELANTO es el ámbito existente propuesto, sin extender automáticamente a otros ámbitos. Cada fila de reglas usa el hecho y caso de la misma posición. Alta con versión 0 y hash nulo solo para códigos nuevos. Falta ratificar la autoridad de las propuestas y validar el paquete con G05.

```json
{
  "nodos": [
    {
      "codigo": "MANTENIMIENTO_PRODUCTO",
      "padre": "ADELANTO",
      "nota": "Mantenimiento de producto para SALY"
    }
  ],
  "familias": [
    {
      "codigo": "MANTENIMIENTO_PRODUCTO",
      "dominio": "NEGOCIO",
      "tipo": "NEGOCIO",
      "origen": "NUEVA",
      "estado": "EN_FORMACION",
      "descripcion": "Mantenimiento de producto para SALY"
    }
  ],
  "hechos": [
    {
      "codigo": "PRD_TRAZA",
      "tipo_dato": "boolean",
      "unidad": "ninguna",
      "descripcion": "La simulación carece de versión, hash o evidencia para reconstruir el resultado"
    },
    {
      "codigo": "PRD_TRAMO",
      "tipo_dato": "boolean",
      "unidad": "ninguna",
      "descripcion": "El importe elegible no resuelve exactamente un tramo aplicable"
    }
  ],
  "vocabulario": [
    {
      "familia": "MANTENIMIENTO_PRODUCTO",
      "hecho": "PRD_TRAZA",
      "origen": "CURADO"
    },
    {
      "familia": "MANTENIMIENTO_PRODUCTO",
      "hecho": "PRD_TRAMO",
      "origen": "CURADO"
    }
  ],
  "casuisticas": [
    {
      "familia": "MANTENIMIENTO_PRODUCTO",
      "naturaleza": "CONDUCTA",
      "codigo": "PRD_TRAZA",
      "descripcion": "La simulación carece de versión, hash o evidencia para reconstruir el resultado"
    },
    {
      "familia": "MANTENIMIENTO_PRODUCTO",
      "naturaleza": "CONDUCTA",
      "codigo": "PRD_TRAMO",
      "descripcion": "El importe elegible no resuelve exactamente un tramo aplicable"
    }
  ]
}
```

## Evidencia comercial

Tres registros ACTIVE en commercial_rules. MOSTRAR_COMISION_CON_IGV toma el mínimo de NARANJA con IGV para el mensaje «desde». COMISION_MAS_BAJA es una afirmación comercial, sin prueba comparativa en este corte. WHATSAPP_CTA_IMPRESO corresponde a comunicación impresa. Ninguna de estas dos últimas determina el precio. No confundir con costos de proveedores TES-074 a 077.

Corte de commission_tiers, fuente OWNER_VOICE_DECISION:2026-12-21:SALY_COMMISSION_NARANJA_IGV. Montos en soles como evidencia, sin fijarlos en lógica.

|Desde|Hasta|Comisión con IGV|
|---:|---:|---:|
|20.00|50.00|3.60|
|50.00|100.00|6.90|
|100.00|200.00|10.60|
|200.00|300.00|13.90|
|300.00|400.00|17.60|
|400.00|500.00|20.90|
|500.00|600.00|33.42|
|600.00|700.00|41.77|

## Vacíos para el dueño

- ¿Qué tramo incluye el extremo compartido? Para S/ 50 figuran límites compatibles con S/ 3.60 y S/ 6.90. No inferir inclusividad. Los siete extremos compartidos son S/ 50, 100, 200, 300, 400, 500 y 600. El dueño debe fijar el lado inclusivo y confirmar si los extremos exteriores S/ 20 y S/ 700 son elegibles. Para cada límite probar el propio importe y el valor representable inmediatamente anterior y posterior. El importe de comisión ya incluye IGV. No agregarlo de nuevo.
- ¿Cómo se asigna el tarifario por empresa, plan y fecha? Ejemplo de dos planes con NARANJA en la misma empresa. created_at no demuestra vigencia contractual.
- ¿Quién edita, aprueba y publica el producto? Ejemplo de modificar N para una sola empresa. Planeamiento define límites, falta acreditar rango y permisos de publicación.
- ¿Cómo se cuenta un N que cae en feriado o supera el cierre? Ejemplo de último día hábil del ciclo. No usar saldo del siguiente período.

## Lectura reproducible

```sql
select codigo,decision,vigente from saly.decisiones where codigo in ('SALY-DEC-011','SALY-DEC-049');
select codigo,regla,vigente from saly.reglas where codigo like 'SALY-RGL-%';
select rule_code,status,source from saly.commercial_rules;
select schedule_label,amount_from,amount_to,commission_pen,includes_igv,source from saly.commission_tiers order by schedule_label,amount_from;
```


## Resultado de Procesos · 22/12/2026

SALY · ACT-0001 → [BEGIN](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6691) → [RAW](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6692) → [V3](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6694). El Harness registró 11/11, COMPLETED y recibo terminal READY. G05 del diagnóstico y juez V3 en el mismo contexto con PASS. Sin escritura de negocio ni promoción.

Ejecución `EXEC-PROFILE-GATE2-A3A2192A474346B944ACAC28` · [recibo del juez](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/51081752831).

SHA-256 del recibo terminal `ff0fd4d73f78449d4ece48f3d11a0e6c21ccf062d4a2d1d973692419aca33bde`.

**Dictamen funcional · RETURN_TO_ORCHESTRATOR**. Devolver al orquestador la inclusividad de siete fronteras y extremos 20 y 700, asignación por plan y fecha, permisos, rango y calendario de Plus. Falta ratificar el nodo y su padre.

El 22/12/2026 se verificaron SALY-DEC-011 y 049 vigentes, SALY-RGL-001 a 007 y 012 a 014 y ocho tramos NARANJA con IGV en saly.commission_tiers. El corte muestra configuración de cálculo, no acredita editor desplegado ni vigencia por empresa. Fuente documental candidata #6611 @aa67fe965c817342e7d33a1113f1c79acbd568cd (docs/saly/formalizacion_reglas/mantenimiento_producto.md). El lector de contexto de SALY Administración Mantenimiento de producto indica AMBIGUOUS_SUBJECT / BLOCK_ASSET_NOT_FOUND. No se acredita un módulo operativo ni se altera el alcance.

Preservar curva, ciclo y trazas actuales. Separar costo de proveedores y comisión comercial. PRD-001 y PRD-002 son controles propuestos.

### Rutas propuestas para revisión

|Desde|Condición|Destino|Ruta|
|---|---|---|---|
|INICIO|Solicitud recibida|ACCESO|Normal|
|ACCESO|Adelanto, alcance y permiso válidos|VERSION|Normal|
|ACCESO|Convenio, falta de permiso o contexto dudoso|DEVOLVER|Excepción|
|VERSION|Borrador identificado|PLUS|Normal|
|PLUS|Plus inactivo, curva estándar|SIMULAR|Normal|
|PLUS|Activo con valores, rango y vigencia acreditados|DESPLAZAR|Normal|
|PLUS|Elegibilidad, N, feriado o cierre inciertos|DEVOLVER|Excepción|
|DESPLAZAR|Referencia dentro del período|SIMULAR|Normal|
|SIMULAR|Resultado o anomalías recogidos|PRUEBA|Normal|
|PRUEBA|Reconstrucción idéntica y tarifa única con alcance probado|REVISION|Normal|
|PRUEBA|Defecto técnico corregible con datos disponibles|VERSION|Excepción|
|PRUEBA|Frontera incierta o falta de autoridad, incluso junto a otro defecto|DEVOLVER|Excepción|
|REVISION|Revisor habilitado rechaza con corrección|VERSION|Excepción|
|REVISION|Aprobación acreditada sin publicación|PROPUESTA|Normal|
|REVISION|Aprobación y publicación autorizada verificables|LECTURA|Normal|
|REVISION|Dictamen o autoridad faltante|DEVOLVER|Excepción|
|LECTURA|Coincidencia exacta|CONFORME|Normal|
|LECTURA|Divergencia y versión anterior acreditada para nueva simulación|VERSION|Excepción|
|LECTURA|Sin versión recuperable o lectura inconclusa|DEVOLVER|Excepción|

### Verificación propuesta, sin ejecución de negocio

- S/ 40 con NARANJA aplicable → S/ 3.60 con IGV incluido.
- S/ 50 sin convención → No elegir entre S/ 3.60 y S/ 6.90.
- Plus próximo al cierre → No usar saldo del siguiente ciclo ni elevar topes.
- Repetición con igual corte → Mismo hash y monto, sin duplicar efecto.
- Hash faltante o timeout → No certificar reconstrucción.
- Sin asistencia de IA → Conservar reglas y escalar ambigüedad a Producto.

Ante discrepancia detener el consumo propuesto, recuperar evidencia previa y repetir la simulación antes de otro dictamen.
