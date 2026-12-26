# SALY · Trabajadores · Alta individual

**Procesos SALY · 11/11 · PASS en contexto** · EXEC-PROFILE-GATE2-5D513D9442D31B375184E84C

[Pedido](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6697) → [Mapa y validación](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6700) → [Juicio](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6702). SHA-256 del candidato `ceb1b217d78e18c81a3c894937f1fd5bfcf42ec24ecf15b347c0d38f45bb446d`.

## AS-IS y fuentes

La decisión posterior del dueño alinea alta con carga masiva según el contraste de este paquete. [Antecedente #6329](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6329) cita CONF-02 junto con otras fuentes para identidad, exclusividad y corrección de DNI. Sin texto primario aislado de CONF-02. No trasladar estados intermedios del antecedente ni asumir que el máximo de correo B2C aplica a B2B.

Lectura de saly.nucleo_regla_versiones por código y versión. Reutilizar estas referencias sin recrearlas.

- SALY-CMO-026 v2 · CANDIDATA · D-23. Portal dispone de carga individual, mantenimiento y baja masiva e individual con variantes como la carga; detalle fuera de alcance. Definición de negocio; binding runtime pendiente. La existencia de estos canales no autoriza dar de baja ni reactivar en la carga de altas.
- SALY-ONB-013 v1 · CANDIDATA · ONB-20261125. Permitir alta individual, carga masiva o botón Activar, sujeto a aclaración de elegibilidad. Bloquear incumplimiento descrito por el hecho lógico; binding runtime pendiente.
- SALY-ONB-014 v1 · CANDIDATA · ONB-20261125. Enviar reactivación a CHECKER. Bloquear incumplimiento descrito por el hecho lógico; binding runtime pendiente.
- SALY-ONB-015 v1 · CANDIDATA · ONB-20261125. Autoaprobar reactivación iniciada por CHECKER. Bloquear incumplimiento descrito por el hecho lógico; binding runtime pendiente.
- SALY-ONB-016 v1 · CANDIDATA · ONB-20261130-FINAL. Reactivación RRHH autorizada tras término contractual exige onboarding aplicable, contrato y autorización de descuento independientes nuevos y firma nueva. Preservar anterior cerrado, no duplicar identidad ni habilitar transacciones automáticamente.
- SALY-ONB-031 v2 · CANDIDATA · Baja no inicia por sí misma; consumir autorización RRHH, canales 013, MAKER/CHECKER 014/015 y estado activo elegible 010. Rechazo previo requiere resolución acreditada y autoridad; no levantar seguridad ni habilitar por mera carga. La autorización de reactivación no elude la nueva evidencia contractual de ONB-016.

Contraste en repo con [vectores CMO](../../../sandbox/lf_contract_gate_test/nucleo_ci/saly_nucleo_carga_masiva_vectores_v1.json) y [ONB](../../../sandbox/lf_contract_gate_test/nucleo_ci/saly_nucleo_onboarding_vectores_v1.json). En saly.nucleo_nodos existen EMPRESAS y CARGA_MASIVA. No se acreditó pantalla propia, tabla operativa de trabajadores ni función de este flujo en el esquema saly. Una definición candidata no prueba ejecución.

## TO-BE propuesto

Identificar empresa y documento → distinguir nuevo, activo o baja → validar datos y evidencia → registrar alta nueva o derivar reactivación acreditada. Activo existente se atiende en mantenimiento.

Decisión del dueño del 22/12. Cada registro termina APROBADO o RECHAZADO con todos sus motivos y acciones. Si falta definición, RECHAZADO y explicitar el dato o decisión faltante. No crear estados intermedios por registro. La aprobación de lote se trata aparte.

### Recorrido revisado tras la auditoría

El recibo, el SHA y la medición del paso 50 corresponden al [mapa anterior](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/38f02e96c46ccfe651ee5b28611f53da99415cbe/docs/saly/trabajadores/alta_individual.md). Esta revisión documental conserva la numeración. No se volvió a ejecutar el perfil.

La confirmación expresa de alta nueva es distinta de la autoaprobación de una reactivación.

| Origen | Condición o acción | Destino |
|---|---|---|
| VALIDAR | Empresa, autoridad, identidad o datos insuficientes o caso indefinido. Corregir o acreditar. Acumular los motivos y acciones de corrección. | RECHAZADO |
| START | Recibir datos y evidencia sin alterar el vínculo | VALIDAR |
| ALTA_NUEVA | Sin permiso o confirmación válida. Reunir evidencia. Acumular los motivos y acciones de corrección. | RECHAZADO |
| VALIDAR | Identidad cierta y alta nueva elegible sin vínculo activo ni baja temporal excluyente en otra empresa. Mismos campos que carga, sin banco, cuenta ni CCI. | ALTA_NUEVA |
| ALTA_NUEVA | Preparador con CHECKER confirma expresamente dentro de ventana | CONFIRMA_CHECKER |
| CONFIRMA_CHECKER | Conservar preparación y confirmación como dos eventos | APROBADO |
| ALTA_NUEVA | Solo MAKER y aprobación expresa por CHECKER de empresa | ALTA_MAKER |
| ALTA_MAKER | Aplicar confirmación acreditada de alta nueva | APROBADO |
| VALIDAR | Activo propio duplicado → mantenimiento. Activo o baja temporal excluyente en otra empresa → bloquear sin identificarla. Informar todos los motivos y acciones. | RECHAZADO |
| REACTIVAR | Rol no acreditado o rechazo anterior sin resolución. Acreditar autorización. Acumular los motivos y acciones de corrección. | RECHAZADO |
| VALIDAR | Baja propia identificada, solicitud explícita por canal habilitado, RRHH, elegibilidad y rechazo previo resuelto si aplica. Sin vínculo excluyente activo o temporal en otra empresa. | REACTIVAR |
| REVISION_CHECKER | Denegación expresa o decisión final sin evidencia válida. Acreditar o corregir todos los motivos sin alterar el vínculo. | RECHAZADO |
| REACTIVAR | MAKER inicia y remite a CHECKER según ONB-014 | REVISION_CHECKER |
| REVISION_CHECKER | CHECKER aprueba expresamente la solicitud de MAKER | CONTRATO |
| REACTIVAR | CHECKER inicia reactivación según ONB-015 | AUTO_CHECKER |
| AUTO_CHECKER | Autoaprobar solo la reactivación iniciada por CHECKER | CONTRATO |
| CONTRATO | Falta contrato, autorización de descuento o firma exigible. Renovar evidencia. Acumular los motivos y acciones de corrección. | RECHAZADO |
| CONTRATO | Tras término contractual con onboarding aplicable, nuevo contrato, autorización independiente y firma nueva | NUEVO_VINCULO |
| NUEVO_VINCULO | Preservar contrato cerrado sin duplicar identidad ni habilitar retiros | APROBADO |
| CONTRATO | Sin término acreditado y sin base para determinar el vínculo o el requisito contractual de Activar. Identificar la evidencia faltante. | VERIFICAR_FALTANTES |
| VERIFICAR_FALTANTES | Caso indefinido. Conservar historia y restricciones, comunicar todos los motivos y exigir definición y evidencia antes de reintentar. | RECHAZADO |

Las actividades no son estados del registro. Las únicas salidas terminales son APROBADO y RECHAZADO.

SALY-CMO-058 v2 y CMO-046 exigen verificar identidad y exclusividad en alta y reactivación. Revalidar antes de impactar con reserva atómica y evidencia en BD. Si hay conflicto o incertidumbre, aplicar la fila 1 solo al registro afectado, sin revelar la otra empresa. Es un requisito documental, no una implementación.

[Adenda SALY v4.2 §8, D-23](https://drive.google.com/open?id=1hXEEO2BoPpCdvVlrhwuVn3mLs16OBOeG), 19:58 y 20:03. La solicitud de MAKER espera la decisión, sin dictamen intermedio del registro. Si no hay CHECKER, contactar a SALY. Alta individual o carga para reactivar exige nuevo onboarding, contrato y revalidación de identidad. La exigencia contractual del botón Activar queda abierta. ONB-016 cubre el término contractual y ONB-031 v2 no permite eludirlo. Las filas 20–21 aplican el rechazo por indefinición del dueño, sin inferir restitución.

### Verificación histórica y escenarios de la revisión

[Medición inicial 5/6](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6045#issuecomment-7942795490). **Medición estructural histórica T05 ⑤ · 6/6** sobre el paso 50 persistido. 13 nodos y 21/21 aristas cotejadas por origen, condición y destino.

ONB-014 y ONB-015 separan MAKER con revisión de CHECKER de la autoaprobación por CHECKER. La confirmación expresa de alta nueva se resuelve en otra decisión.

Se verificaron fuentes y límites del AS-IS, candidata con acción correctiva, dos terminales con motivos acumulados, conectividad desde el inicio hasta una salida, decisiones enlazadas con rechazo por defecto y rutas diferenciadas. Los escenarios de negocio son propuestas sin ejecución productiva.

| Caso | Resultado esperado |
|---|---|
| Preparador con CHECKER confirma expresamente dentro de ventana | Conservar preparación y confirmación como dos eventos |
| Solo MAKER y aprobación expresa por CHECKER de empresa | Aplicar confirmación acreditada de alta nueva |
| CHECKER inicia reactivación según ONB-015 | Autoaprobar solo la reactivación iniciada por CHECKER |
| Tras término contractual con onboarding aplicable, nuevo contrato, autorización independiente y firma nueva | Preservar contrato cerrado sin duplicar identidad ni habilitar retiros |
| Activar sin base contractual definida | RECHAZADO con motivos, sin restablecer vínculo |
| MAKER sin conformidad CHECKER | RECHAZADO sin reactivar |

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

Decisión del dueño del 22/12, 03:12 Lima. Alta individual comparte campos y CHECKER con la [carga revisada en #6617](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/635fac22/docs/saly/frente_1/Carga.md). El [catálogo CMO](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/635fac22/docs/saly/frente_1/CMO.csv) distingue versiones candidatas y revisiones. La corrección de rutas incorpora esta precisión.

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
- Mantenimiento y reactivación — contacto ya validado → rechazar edición y derivar a Onboarding | DNI incorrecto → baja y alta correcta | edición que reactiva y altera DNI → devolver ambos motivos
- Baja individual — sin abono → cancelar y notificar | abonado → conservar deuda | abono menor → completar diferencia sin nuevo adelanto | falta fecha y estado de abono → ambos motivos
- Baja masiva — baja autorizada + actualización en cualquier orden → prevalece baja | lote validado por otro rol → aprobación | OPERADOR_INTEGRAL por sí solo → sin permiso automático de impacto
- Búsqueda — consulta autorizada → lectura sin cambio | consulta que reactiva → rechazo | ámbito no acreditado → rechazo sin exponer datos

Fuentes por recuperar — texto primario de CONF-02 y HOME-D07. Ejemplos de impacto: validación de contacto en alta y visibilidad del inicio tras baja. No se atribuyen decisiones sin evidencia.

## Autoauditoría y aprendizaje para EKB

- Incidente de transporte — intento inicial de clonación local fallido. La ruta nativa exige usar directamente el conector GitHub. Se recuperó la fuente por conector sin reintentar Git local.
- Error a evitar — atribuir ejecución a una referencia de diseño. Corregir contrastando versión, estado y evidencia de consumo.
- Práctica — conservar las versiones citadas al evaluar alta individual y separar la evidencia actual del proceso propuesto.

## Recibo histórico anterior a la corrección

Procesos SALY · 11/11 COMPLETED · EXEC-PROFILE-GATE2-251644C47A118835EA0925F5 · [entrada](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6616) → [proceso y G05](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6622) → [juicio en contexto](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6625).

Huella del candidato `2e663b3c67fe7186518535c8d1dc832869291bcead852b9267fd8cb68e4f2af0`. Sin ejecución de casos de negocio ni promoción.
