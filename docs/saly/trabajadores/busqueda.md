# SALY · Trabajadores · Búsqueda

Procesos SALY · 11/11 COMPLETED · EXEC-PROFILE-GATE2-4716BC08240C597061734CBE · [entrada](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6636) → [proceso y G05](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6637) → [juicio en contexto](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6638).

Huella del candidato `809c3db38f27b3c4526005fd088537be9bff25fdc0f97fea1a29f0f7ad14b981`. Sin ejecución de casos de negocio ni promoción.

## AS-IS y fuentes

D-23 aparece como autoridad de CMO-004 y CMO-026. Esas referencias no definen filtros, acceso ni resultados de búsqueda.

Lectura de saly.nucleo_regla_versiones por código y versión. Reutilizar estas referencias sin recrearlas.

- SALY-CMO-004 v1 · CANDIDATA · D-23. Permitir actualizar cualquier dato del empleado excepto el DNI. Bloquear incumplimiento descrito por el hecho lógico; binding runtime pendiente.
- SALY-CMO-026 v1 · CANDIDATA · D-23. Portal dispone de carga individual, mantenimiento y baja masiva e individual con variantes como la carga; detalle fuera de alcance. Definición de negocio; binding runtime pendiente.
- SALY-ONB-031 v1 · CANDIDATA · ONB-20261130-FINAL. Baja no inicia por sí misma; consumir autorización RRHH, canales 013, MAKER/CHECKER 014/015 y estado activo elegible 010. Rechazo previo requiere resolución acreditada y autoridad; no levantar seguridad ni habilitar por mera carga.

Contraste en repo con [vectores CMO](../../../sandbox/lf_contract_gate_test/nucleo_ci/saly_nucleo_carga_masiva_vectores_v1.json) y [ONB](../../../sandbox/lf_contract_gate_test/nucleo_ci/saly_nucleo_onboarding_vectores_v1.json). En saly.nucleo_nodos existen EMPRESAS y CARGA_MASIVA. No se acreditó pantalla propia, tabla operativa de trabajadores ni función de este flujo en el esquema saly. Una definición candidata no prueba ejecución.

## TO-BE propuesto

Delimitar empresa y permiso acreditado → consultar criterio permitido → mostrar coincidencias autorizadas o resultado vacío → seleccionar vínculo sin cambiarlo.

Decisión del dueño del 22/12. Cada registro termina APROBADO o RECHAZADO con todos sus motivos y acciones. Si falta definición, RECHAZADO y explicitar el dato o decisión faltante. No crear estados intermedios por registro. La aprobación de lote se trata aparte.

### Recorrido evaluado

| Origen | Condición | Destino |
|---|---|---|
| START | Recibir solicitud con contexto disponible | CONTRASTAR |
| CONTRASTAR | Evaluar incluso datos faltantes, conflictos y autoridad | DECIDIR |
| DECIDIR | Sin motivos de rechazo. Consulta delimitada con criterio y permiso acreditados | LEER |
| LEER | Resultado conforme a la ruta LEER | APROBADO |
| DECIDIR | Cualquier incumplimiento, conflicto no resuelto o caso indefinido. Rechazar la mutación y remitir al canal correspondiente. | RECHAZADO |

Los nodos describen actividades. Solo APROBADO y RECHAZADO son resultados de registro.

## Candidata para R2 · SALY-TRA-005

- Condición propuesta cuando tra_consulta_modifica_vinculo es verdadero. La consulta intenta modificar el vínculo laboral.
- Efecto BLOQUEAR. Rechazar la mutación y remitir al canal correspondiente.
- Parámetros de evaluación — ámbito de empresa, criterio, vínculo, tipo de acción.
- Autoridad propuesta del dueño SALY. Derivación para revisión a partir de las referencias citadas, sin aprobación de la formulación.
- Casos de prueba propuestos
  - consulta autorizada → lectura sin cambio
  - consulta que reactiva → rechazo
  - ámbito no acreditado → rechazo sin exponer datos

## Catálogo candidato de #6588

Fragmento catalogo para proponer en saly, con versión inicial 0 y hash nulo. R2 debe verificar ausencia de colisiones, autoridad, pruebas y ficha antes del envío. Sin promoción.

```json
{
  "nodos": [
    {
      "codigo": "TRA_BUSQUEDA",
      "padre": "EMPRESAS",
      "nivel": "MODULO",
      "nota": "Búsqueda"
    }
  ],
  "familias": [
    {
      "codigo": "TRA_BUSQUEDA",
      "dominio": "NEGOCIO",
      "origen": "NUEVA",
      "descripcion": "Trabajadores del portal SALY — Búsqueda",
      "estado": "EN_FORMACION",
      "tipo": "NEGOCIO",
      "min_pruebas": 2
    }
  ],
  "hechos": [
    {
      "codigo": "tra_consulta_modifica_vinculo",
      "tipo_dato": "boolean",
      "unidad": "ninguna",
      "descripcion": "La consulta intenta modificar el vínculo laboral"
    }
  ],
  "vocabulario": [
    {
      "familia": "TRA_BUSQUEDA",
      "hecho": "tra_consulta_modifica_vinculo",
      "origen": "CURADO"
    }
  ],
  "casuisticas": [
    {
      "familia": "TRA_BUSQUEDA",
      "naturaleza": "CONDUCTA",
      "codigo": "INCUMPLIMIENTO",
      "descripcion": "La consulta intenta modificar el vínculo laboral",
      "forma": "TODAS"
    }
  ]
}
```

## Pantallas y vacíos

Por diseñar o localizar en el inventario B2B — Listado con filtro, resultado vacío y acceso a ficha. Sin edición web.

Criterios autorizados. Ejemplo: búsqueda por apellido parcial frente a documento exacto. Mientras esté indefinido aplica rechazo con motivos.

## Autoauditoría y aprendizaje para EKB

- Error a evitar — atribuir ejecución a una referencia de diseño. Corregir contrastando versión, estado y evidencia de consumo.
- Práctica — conservar las versiones citadas al evaluar búsqueda y separar la evidencia actual del proceso propuesto.
