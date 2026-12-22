# SALY · Trabajadores · Mantenimiento y reactivación

Procesos SALY · 11/11 COMPLETED · EXEC-PROFILE-GATE2-798950ACD09D493C5772EF03 · [entrada](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6626) → [proceso y G05](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6627) → [juicio en contexto](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6628).

Huella del candidato `edfad30ecda4a12f780f7c75a81b6c4a01122280c44077bf4c62c49546d1f6e2`. Sin ejecución de casos de negocio ni promoción.

## AS-IS y fuentes

D-23 protege el DNI. La modificación de datos y la reactivación son acciones distintas. [Antecedente #6329](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6329) cita CONF-02 junto con otras fuentes para identidad, exclusividad y corrección de DNI. Sin texto primario aislado de CONF-02. No trasladar estados intermedios del antecedente ni asumir que el máximo de correo B2C aplica a B2B.

Lectura de saly.nucleo_regla_versiones por código y versión. Reutilizar estas referencias sin recrearlas.

- SALY-CMO-004 v1 · CANDIDATA · D-23. Permitir actualizar cualquier dato del empleado excepto el DNI. Bloquear incumplimiento descrito por el hecho lógico; binding runtime pendiente.
- SALY-CMO-005 v1 · CANDIDATA · D-23. Dar de baja por su canal y crear alta nueva con DNI correcto. Bloquear incumplimiento descrito por el hecho lógico; binding runtime pendiente.
- SALY-ONB-013 v1 · CANDIDATA · ONB-20261125. Permitir alta individual, carga masiva o botón Activar, sujeto a aclaración de elegibilidad. Bloquear incumplimiento descrito por el hecho lógico; binding runtime pendiente.
- SALY-ONB-014 v1 · CANDIDATA · ONB-20261125. Enviar reactivación a CHECKER. Bloquear incumplimiento descrito por el hecho lógico; binding runtime pendiente.
- SALY-ONB-015 v1 · CANDIDATA · ONB-20261125. Autoaprobar reactivación iniciada por CHECKER. Bloquear incumplimiento descrito por el hecho lógico; binding runtime pendiente.
- SALY-ONB-016 v1 · CANDIDATA · ONB-20261130-FINAL. Reactivación RRHH autorizada tras término contractual exige onboarding aplicable, contrato y autorización de descuento independientes nuevos y firma nueva. Preservar anterior cerrado, no duplicar identidad ni habilitar transacciones automáticamente.
- SALY-ONB-031 v1 · CANDIDATA · ONB-20261130-FINAL. Baja no inicia por sí misma; consumir autorización RRHH, canales 013, MAKER/CHECKER 014/015 y estado activo elegible 010. Rechazo previo requiere resolución acreditada y autoridad; no levantar seguridad ni habilitar por mera carga.

Contraste en repo con [vectores CMO](../../../sandbox/lf_contract_gate_test/nucleo_ci/saly_nucleo_carga_masiva_vectores_v1.json) y [ONB](../../../sandbox/lf_contract_gate_test/nucleo_ci/saly_nucleo_onboarding_vectores_v1.json). En saly.nucleo_nodos existen EMPRESAS y CARGA_MASIVA. No se acreditó pantalla propia, tabla operativa de trabajadores ni función de este flujo en el esquema saly. Una definición candidata no prueba ejecución.

## TO-BE propuesto

Seleccionar vínculo → comparar cambios → conservar DNI. Para reactivar, comprobar RRHH, elegibilidad y resolución de rechazo. MAKER requiere CHECKER, CHECKER autoaprueba su solicitud. Tras término contractual exigir nuevo onboarding aplicable, contrato, autorización de descuento y firma. Preservar cierre anterior.

Decisión del dueño del 22/12. Cada registro termina APROBADO o RECHAZADO con todos sus motivos y acciones. Si falta definición, RECHAZADO y explicitar el dato o decisión faltante. No crear estados intermedios por registro. La aprobación de lote se trata aparte.

### Recorrido evaluado

| Origen | Condición | Destino |
|---|---|---|
| START | Recibir solicitud con contexto disponible | CONTRASTAR |
| CONTRASTAR | Evaluar incluso datos faltantes, conflictos y autoridad | DECIDIR |
| DECIDIR | Sin motivos de rechazo. Edición permitida sin cambio de DNI ni situación | EDITAR |
| EDITAR | Resultado conforme a la ruta EDITAR | APROBADO |
| DECIDIR | Sin motivos de rechazo. Vínculo de baja con todas las evidencias ONB-013 a 016 y 031 y autorización acreditada | REACTIVAR |
| REACTIVAR | Resultado conforme a la ruta REACTIVAR | APROBADO |
| DECIDIR | Cualquier incumplimiento, conflicto no resuelto o caso indefinido. Rechazar el cambio de situación y dirigir a Activar sin levantar bloqueos. | RECHAZADO |

Los nodos describen actividades. Solo APROBADO y RECHAZADO son resultados de registro.

## Candidata para R2 · SALY-TRA-002

- Condición propuesta cuando tra_edicion_reactiva es verdadero. La edición de datos cambia por sí sola la baja a activo.
- Efecto BLOQUEAR. Rechazar el cambio de situación y dirigir a Activar sin levantar bloqueos.
- Parámetros de evaluación — situación anterior, acción, rol, autorizaciones, causal de término.
- Autoridad propuesta del dueño SALY. Derivación para revisión a partir de las referencias citadas, sin aprobación de la formulación.
- Casos de prueba propuestos
  - correo válido sin cambio de situación → aprobar
  - DNI incorrecto → baja y alta correcta
  - edición que reactiva y altera DNI → devolver ambos motivos

## Catálogo candidato de #6588

Fragmento catalogo para proponer en saly, con versión inicial 0 y hash nulo. R2 debe verificar ausencia de colisiones, autoridad, pruebas y ficha antes del envío. Sin promoción.

```json
{
  "nodos": [
    {
      "codigo": "TRA_MANTENIMIENTO_REACTIVACION",
      "padre": "EMPRESAS",
      "nivel": "MODULO",
      "nota": "Mantenimiento y reactivación"
    }
  ],
  "familias": [
    {
      "codigo": "TRA_MANTENIMIENTO_REACTIVACION",
      "dominio": "NEGOCIO",
      "origen": "NUEVA",
      "descripcion": "Trabajadores del portal SALY — Mantenimiento y reactivación",
      "estado": "EN_FORMACION",
      "tipo": "NEGOCIO",
      "min_pruebas": 2
    }
  ],
  "hechos": [
    {
      "codigo": "tra_edicion_reactiva",
      "tipo_dato": "boolean",
      "unidad": "ninguna",
      "descripcion": "La edición de datos cambia por sí sola la baja a activo"
    }
  ],
  "vocabulario": [
    {
      "familia": "TRA_MANTENIMIENTO_REACTIVACION",
      "hecho": "tra_edicion_reactiva",
      "origen": "CURADO"
    }
  ],
  "casuisticas": [
    {
      "familia": "TRA_MANTENIMIENTO_REACTIVACION",
      "naturaleza": "CONDUCTA",
      "codigo": "INCUMPLIMIENTO",
      "descripcion": "La edición de datos cambia por sí sola la baja a activo",
      "forma": "TODAS"
    }
  ]
}
```

## Pantallas y vacíos

Por diseñar o localizar en el inventario B2B — Ficha editable con DNI protegido y acción Activar separada. Sin edición web.

Alcance de edición en baja. Ejemplo: corregir correo de un extrabajador sin reactivarlo. Mientras esté indefinido aplica rechazo con motivos.

## Autoauditoría y aprendizaje para EKB

- Error a evitar — atribuir ejecución a una referencia de diseño. Corregir contrastando versión, estado y evidencia de consumo.
- Práctica — conservar las versiones citadas al evaluar mantenimiento y reactivación y separar la evidencia actual del proceso propuesto.
