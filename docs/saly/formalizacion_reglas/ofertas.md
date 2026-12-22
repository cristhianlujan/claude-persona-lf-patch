# SALY · Ofertas

Propuesta documental dependiente de [Producto #6611](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6611). El diagnóstico de Procesos y sus evidencias se detallan al final. Sin efectos.

## Decisión del dueño y fuentes

Mandato SALY-B del 22/12/2026, 03:12 Lima, registrado en este PR. Un solo módulo. Cada oferta tiene tipo, público, vigencia y condiciones propios. La decisión no fija importes, plazos, segmentos concretos ni días de anticipación.

|Tipo|Público|Condición posible, solo ilustrativa|Destino propuesto|
|---|---|---|---|
|Comercial|Empresa elegible|Rebaja de comisión por tres meses a una empresa nueva|Ficha comercial de la empresa|
|Beneficio|Trabajador elegible|Adelanto con menor comisión o acceso a Saly Plus|App del trabajador|

[SALY_ADELANTO_RECOMENDACION_INTELIGENTE_COMISIONES_V1.0](https://docs.google.com/document/d/1TiVVN68aH05mY_mol-lr0umJimkFTKEshHY8QzzH_ig/edit?usp=drivesdk) · [SALY_PLUS_ACCESO_ANTICIPADO_V1.0](https://docs.google.com/document/d/1XJevht7bZXMGSDGq-0dYkXEwRMUNWAl7FxwGy2JrU2M/edit?usp=drivesdk)

SALY-DEC-011 delimita el MVP de adelantos. SALY-DEC-049 y SALY-RGL-014 mantienen los topes del período y desplazan únicamente la curva de disponibilidad. La recomendación de monto no cambia por sí sola el importe solicitado. MOSTRAR_COMISION_CON_IGV y commission_tiers sustentan la presentación de la comisión base. Ninguna de estas fuentes concede una promoción. TES-030 trata descuentos de planilla y TES-085 el resumen probatorio. No reasignar esas reglas a promociones ni sumar otra vez IGV a un importe que ya lo incluye.

## Proceso propuesto

1. Responsable comercial con permiso de creación para el alcance abre BORRADOR y vincula una versión de producto. Si no tiene acceso, denegar y remitir a Administración. Sin versión aplicable, recuperar la ficha de Producto.
2. Editor autorizado selecciona un tipo por registro. Declara destinatarios, inicio, fin, criterio de límites y zona horaria, condiciones y beneficio. Captura la evidencia de elegibilidad. Si faltan datos, devolver todos los campos observados para corregir.
3. En VALIDACIÓN, simular por destinatario y fecha con OFE-001 a 003. Para empresa contrastar su condición comercial con el convenio. Para trabajador contrastar asignación, plan, restricciones y tarifa o Plus. Una oferta de empresa no acredita por sí misma un beneficio individual.
4. Revisor habilitado comprueba resultado y autoridad. Cada registro del lote queda APROBADO o RECHAZADO con todos sus motivos y correcciones. Mantener los aprobados y reenviar solo las correcciones con trazabilidad. Si el rol no está acreditado, solicitar asignación antes de resolver.
5. Solo una versión publicada por autoridad competente podría mostrarse. Al consultar y antes de aplicar, reevaluar público, vigencia y condiciones. Si cambia la elegibilidad, omitir el beneficio y presentar las condiciones base verificadas para nueva conformidad. Si la base es incierta, detener el cálculo y recuperar el tarifario. No cambiar silenciosamente la comisión aceptada.
6. Registrar oferta, versión de producto, sujeto, corte, cálculo base y resultante, decisión y motivo. Una oferta vencida queda en historia. Ante diferencias, reconstruir con las versiones originales y derivar a revisión antes de aplicar.

## Reglas candidatas

Autoridad de alcance para las tres filas, decisión SALY-B del dueño del 22/12. Efectos de tratamiento propuestos para su revisión. Cada hecho corresponde al caso del mismo nombre. Evaluar todos los controles deterministas antes del juicio existente.

|Código y hecho|Condición|Efecto y recuperación|Parámetros o fuente|Prueba positiva / negativa|
|---|---|---|---|---|
|SALY-OFE-001 · OFE_PUBLICO|Destinatario ajeno al público o tipo|Excluir y corregir asignación|tipo, segmento, empresa, trabajador, relación acreditada|Empresa objetivo / trabajador que intenta heredar la condición empresarial|
|SALY-OFE-002 · OFE_VIGENCIA|Corte fuera de la ventana de la oferta|No aplicar y consultar vigencia acreditada|inicio, fin, zona, inclusividad, corte|Fecha interior / fecha posterior al fin. Probar ambos extremos con la convención elegida|
|SALY-OFE-003 · OFE_CONDICIONES|Falta versión aplicable o falla alguna condición|Rechazar aplicación y recuperar condición o versión válida|producto, plan, convenio, tarifa, restricciones y parámetros Plus según modalidad|Plan habilitado / plan incompatible o Plus que pretende elevar el máximo|

Prueba mixta propuesta, una empresa elegible y un trabajador fuera de vigencia y segmento. Conservar la primera aprobación y ambos motivos del segundo rechazo. Probar también beneficio individual vigente sin oferta empresarial.

## Catálogo propuesto para [#6588](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6588)

Negocio saly. Un nodo bajo ADELANTO por la dependencia funcional de Producto, una familia y dos tipos como datos. Fragmento catalogo para la primera propuesta. Verificar colisiones y autoridad registrada antes del envío. Los hechos se derivan respectivamente de la asignación al corte, la ventana de la versión y la simulación del producto. Ausencia de evidencia impide acreditar elegibilidad.

```json
{
  "nodos": [
    {
      "codigo": "OFERTAS",
      "padre": "ADELANTO",
      "nota": "Condiciones para empresas y beneficios para trabajadores de SALY"
    }
  ],
  "familias": [
    {
      "codigo": "OFERTAS",
      "dominio": "NEGOCIO",
      "tipo": "NEGOCIO",
      "origen": "NUEVA",
      "estado": "EN_FORMACION",
      "descripcion": "Condiciones para empresas y beneficios para trabajadores de SALY"
    }
  ],
  "hechos": [
    {
      "codigo": "OFE_PUBLICO",
      "tipo_dato": "boolean",
      "unidad": "ninguna",
      "descripcion": "El destinatario no pertenece al público definido para la oferta"
    },
    {
      "codigo": "OFE_VIGENCIA",
      "tipo_dato": "boolean",
      "unidad": "ninguna",
      "descripcion": "La fecha de evaluación no está dentro de la vigencia declarada"
    },
    {
      "codigo": "OFE_CONDICIONES",
      "tipo_dato": "boolean",
      "unidad": "ninguna",
      "descripcion": "No se acreditan producto aplicable y condiciones del beneficio"
    }
  ],
  "vocabulario": [
    {
      "familia": "OFERTAS",
      "hecho": "OFE_PUBLICO",
      "origen": "CURADO"
    },
    {
      "familia": "OFERTAS",
      "hecho": "OFE_VIGENCIA",
      "origen": "CURADO"
    },
    {
      "familia": "OFERTAS",
      "hecho": "OFE_CONDICIONES",
      "origen": "CURADO"
    }
  ],
  "casuisticas": [
    {
      "familia": "OFERTAS",
      "codigo": "OFE_PUBLICO",
      "descripcion": "El destinatario no pertenece al público definido para la oferta",
      "naturaleza": "CONDUCTA"
    },
    {
      "familia": "OFERTAS",
      "codigo": "OFE_VIGENCIA",
      "descripcion": "La fecha de evaluación no está dentro de la vigencia declarada",
      "naturaleza": "CONDUCTA"
    },
    {
      "familia": "OFERTAS",
      "codigo": "OFE_CONDICIONES",
      "descripcion": "No se acreditan producto aplicable y condiciones del beneficio",
      "naturaleza": "CONDUCTA"
    }
  ]
}
```

## Pantallas

Las fuentes describen solicitud de adelanto y recomendación en app. No se acreditó una pantalla desplegada de Ofertas. Propuestas sin cambios web.

|Vista por diseñar|Reglas|
|---|---|
|Listado y editor común con campos por tipo|OFE-001 a 003|
|Revisión de lote y detalle de motivos|OFE-001 a 003|
|Ficha de condición comercial por empresa|OFE-001 a 003 y convenio aplicable|
|Beneficio en app, simulación y confirmación|OFE-001 a 003, RGL-014 para Plus, MOSTRAR_COMISION_CON_IGV para comisión|

## Vacíos para el dueño

- ¿Quién edita, aprueba y publica cada tipo? Ejemplo de un ejecutivo que propone una rebaja para su propia cuenta.
- ¿Cómo se acredita el público? Ejemplo de una empresa reactivada que podría considerarse nueva.
- ¿Desde cuándo se cuenta la vigencia y qué ocurre al vencer? Ejemplo de una solicitud iniciada antes del cierre y confirmada después.
- ¿Qué combinación o prioridad corresponde? Ejemplo de tarifa empresarial reducida y beneficio individual simultáneos.
- ¿Quién absorbe la diferencia y sobre qué base se calcula? Ejemplo de una rebaja sobre una comisión que ya incluye IGV.
- ¿El beneficio requiere aceptación? Ejemplo de Plus visible en app sin adhesión previa.

## Lectura reproducible

```sql
select codigo, decision from saly.decisiones where vigente and codigo in ('SALY-DEC-011','SALY-DEC-049');
select regla from saly.reglas where vigente and codigo='SALY-RGL-014';
select rule_code, statement from saly.commercial_rules where rule_code='MOSTRAR_COMISION_CON_IGV';
select schedule_label, amount_from, amount_to, commission_pen, includes_igv from saly.commission_tiers order by 1,2;
select codigo, clave from saly.nucleo_reglas where clave ~* 'oferta|promoci|descuento|beneficio';
```

## Procesos · 22/12/2026

[Entrada](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6696) → [Mapa y validación](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6706) → [Solicitud de revisión V3](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6712)

Ejecución `EXEC-PROFILE-GATE2-D52289F5A1CB3F5017711EC8` · 9/11 · IN_PROGRESS. El paso 60 aprobó la validación determinista. SHA-256 del candidato `0c013369ee003d79a9a8728e1139edfedf1a6c701ef487ff00db466399853930`.

El [intento de continuación](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/51084116617) se detuvo antes del paso 70 por PROFILE_CONTINUATION_RPC_REJECTED. El registro de Supabase indicó REPAIR_PROFILE_NOT_CURRENT. Tras verificar el descriptor del Reparador en CURRENT, reanudar la misma ejecución mediante #6712 y comprobar los pasos 70 y 80 y el recibo terminal. No publicar mientras esté pendiente.

**Resultado provisional · RETURN_TO_ORCHESTRATOR**. Faltan responsables y permisos, criterio de segmentación, límites horarios, prioridad o acumulación, costo y aceptación. Devolver al dueño antes de implementar.

### Situación observada

SALY al 22/12/2026. SALY-DEC-011 limita el MVP a adelantos. DEC-049 y RGL-014 delimitan Plus. MOSTRAR_COMISION_CON_IGV y ocho tramos NARANJA de saly.commission_tiers con IGV sustentan la base. La búsqueda por clave en saly.nucleo_reglas devolvió TES-030 y TES-085 sobre descuentos, sin probar promociones. No se acreditó gestión operativa de Ofertas. El paso 40 conserva el módulo sin resolver. Fuente candidata #6645 @f398ca24aa0de813ab17562aa42a505c6198e500 (docs/saly/formalizacion_reglas/ofertas.md), decisión SALY-B del 22/12 a las 03:12 Lima. El lector devolvió AMBIGUOUS_SUBJECT / BLOCK_ASSET_NOT_FOUND. ADELANTO existe, OFERTAS no consta por código en saly.nucleo_nodos. El padre queda por ratificar.

Reusar versión de Producto #6611 y trazas de simulación. Un módulo y dos públicos. OFE-001 a 003 se proponen sin alta.

### Rutas propuestas por fila

La aprobación comercial de una empresa y la elegibilidad de un trabajador se evalúan por separado. Al consultar y antes de confirmar, repetir CORTE con las versiones y el instante de cada evaluación. Si la causa de un cambio no se puede acreditar, detener la propuesta y devolver el caso al responsable.

|Desde|Condición|Destino|Ruta|
|---|---|---|---|
|INICIO|Solicitud identificada|ACCESO|Normal|
|ACCESO|Permiso y versión del MVP acreditados|BORRADOR|Normal|
|ACCESO|Sin permiso, versión o alcance cierto|DEVOLVER|Excepción|
|BORRADOR|Fila preparada|TIPO|Normal|
|TIPO|Comercial empresarial|EMPRESA|Normal|
|TIPO|Beneficio individual|TRABAJADOR|Normal|
|TIPO|Público sin identificar o contradictorio|DEVOLVER|Excepción|
|EMPRESA|Contraste comercial realizado|VALIDAR|Normal|
|TRABAJADOR|Contraste individual realizado|VALIDAR|Normal|
|VALIDAR|Todos los controles conformes|REVISION|Normal|
|VALIDAR|Solo defectos corregibles de la fila, conservar las aprobadas|BORRADOR|Excepción|
|VALIDAR|Falta decisión, incluso junto a defectos, o coinciden ofertas sin prioridad|DEVOLVER|Excepción|
|REVISION|Rechazo acreditado con correcciones|BORRADOR|Excepción|
|REVISION|Aprobada sin publicación|PROPUESTA|Normal|
|REVISION|Aprobada y publicada por autoridad comprobada|CORTE|Normal|
|REVISION|Decisión, autoridad o estado inciertos|DEVOLVER|Excepción|
|CORTE|Requisitos acreditados y cálculo reproducible sin cambio|ELEGIBLE|Normal|
|CORTE|Inelegibilidad comprobada con base vigente única|BASE|Excepción|
|CORTE|Diferencia de cálculo no explicada por pérdida de elegibilidad, conflicto, falta de evidencia o interrupción|DEVOLVER|Excepción|

### Controles y recuperación

|Decisión|Comprobación|Si no se puede resolver|
|---|---|---|
|ACCESO|Paso 1 de #6645 y DEC-011. Probar alcance, versión y permisos.|DEVOLVER|
|TIPO|Paso 2 y OFE-001. Verificar público único sin herencia entre empresa y trabajador.|DEVOLVER|
|VALIDAR|Paso 3 y OFE-001/002/003. Verificar vigencia, convenio, plan, topes de Plus y tarifa sin sumar IGV de nuevo. Escalar cruces no reglados.|DEVOLVER|
|REVISION|Paso 4. Reconstruir decisión por fila y verificar revisor y publicación por separado.|DEVOLVER|
|CORTE|Pasos 5 y 6. Comparar corte, condiciones, versiones y cálculo. Si vence, exigir base cierta y nueva conformidad.|DEVOLVER|

Si se interrumpe la revisión o difiere el cálculo, suspender y reconstruir con las mismas versiones, fila y corte. Sin evidencia devolver al responsable sin duplicar ni sustituir decisiones.

### Escenarios propuestos, sin ejecución de negocio

|Caso|Resultado esperado|
|---|---|
|Empresa válida y trabajador fuera de segmento y plazo|Conservar aprobación empresarial y ambos motivos de rechazo individual|
|Trabajador elegible sin oferta empresarial|Evaluar su propio beneficio|
|Vencimiento comprobado entre consulta y confirmación|Mostrar base verificada y pedir nueva conformidad|
|Dos beneficios sin prioridad|Escalar sin acumular|
|Reintento tras timeout manual o automático|Recuperar la misma fila sin duplicar ni presumir aprobación|
|Plus que eleva el máximo|Observar la fila sin aplicar|
|Sin asistencia de IA|Mantener controles deterministas y revisión humana|
|Extremo horario sin convención|Solicitar decisión antes de atribuir vigencia|

Indicadores propuestos para una futura operación autorizada. Medir la proporción de decisiones reconstruibles y contar las filas con elegibilidad contradictoria.
