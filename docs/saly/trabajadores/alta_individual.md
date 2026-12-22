# SALY · Trabajadores · Alta individual

Procesos SALY · 11/11 COMPLETED · EXEC-PROFILE-GATE2-251644C47A118835EA0925F5 · [entrada](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6616) → [proceso y G05](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6622) → [juicio en contexto](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6625).

Huella del candidato `2e663b3c67fe7186518535c8d1dc832869291bcead852b9267fd8cb68e4f2af0`. Sin ejecución de casos de negocio ni promoción.

## AS-IS y fuentes

La decisión posterior del dueño alinea alta con carga masiva según el contraste de este paquete. [Antecedente #6329](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6329) cita CONF-02 junto con otras fuentes para identidad, exclusividad y corrección de DNI. Sin texto primario aislado de CONF-02. No trasladar estados intermedios del antecedente ni asumir que el máximo de correo B2C aplica a B2B.

Lectura de saly.nucleo_regla_versiones por código y versión. Reutilizar estas referencias sin recrearlas.

- SALY-CMO-026 v1 · CANDIDATA · D-23. Portal dispone de carga individual, mantenimiento y baja masiva e individual con variantes como la carga; detalle fuera de alcance. Definición de negocio; binding runtime pendiente.
- SALY-ONB-013 v1 · CANDIDATA · ONB-20261125. Permitir alta individual, carga masiva o botón Activar, sujeto a aclaración de elegibilidad. Bloquear incumplimiento descrito por el hecho lógico; binding runtime pendiente.
- SALY-ONB-014 v1 · CANDIDATA · ONB-20261125. Enviar reactivación a CHECKER. Bloquear incumplimiento descrito por el hecho lógico; binding runtime pendiente.
- SALY-ONB-015 v1 · CANDIDATA · ONB-20261125. Autoaprobar reactivación iniciada por CHECKER. Bloquear incumplimiento descrito por el hecho lógico; binding runtime pendiente.
- SALY-ONB-016 v1 · CANDIDATA · ONB-20261130-FINAL. Reactivación RRHH autorizada tras término contractual exige onboarding aplicable, contrato y autorización de descuento independientes nuevos y firma nueva. Preservar anterior cerrado, no duplicar identidad ni habilitar transacciones automáticamente.
- SALY-ONB-031 v1 · CANDIDATA · ONB-20261130-FINAL. Baja no inicia por sí misma; consumir autorización RRHH, canales 013, MAKER/CHECKER 014/015 y estado activo elegible 010. Rechazo previo requiere resolución acreditada y autoridad; no levantar seguridad ni habilitar por mera carga.

Contraste en repo con [vectores CMO](../../../sandbox/lf_contract_gate_test/nucleo_ci/saly_nucleo_carga_masiva_vectores_v1.json) y [ONB](../../../sandbox/lf_contract_gate_test/nucleo_ci/saly_nucleo_onboarding_vectores_v1.json). En saly.nucleo_nodos existen EMPRESAS y CARGA_MASIVA. No se acreditó pantalla propia, tabla operativa de trabajadores ni función de este flujo en el esquema saly. Una definición candidata no prueba ejecución.

## TO-BE propuesto

Identificar empresa y documento → distinguir nuevo, activo o baja → validar datos y evidencia → registrar alta nueva o derivar reactivación acreditada. Activo existente se atiende en mantenimiento.

Decisión del dueño del 22/12. Cada registro termina APROBADO o RECHAZADO con todos sus motivos y acciones. Si falta definición, RECHAZADO y explicitar el dato o decisión faltante. No crear estados intermedios por registro. La aprobación de lote se trata aparte.

### Recorrido evaluado

| Origen | Condición | Destino |
|---|---|---|
| START | Recibir solicitud con contexto disponible | CONTRASTAR |
| CONTRASTAR | Evaluar incluso datos faltantes, conflictos y autoridad | DECIDIR |
| DECIDIR | Sin motivos de rechazo. Identidad nueva elegible, datos completos y autorización acreditada | ALTA |
| ALTA | Resultado conforme a la ruta ALTA | APROBADO |
| DECIDIR | Sin motivos de rechazo. Vínculo de baja con todas las evidencias ONB-013 a 016 y 031 y autorización acreditada | REACTIVAR |
| REACTIVAR | Resultado conforme a la ruta REACTIVAR | APROBADO |
| DECIDIR | Cualquier incumplimiento, conflicto no resuelto o caso indefinido. Rechazar y usar mantenimiento o reactivación según la situación previa. | RECHAZADO |

Los nodos describen actividades. Solo APROBADO y RECHAZADO son resultados de registro.

## Candidata para R2 · SALY-TRA-001

- Condición propuesta cuando tra_identidad_duplicada es verdadero. Se intenta crear una segunda identidad para el mismo vínculo identificado.
- Efecto BLOQUEAR. Rechazar y usar mantenimiento o reactivación según la situación previa.
- Parámetros de evaluación — empresa, tipo y número documental, situación previa.
- Autoridad propuesta del dueño SALY. Derivación para revisión a partir de las referencias citadas, sin aprobación de la formulación.
- Casos de prueba propuestos
  - nuevo válido → aprobar alta
  - baja sin autorización y rechazo sin resolver → rechazar por ambos motivos
  - activo existente → evitar duplicado

## Catálogo candidato de #6588

Fragmento catalogo para proponer en saly, con versión inicial 0 y hash nulo. R2 debe verificar ausencia de colisiones, autoridad, pruebas y ficha antes del envío. Sin promoción.

```json
{
  "nodos": [
    {
      "codigo": "TRA_ALTA_INDIVIDUAL",
      "padre": "EMPRESAS",
      "nivel": "MODULO",
      "nota": "Alta individual"
    }
  ],
  "familias": [
    {
      "codigo": "TRA_ALTA_INDIVIDUAL",
      "dominio": "NEGOCIO",
      "origen": "NUEVA",
      "descripcion": "Trabajadores del portal SALY — Alta individual",
      "estado": "EN_FORMACION",
      "tipo": "NEGOCIO",
      "min_pruebas": 2
    }
  ],
  "hechos": [
    {
      "codigo": "tra_identidad_duplicada",
      "tipo_dato": "boolean",
      "unidad": "ninguna",
      "descripcion": "Se intenta crear una segunda identidad para el mismo vínculo identificado"
    }
  ],
  "vocabulario": [
    {
      "familia": "TRA_ALTA_INDIVIDUAL",
      "hecho": "tra_identidad_duplicada",
      "origen": "CURADO"
    }
  ],
  "casuisticas": [
    {
      "familia": "TRA_ALTA_INDIVIDUAL",
      "naturaleza": "CONDUCTA",
      "codigo": "INCUMPLIMIENTO",
      "descripcion": "Se intenta crear una segunda identidad para el mismo vínculo identificado",
      "forma": "TODAS"
    }
  ]
}
```

## Pantallas y vacíos

Por diseñar o localizar en el inventario B2B — Formulario de alta con coincidencia y resumen de motivos. Sin edición web.

La paridad de campos queda resuelta con #6617. Falta verificar la ventana configurada. Ejemplo: ante confirmación de CHECKER a las 49 horas no asumir un vencimiento de 48 horas sin configuración acreditada.

## Contraste de alta individual con carga masiva

Decisión del dueño del 22/12, 03:12 Lima. Alta individual comparte campos y CHECKER con la [carga revisada en #6617](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/635fac22/docs/saly/frente_1/Carga.md). El [catálogo CMO](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/635fac22/docs/saly/frente_1/CMO.csv) distingue versiones candidatas y revisiones. Esta precisión es posterior al recibo de Procesos citado arriba.

| Punto | Diferencia detectada | Criterio común para alta |
|---|---|---|
| Identidad | El paquete original dejaba abierta la equivalencia del formulario. | Usar CMO-007/009 v2 propuestas y CMO-008. Nacional solo DNI. Para extranjeros y excepciones aplicar catálogo de documentos y esquema de empresa. Distinguir contacto inicial y validado. |
| Datos bancarios | CMO-009 v1 pedía banco, cuenta y CCI al extranjero. | Excluir los tres en ambos canales. Los recoge Onboarding. No rechazar alta por ausencia de CCI. |
| Base económica | La plantilla histórica sugería columnas fijas. | Porcentaje general requiere sueldo. El individual agrega porcentaje. Monto fijo general no pide dato adicional, el individual exige monto. En porcentaje con tope, pedir máximo solo si el tope es individual. Sin columnas por curva. |
| Autorización | ONB-014/015 solo describen reactivación. | Para alta nueva, MAKER sin CHECKER requiere CHECKER de la empresa. Si el preparador tiene CHECKER confirma expresamente dentro de ventana y se registran dos eventos. No extender la autoaprobación de reactivación al alta. |
| Impacto | El resultado de registro se podía confundir con el permiso para aplicar. | APROBADO o RECHAZADO con todos los motivos. Sellar solo cambios efectivos. Rechazo de solicitud con motivo y confirmación, o caducidad, dejan el vínculo intacto. Revalidar exclusividad antes de aplicar. |

La diferencia de canal se limita a capturar una ficha en vez de subir un archivo. No trasladar controles de sublotes, duplicidad entre filas ni descargas de Excel. Una identidad activa en la misma empresa se deriva a mantenimiento sin duplicarla. Una baja que exige reactivación sigue ONB por separado.

**Pruebas propuestas** · Repetir la misma ficha por ambos canales. Extranjero elegible sin CCI debe pasar el control bancario. Con S/ 3000, 20 % y tope individual S/ 450, el límite es S/ 450. Con MAKER y sin confirmación del CHECKER no hay impacto. Con CHECKER preparador y confirmación dentro de ventana deben existir dos eventos. Si falta sueldo exigible y el correo es inválido, entregar ambas correcciones.

## Vacíos agrupados del frente

- Alta individual — nuevo válido → aprobar alta | baja sin autorización y rechazo sin resolver → rechazar por ambos motivos | activo existente → evitar duplicado
- Mantenimiento y reactivación — correo válido sin cambio de situación → aprobar | DNI incorrecto → baja y alta correcta | edición que reactiva y altera DNI → devolver ambos motivos
- Baja individual — sin abono → cancelar y notificar | abonado → conservar deuda | abono menor → completar diferencia sin nuevo adelanto | falta fecha y estado de abono → ambos motivos
- Baja masiva — baja autorizada + actualización en cualquier orden → prevalece baja | lote validado por otro rol → aprobación | OPERADOR_INTEGRAL → no derivar por esa causa
- Búsqueda — consulta autorizada → lectura sin cambio | consulta que reactiva → rechazo | ámbito no acreditado → rechazo sin exponer datos

Fuentes por recuperar — texto primario de CONF-02 y HOME-D07. Ejemplos de impacto: validación de contacto en alta y visibilidad del inicio tras baja. No se atribuyen decisiones sin evidencia.

## Autoauditoría y aprendizaje para EKB

- Incidente de transporte — intento inicial de clonación local fallido. La ruta nativa exige usar directamente el conector GitHub. Se recuperó la fuente por conector sin reintentar Git local.
- Error a evitar — atribuir ejecución a una referencia de diseño. Corregir contrastando versión, estado y evidencia de consumo.
- Práctica — conservar las versiones citadas al evaluar alta individual y separar la evidencia actual del proceso propuesto.
