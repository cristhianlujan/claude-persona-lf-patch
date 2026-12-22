# SALY · Ofertas

Propuesta documental dependiente de [Producto #6611](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6611). Proceso preliminar pendiente de la corrida propia de Procesos. Sin efectos.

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
