# SALY · Trabajadores · Baja masiva

**Procesos SALY · 11/11 · PASS en contexto** · EXEC-PROFILE-GATE2-09B78D03213779785D10202F

[Pedido](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6806) → [Mapa y validación](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6810) → [Juicio](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6812). SHA-256 del candidato `2497cca9c966682500d898f334ff54ff3bbb7e36ea163e2f0d79578b01e603ed`.

## AS-IS y fuentes

CMO-002 separa actualización masiva de baja. El dueño fija precedencia y aprobación del lote.

Lectura de saly.nucleo_regla_versiones por código y versión. Reutilizar estas referencias sin recrearlas.

- SALY-CMO-026 v2 · CANDIDATA · D-23. Portal dispone de carga individual, mantenimiento y baja masiva e individual con variantes como la carga; detalle fuera de alcance. Definición de negocio; binding runtime pendiente. La existencia de estos canales no autoriza dar de baja ni reactivar en la carga de altas.
- SALY-CMO-002 v2 · CANDIDATA · D-23. Agregar empleados nuevos y actualizar existentes; nunca dar de baja por esta carga. Bloquear incumplimiento descrito por el hecho lógico; binding runtime pendiente. Una baja exige su canal propio, incluso si el archivo contiene actualizaciones del mismo vínculo.
- SALY-ONB-017 v2 · CANDIDATA · ONB-20261130-FINAL. Ante baja confirmada, exigir cierre anterior con fecha efectiva de baja D-23 citada; preservar historial. Onboarding consume evidencia, no ejecuta baja.
- SALY-TES-066 v1 · CANDIDATA · D-04. Si el adelanto todavía no se abonó, se cancela, se notifica al usuario y se realiza la baja.
- SALY-TES-067 v1 · CANDIDATA · D-04. Si el adelanto ya se abonó, se realiza la baja y el adelanto permanece vigente para conciliación.

Contraste en repo con [vectores CMO](../../../sandbox/lf_contract_gate_test/nucleo_ci/saly_nucleo_carga_masiva_vectores_v1.json) y [ONB](../../../sandbox/lf_contract_gate_test/nucleo_ci/saly_nucleo_onboarding_vectores_v1.json). En saly.nucleo_nodos existen EMPRESAS y CARGA_MASIVA. No se acreditó pantalla propia, tabla operativa de trabajadores ni función de este flujo en el esquema saly. Una definición candidata no prueba ejecución.

## TO-BE propuesto

Identificar filas → validar todas las causas por fila → separar resultado de registro y autorización del lote. Lote validado sin OPERADOR ni OPERADOR_INTEGRAL pasa a aprobación. Al aplicar, respetar baja autorizada frente a actualización y ejecutar tratamiento individual por vínculo.

Decisión del dueño del 22/12. Cada registro termina APROBADO o RECHAZADO con todos sus motivos y acciones. Si falta definición, RECHAZADO y explicitar el dato o decisión faltante. No crear estados intermedios por registro. La aprobación de lote se trata aparte.

### Recorrido revisado tras la auditoría

El recibo, el SHA y la medición del paso 50 corresponden al [mapa anterior](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/38f02e96c46ccfe651ee5b28611f53da99415cbe/docs/saly/trabajadores/baja_masiva.md). Esta revisión documental conserva la numeración. No se volvió a ejecutar el perfil.

La autorización del lote no sustituye el tratamiento individual del abono. Un fallo de autorización impide aplicar el lote sin recalificar las filas.

| Origen | Condición o acción | Destino |
|---|---|---|
| VALIDAR | Empresa, autoridad, identidad o datos insuficientes o caso indefinido. Corregir o acreditar. Acumular los motivos y acciones de corrección. | RECHAZADO |
| START | Recibir datos y evidencia sin alterar el vínculo | VALIDAR |
| APROBACION_LOTE | Denegación expresa o decisión final sin recibo válido. Bloquear aplicación, comunicar todos los motivos y solicitar corrección sin recalificar filas. | RECHAZADO |
| VALIDAR | Lote ya validado y canal propio de baja. La baja autorizada prevalece sobre actualización. | LOTE |
| LOTE | Lote validado, cargador sin OPERADOR ni OPERADOR_INTEGRAL. Derivar antes de recibir decisión. | APROBACION_LOTE |
| APROBACION_LOTE | Aprobación expresa acreditada para ese mismo lote y autoridad verificada. Comprobar el recibo antes del tratamiento por vínculo. | ABONO |
| LOTE | Se intenta aplicar directamente con solo OPERADOR u OPERADOR_INTEGRAL. Sin autoridad SALY expresa, impedir impacto, informar motivos y exigir sustento sin recalificar filas. | RECHAZADO |
| VALIDAR | Actualización masiva incompatible con baja autorizada. Preservar baja y rechazar la actualización. | RECHAZADO |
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

Mandato del dueño SALY-A, 22/12/2026 01:16 Lima. «Lote ya validado cargado por alguien sin rol OPERADOR/OPERADOR_INTEGRAL pasa a aprobación». La espera ocurre en APROBACION_LOTE sin cambiar dictámenes. Las filas 3 y 7 rechazan la solicitud de aplicación, sin afectar filas validadas. La 7 sustituye el acceso directo por rechazo ante indefinición. Queda abierta la vía positiva para esos roles. Ni LF ni CMO-021/026 autorizan omitir la aprobación en baja.

### Verificación histórica y escenarios de la revisión

[Medición inicial 5/6](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6045#issuecomment-7942795490). **Medición estructural histórica T05 ⑤ · 6/6** sobre el paso 50 persistido. 11 nodos y 17/17 aristas cotejadas por origen, condición y destino.

La autorización de lote precede al tratamiento por vínculo. Cancelar y notificar sin abono y conservar deuda con abono son rutas distintas.

Se verificaron fuentes y límites del AS-IS, candidata con acción correctiva, dos terminales con motivos acumulados, conectividad desde el inicio hasta una salida, decisiones enlazadas con rechazo por defecto y rutas diferenciadas. Los escenarios de negocio son propuestas sin ejecución productiva.

| Caso | Resultado esperado |
|---|---|
| Lote validado sin ambos roles y decisión pendiente | Derivar y esperar sin impacto. Solo salir por 3 o 6 al recibir decisión |
| Adelanto pendiente sin salida de fondos, TES-066 | Cancelar, notificar al trabajador y realizar baja con historial |
| Abono en tránsito con salida acreditada, TES-065 | Cerrar transacción en tránsito antes de baja y conservar conciliación y eventual reapertura |
| Abono firme realizado, TES-067 | Realizar baja y mantener deuda vigente para conciliación |
| Ausencia acreditada de adelanto y demás requisitos conformes | Registrar baja y cierre con fecha efectiva preservando historial según ONB-017 |
| Salida no verificable | RECHAZADO. Conciliar antes de repetir |

## Candidata para R2 · SALY-TRA-004

- Condición propuesta cuando tra_actualizacion_revierte_baja es verdadero. Una actualización masiva contradice una baja autorizada del mismo vínculo.
- Efecto BLOQUEAR. Preservar baja y rechazar actualización incompatible indicando la colisión.
- Parámetros de evaluación — empresa, documento, evidencia de baja, rol del cargador y validación del lote.
- Autoridad propuesta del dueño SALY. Precedencia expresa del 22/12/2026.
- Casos de prueba propuestos
  - baja autorizada + actualización en cualquier orden → prevalece baja
  - lote validado por otro rol → aprobación
  - OPERADOR_INTEGRAL por sí solo → sin permiso automático de impacto

## Catálogo candidato de #6588

Fragmento catalogo para proponer en saly, con versión inicial 0 y hash nulo. R2 debe verificar ausencia de colisiones, autoridad, pruebas y ficha antes del envío. Sin promoción.

```json
{
  "nodos": [
    {
      "codigo": "TRA_BAJA_MASIVA",
      "padre": "EMPRESAS",
      "nivel": "MODULO",
      "nota": "Baja masiva"
    }
  ],
  "familias": [
    {
      "codigo": "TRA_BAJA_MASIVA",
      "dominio": "NEGOCIO",
      "origen": "NUEVA",
      "descripcion": "Trabajadores del portal SALY — Baja masiva",
      "estado": "EN_FORMACION",
      "tipo": "NEGOCIO",
      "min_pruebas": 2
    }
  ],
  "hechos": [
    {
      "codigo": "tra_actualizacion_revierte_baja",
      "tipo_dato": "boolean",
      "unidad": "ninguna",
      "descripcion": "Una actualización masiva contradice una baja autorizada del mismo vínculo"
    }
  ],
  "vocabulario": [
    {
      "familia": "TRA_BAJA_MASIVA",
      "hecho": "tra_actualizacion_revierte_baja",
      "origen": "CURADO"
    }
  ],
  "casuisticas": [
    {
      "familia": "TRA_BAJA_MASIVA",
      "naturaleza": "CONDUCTA",
      "codigo": "INCUMPLIMIENTO",
      "descripcion": "Una actualización masiva contradice una baja autorizada del mismo vínculo",
      "forma": "TODAS"
    }
  ]
}
```

## Pantallas y vacíos

Por diseñar o localizar en el inventario B2B — Carga de bajas, resumen por fila y aprobación de lote. Sin edición web.

Lotes mixtos. Ejemplo: 99 registros válidos y uno rechazado, confirmar si los 99 se aplican juntos. Mientras esté indefinido aplica rechazo con motivos.

## Autoauditoría y aprendizaje para EKB

- Error a evitar — atribuir ejecución a una referencia de diseño. Corregir contrastando versión, estado y evidencia de consumo.
- Práctica — conservar las versiones citadas al evaluar baja masiva y separar la evidencia actual del proceso propuesto.

## Recibo histórico anterior a la corrección

Procesos SALY · 11/11 COMPLETED · EXEC-PROFILE-GATE2-F51AB0F1436EA919513FADCF · [entrada](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6633) → [proceso y G05](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6634) → [juicio en contexto](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6635).

Huella del candidato `4077872a91df445d6191f597dccc57059a639a38f65c1d1acc9418bdfb1a4035`. Sin ejecución de casos de negocio ni promoción.
