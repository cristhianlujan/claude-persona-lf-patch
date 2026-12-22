# SALY · Trabajadores · Baja individual

**Procesos SALY · 11/11 · PASS en contexto** · EXEC-PROFILE-GATE2-8F1823631B58C809A59553E4

[Pedido](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6783) → [Mapa y validación](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6786) → [Juicio](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6788). SHA-256 del candidato `4a42ecd65778a6b89f3223511b2d136bcbf9171cdc1375a2ab7d7362609ca834`.

## AS-IS y fuentes

D-23 exige fecha efectiva. D-36 distingue corte de baja. D-04 contempla reconciliación excepcional. HOME-D07 sin texto localizado. TES-087 v1 descartada.

Lectura de saly.nucleo_regla_versiones por código y versión. Reutilizar estas referencias sin recrearlas.

- SALY-CMO-026 v2 · CANDIDATA · D-23. Portal dispone de carga individual, mantenimiento y baja masiva e individual con variantes como la carga; detalle fuera de alcance. Definición de negocio; binding runtime pendiente. La existencia de estos canales no autoriza dar de baja ni reactivar en la carga de altas.
- SALY-ONB-017 v2 · CANDIDATA · ONB-20261130-FINAL. Ante baja confirmada, exigir cierre anterior con fecha efectiva de baja D-23 citada; preservar historial. Onboarding consume evidencia, no ejecuta baja.
- SALY-TES-043 v1 · CANDIDATA · D-36. Durante el día de corte de cada empresa se permite abonar; a medianoche cancelar automáticamente todos los adelantos pendientes como rechazado por corte; antes si ocurre baja según TES-066. No cancelar anticipadamente por corte durante el día.
- SALY-TES-065 v1 · CANDIDATA · D-04. Si el abono en tránsito ya salió, cerrar la transacción y conservar el tratamiento de baja y conciliación según corresponda. Esto no autoriza por sí solo el cierre con usuario ya de baja fuera de reconciliación. El cierre de la transacción en tránsito no elimina la obligación de reabrir por abono menor según SALY-TES-039; no amplía la excepción de baja.
- SALY-TES-066 v1 · CANDIDATA · D-04. Si el adelanto todavía no se abonó, se cancela, se notifica al usuario y se realiza la baja.
- SALY-TES-067 v1 · CANDIDATA · D-04. Si el adelanto ya se abonó, se realiza la baja y el adelanto permanece vigente para conciliación.
- SALY-TES-087 v3 · PUBLICADA · Bloquear cierre de solicitud con usuario de baja salvo reconciliación de abono realizado pero rechazado (D-04) o complemento de abono menor ya realizado según TES-099 (D-39); no habilitar nuevos adelantos. La baja no permite cerrar solicitudes ajenas a las excepciones expresas.
- SALY-TES-088 v1 · CANDIDATA · D-04. En el flujo excepcional de reconciliación se contempla alta temporal por abono después del cierre y baja automática nuevamente, con registro de toda la secuencia.
- SALY-TES-099 v1 · CANDIDATA · D-39. Completar la diferencia de un abono menor aun si el trabajador está de baja, según TES-039, sin revertir ni sustituir el original. La excepción se limita al complemento de un abono ya efectuado; no habilita nuevos adelantos.

Contraste en repo con [vectores CMO](../../../sandbox/lf_contract_gate_test/nucleo_ci/saly_nucleo_carga_masiva_vectores_v1.json) y [ONB](../../../sandbox/lf_contract_gate_test/nucleo_ci/saly_nucleo_onboarding_vectores_v1.json). En saly.nucleo_nodos existen EMPRESAS y CARGA_MASIVA. No se acreditó pantalla propia, tabla operativa de trabajadores ni función de este flujo en el esquema saly. Una definición candidata no prueba ejecución.

## TO-BE propuesto

Confirmar autorización y fecha → distinguir abono. Sin abono cancelar y notificar. Si ya salió en tránsito cerrar según TES-065. Con abono conservar deuda conciliable. Cerrar vínculo con historia. Tras baja solo reconciliar abono rechazado o completar diferencia. Alta temporal de reconciliación termina en nueva baja registrada.

Decisión del dueño del 22/12. Cada registro termina APROBADO o RECHAZADO con todos sus motivos y acciones. Si falta definición, RECHAZADO y explicitar el dato o decisión faltante. No crear estados intermedios por registro. La aprobación de lote se trata aparte.

### Recorrido revisado tras la auditoría

El recibo, el SHA y la medición del paso 50 corresponden al [mapa anterior](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/38f02e96c46ccfe651ee5b28611f53da99415cbe/docs/saly/trabajadores/baja_individual.md). Esta revisión documental conserva la numeración. No se volvió a ejecutar el perfil.

El momento de la salida de fondos determina el tratamiento. Una vez cerrado el vínculo solo aplican las dos excepciones documentadas.

| Origen | Condición o acción | Destino |
|---|---|---|
| VALIDAR | Empresa, autoridad, identidad o datos insuficientes o caso indefinido. Corregir o acreditar. Acumular los motivos y acciones de corrección. | RECHAZADO |
| START | Recibir datos y evidencia sin alterar el vínculo | VALIDAR |
| VALIDAR | Baja autorizada con fecha efectiva y vínculo aún activo | ABONO |
| POST_BAJA | Nuevo adelanto o cierre fuera de las dos excepciones acreditadas. Bloquear, detallar todos los motivos y remitir solo los abonos excepcionales a conciliación o complemento. | RECHAZADO |
| VALIDAR | Vínculo ya de baja y solicitud de cierre, conciliación, complemento o nuevo adelanto. Clasificar sin exigir excepción previa. | POST_BAJA |
| POST_BAJA | Abono realizado pero rechazado acreditado, D-04 y TES-088 | RECONCILIAR |
| RECONCILIAR | Reconciliar. Si procede alta temporal por abono posterior al cierre, registrar secuencia y volver a dar de baja automáticamente | APROBADO |
| POST_BAJA | Abono menor acreditado según TES-099 | COMPLEMENTAR |
| COMPLEMENTAR | Completar solo diferencia sin revertir el original ni abrir nuevos adelantos | APROBADO |
| ABONO | Situación incierta. Conciliar evidencia de salida antes de reintentar. Acumular los motivos y acciones de corrección. | RECHAZADO |
| ABONO | Adelanto pendiente sin salida de fondos, TES-066 | SIN_ABONO |
| SIN_ABONO | Cancelar, notificar al trabajador y realizar baja con historial | APROBADO |
| ABONO | Abono en tránsito con salida acreditada, TES-065 | TRANSITO |
| TRANSITO | Cerrar transacción en tránsito antes de baja y conservar conciliación y eventual reapertura | APROBADO |
| ABONO | Abono firme realizado, TES-067 | CONCILIACION |
| CONCILIACION | Realizar baja y mantener deuda vigente para conciliación | APROBADO |
| ABONO | Ausencia acreditada de adelanto y demás requisitos conformes | SIN_ADELANTO |
| SIN_ADELANTO | Registrar baja y cierre con fecha efectiva preservando historial según ONB-017 | APROBADO |

Las actividades no son estados del registro. Las únicas salidas terminales son APROBADO y RECHAZADO.

Prueba de recorrido con TES-087 v3 en saly.nucleo_regla_versiones. Cierre ordinario o adelanto nuevo → 2, 5, 4. Solo un abono ya realizado y rechazado sigue 6–7 o uno menor sigue 8–9. Ninguna excepción permite un adelanto nuevo.

### Verificación histórica y escenarios de la revisión

[Medición inicial 5/6](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6045#issuecomment-7942795490). **Medición estructural histórica T05 ⑤ · 6/6** sobre el paso 50 persistido. 12 nodos y 18/18 aristas cotejadas por origen, condición y destino.

TES-065/066/067 separan tránsito, falta de abono y deuda conciliable. TES-087 v3 distingue reconciliación excepcional del complemento TES-099.

Se verificaron fuentes y límites del AS-IS, candidata con acción correctiva, dos terminales con motivos acumulados, conectividad desde el inicio hasta una salida, decisiones enlazadas con rechazo por defecto y rutas diferenciadas. Los escenarios de negocio son propuestas sin ejecución productiva.

| Caso | Resultado esperado |
|---|---|
| Abono realizado pero rechazado acreditado, D-04 y TES-088 | Reconciliar. Si procede alta temporal por abono posterior al cierre, registrar secuencia y volver a dar de baja automáticamente |
| Abono menor acreditado según TES-099 | Completar solo diferencia sin revertir el original ni abrir nuevos adelantos |
| Adelanto pendiente sin salida de fondos, TES-066 | Cancelar, notificar al trabajador y realizar baja con historial |
| Abono en tránsito con salida acreditada, TES-065 | Cerrar transacción en tránsito antes de baja y conservar conciliación y eventual reapertura |
| Abono firme realizado, TES-067 | Realizar baja y mantener deuda vigente para conciliación |
| Ausencia acreditada de adelanto y demás requisitos conformes | Registrar baja y cierre con fecha efectiva preservando historial según ONB-017 |
| Salida no verificable | RECHAZADO. Conciliar antes de repetir |

## Candidata para R2 · SALY-TRA-003

- Condición propuesta cuando tra_baja_sin_tratamiento es verdadero. La baja omite el tratamiento acreditado del adelanto o su fecha efectiva.
- Efecto BLOQUEAR. Rechazar con omisiones y recuperar fecha y evidencia del abono antes de reintentar.
- Parámetros de evaluación — fecha efectiva, salida de fondos, importe original, diferencia, corte de empresa.
- Autoridad propuesta del dueño SALY. Derivación para revisión a partir de las referencias citadas, sin aprobación de la formulación.
- Casos de prueba propuestos
  - sin abono → cancelar y notificar
  - abonado → conservar deuda
  - abono menor → completar diferencia sin nuevo adelanto
  - falta fecha y estado de abono → ambos motivos

## Catálogo candidato de #6588

Fragmento catalogo para proponer en saly, con versión inicial 0 y hash nulo. R2 debe verificar ausencia de colisiones, autoridad, pruebas y ficha antes del envío. Sin promoción.

```json
{
  "nodos": [
    {
      "codigo": "TRA_BAJA_INDIVIDUAL",
      "padre": "EMPRESAS",
      "nivel": "MODULO",
      "nota": "Baja individual"
    }
  ],
  "familias": [
    {
      "codigo": "TRA_BAJA_INDIVIDUAL",
      "dominio": "NEGOCIO",
      "origen": "NUEVA",
      "descripcion": "Trabajadores del portal SALY — Baja individual",
      "estado": "EN_FORMACION",
      "tipo": "NEGOCIO",
      "min_pruebas": 2
    }
  ],
  "hechos": [
    {
      "codigo": "tra_baja_sin_tratamiento",
      "tipo_dato": "boolean",
      "unidad": "ninguna",
      "descripcion": "La baja omite el tratamiento acreditado del adelanto o su fecha efectiva"
    }
  ],
  "vocabulario": [
    {
      "familia": "TRA_BAJA_INDIVIDUAL",
      "hecho": "tra_baja_sin_tratamiento",
      "origen": "CURADO"
    }
  ],
  "casuisticas": [
    {
      "familia": "TRA_BAJA_INDIVIDUAL",
      "naturaleza": "CONDUCTA",
      "codigo": "INCUMPLIMIENTO",
      "descripcion": "La baja omite el tratamiento acreditado del adelanto o su fecha efectiva",
      "forma": "TODAS"
    }
  ]
}
```

## Pantallas y vacíos

Por diseñar o localizar en el inventario B2B — Confirmación de baja con fecha, adelantos e historial. Sin edición web.

Fecha futura. Ejemplo: hoy se autoriza una baja para fin de mes, instante de bloqueo por confirmar. Mientras esté indefinido aplica rechazo con motivos.

## Autoauditoría y aprendizaje para EKB

- Error a evitar — atribuir ejecución a una referencia de diseño. Corregir contrastando versión, estado y evidencia de consumo.
- Práctica — conservar las versiones citadas al evaluar baja individual y separar la evidencia actual del proceso propuesto.

## Recibo histórico anterior a la corrección

Procesos SALY · 11/11 COMPLETED · EXEC-PROFILE-GATE2-035E68E1535D0BCF13E07232 · [entrada](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6629) → [proceso y G05](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6630) → [juicio en contexto](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6631).

Huella del candidato `ed050e6f9351144f83fb5cd51a03ebcfbf839972a52dddbf0e5b998d21151c75`. Sin ejecución de casos de negocio ni promoción.
