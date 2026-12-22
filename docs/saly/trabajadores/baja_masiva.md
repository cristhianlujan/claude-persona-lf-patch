# SALY · Trabajadores · Baja masiva

Procesos SALY · 11/11 COMPLETED · EXEC-PROFILE-GATE2-F51AB0F1436EA919513FADCF · [entrada](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6633) → [proceso y G05](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6634) → [juicio en contexto](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6635).

Huella del candidato `4077872a91df445d6191f597dccc57059a639a38f65c1d1acc9418bdfb1a4035`. Sin ejecución de casos de negocio ni promoción.

## AS-IS y fuentes

CMO-002 separa actualización masiva de baja. El dueño fija precedencia y aprobación del lote.

Lectura de saly.nucleo_regla_versiones por código y versión. Reutilizar estas referencias sin recrearlas.

- SALY-CMO-026 v1 · CANDIDATA · D-23. Portal dispone de carga individual, mantenimiento y baja masiva e individual con variantes como la carga; detalle fuera de alcance. Definición de negocio; binding runtime pendiente.
- SALY-CMO-002 v1 · CANDIDATA · D-23. Agregar empleados nuevos y actualizar existentes; nunca dar de baja por esta carga. Bloquear incumplimiento descrito por el hecho lógico; binding runtime pendiente.
- SALY-ONB-017 v2 · CANDIDATA · ONB-20261130-FINAL. Ante baja confirmada, exigir cierre anterior con fecha efectiva de baja D-23 citada; preservar historial. Onboarding consume evidencia, no ejecuta baja.
- SALY-TES-066 v1 · CANDIDATA · D-04. Si el adelanto todavía no se abonó, se cancela, se notifica al usuario y se realiza la baja.
- SALY-TES-067 v1 · CANDIDATA · D-04. Si el adelanto ya se abonó, se realiza la baja y el adelanto permanece vigente para conciliación.

Contraste en repo con [vectores CMO](../../../sandbox/lf_contract_gate_test/nucleo_ci/saly_nucleo_carga_masiva_vectores_v1.json) y [ONB](../../../sandbox/lf_contract_gate_test/nucleo_ci/saly_nucleo_onboarding_vectores_v1.json). En saly.nucleo_nodos existen EMPRESAS y CARGA_MASIVA. No se acreditó pantalla propia, tabla operativa de trabajadores ni función de este flujo en el esquema saly. Una definición candidata no prueba ejecución.

## TO-BE propuesto

Identificar filas → validar todas las causas por fila → separar resultado de registro y autorización del lote. Lote validado sin OPERADOR ni OPERADOR_INTEGRAL pasa a aprobación. Al aplicar, respetar baja autorizada frente a actualización y ejecutar tratamiento individual por vínculo.

Decisión del dueño del 22/12. Cada registro termina APROBADO o RECHAZADO con todos sus motivos y acciones. Si falta definición, RECHAZADO y explicitar el dato o decisión faltante. No crear estados intermedios por registro. La aprobación de lote se trata aparte.

### Recorrido evaluado

| Origen | Condición | Destino |
|---|---|---|
| START | Recibir solicitud con contexto disponible | CONTRASTAR |
| CONTRASTAR | Evaluar incluso datos faltantes, conflictos y autoridad | DECIDIR |
| DECIDIR | Sin motivos de rechazo. Registro válido y baja autorizada | BAJA |
| BAJA | Resultado conforme a la ruta BAJA | APROBADO |
| DECIDIR | Cualquier incumplimiento, conflicto no resuelto o caso indefinido. Preservar baja y rechazar actualización incompatible indicando la colisión. | RECHAZADO |

Los nodos describen actividades. Solo APROBADO y RECHAZADO son resultados de registro.

## Candidata para R2 · SALY-TRA-004

- Condición propuesta cuando tra_actualizacion_revierte_baja es verdadero. Una actualización masiva contradice una baja autorizada del mismo vínculo.
- Efecto BLOQUEAR. Preservar baja y rechazar actualización incompatible indicando la colisión.
- Parámetros de evaluación — empresa, documento, evidencia de baja, rol del cargador y validación del lote.
- Autoridad propuesta del dueño SALY. Precedencia expresa del 22/12/2026.
- Casos de prueba propuestos
  - baja autorizada + actualización en cualquier orden → prevalece baja
  - lote validado por otro rol → aprobación
  - OPERADOR_INTEGRAL → no derivar por esa causa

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
