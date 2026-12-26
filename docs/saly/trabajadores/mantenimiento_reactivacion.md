# SALY · Trabajadores · Mantenimiento y reactivación

**Procesos SALY · 11/11 · PASS en contexto** · EXEC-PROFILE-GATE2-95E7FBB3C90EA175AB312843

[Pedido](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6707) → [Mapa y validación](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6715) → [Juicio](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6780). SHA-256 del candidato `4e5e20435c309c581da40ed14491e275b17f060a03f94ca8b84c6165ace8770d`.

## AS-IS y fuentes

D-23 protege el DNI. La modificación de datos y la reactivación son acciones distintas. [Antecedente #6329](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6329) cita CONF-02 junto con otras fuentes para identidad, exclusividad y corrección de DNI. Sin texto primario aislado de CONF-02. No trasladar estados intermedios del antecedente ni asumir que el máximo de correo B2C aplica a B2B.

Lectura de saly.nucleo_regla_versiones por código y versión. Reutilizar estas referencias sin recrearlas.

- SALY-CMO-004 v2 · CANDIDATA · CMO-DEC-20261201. CMO no modifica tipo/número documental, nombres, apellidos, nacimiento, contacto validado ni datos bancarios del colaborador. La empresa mantiene exclusivamente campos laborales y económicos autorizados por esquema versionado; en discrepancia consume ONB-004/028 y conserva historial. Bloquear cualquier intento de alterar los campos excluidos. Binding pendiente.
- SALY-CMO-005 v2 · CANDIDATA · D-23. No corregir DNI reescribiendo identidad. Discrepancia deja RECHAZADO el registro con todos sus motivos y activa corrección autorizada RRHH/ONB. Baja por ruta propia confirmada; cierre contractual fecha efectiva y preservación de historial. Alta nueva con documento correcto, elegibilidad y aprobación de RRHH/CHECKER, sin transferir contrato, saldo o deuda. Adelanto ya abonado permanece conciliable conforme D-04/TES-067; excepción TES-087/088 sólo Tesorería, no activar por CMO. Si estado/obligación/corrección no acreditados, mantener sin impacto/derivar. No cancelar ni condonar deuda por carga.
- SALY-ONB-013 v1 · CANDIDATA · ONB-20261125. Permitir alta individual, carga masiva o botón Activar, sujeto a aclaración de elegibilidad. Bloquear incumplimiento descrito por el hecho lógico; binding runtime pendiente.
- SALY-ONB-014 v1 · CANDIDATA · ONB-20261125. Enviar reactivación a CHECKER. Bloquear incumplimiento descrito por el hecho lógico; binding runtime pendiente.
- SALY-ONB-015 v1 · CANDIDATA · ONB-20261125. Autoaprobar reactivación iniciada por CHECKER. Bloquear incumplimiento descrito por el hecho lógico; binding runtime pendiente.
- SALY-ONB-016 v1 · CANDIDATA · ONB-20261130-FINAL. Reactivación RRHH autorizada tras término contractual exige onboarding aplicable, contrato y autorización de descuento independientes nuevos y firma nueva. Preservar anterior cerrado, no duplicar identidad ni habilitar transacciones automáticamente.
- SALY-ONB-031 v2 · CANDIDATA · Baja no inicia por sí misma; consumir autorización RRHH, canales 013, MAKER/CHECKER 014/015 y estado activo elegible 010. Rechazo previo requiere resolución acreditada y autoridad; no levantar seguridad ni habilitar por mera carga. La autorización de reactivación no elude la nueva evidencia contractual de ONB-016.

Contraste en repo con [vectores CMO](../../../sandbox/lf_contract_gate_test/nucleo_ci/saly_nucleo_carga_masiva_vectores_v1.json) y [ONB](../../../sandbox/lf_contract_gate_test/nucleo_ci/saly_nucleo_onboarding_vectores_v1.json). En saly.nucleo_nodos existen EMPRESAS y CARGA_MASIVA. No se acreditó pantalla propia, tabla operativa de trabajadores ni función de este flujo en el esquema saly. Una definición candidata no prueba ejecución.

## TO-BE propuesto

Seleccionar vínculo → comparar cambios → preservar identidad y contacto validado. Para reactivar, comprobar RRHH, elegibilidad y resolución de rechazo. MAKER requiere CHECKER, CHECKER autoaprueba su solicitud. Tras término contractual exigir nuevo onboarding aplicable, contrato, autorización de descuento y firma. Preservar cierre anterior.

Decisión del dueño del 22/12. Cada registro termina APROBADO o RECHAZADO con todos sus motivos y acciones. Si falta definición, RECHAZADO y explicitar el dato o decisión faltante. No crear estados intermedios por registro. La aprobación de lote se trata aparte.

### Recorrido revisado tras la auditoría

El recibo, el SHA y la medición del paso 50 corresponden al [mapa anterior](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/38f02e96c46ccfe651ee5b28611f53da99415cbe/docs/saly/trabajadores/mantenimiento_reactivacion.md). Esta revisión documental conserva la numeración. No se volvió a ejecutar el perfil.

La edición conserva la situación del trabajador. Solo una reactivación explícita llega a la decisión de rol.

| Origen | Condición o acción | Destino |
|---|---|---|
| VALIDAR | Empresa, autoridad, identidad o datos insuficientes o caso indefinido. Corregir o acreditar. Acumular los motivos y acciones de corrección. | RECHAZADO |
| START | Recibir datos y evidencia sin alterar el vínculo | VALIDAR |
| VALIDAR | Solo cambio laboral o económico permitido por esquema y sin cambio de situación | EDITAR |
| EDITAR | Conservar identidad y estado. CMO-004 v2 | APROBADO |
| VALIDAR | Cambio de identidad, contacto validado o reactivación implícita. Usar canal apropiado y separar operaciones. | RECHAZADO |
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

[Adenda SALY v4.2 §8, D-23](https://drive.google.com/open?id=1hXEEO2BoPpCdvVlrhwuVn3mLs16OBOeG), 19:58 y 20:03. La solicitud de MAKER espera la decisión, sin dictamen intermedio del registro. Si no hay CHECKER, contactar a SALY. Alta individual o carga para reactivar exige nuevo onboarding, contrato y revalidación de identidad. La exigencia contractual del botón Activar queda abierta. ONB-016 cubre el término contractual y ONB-031 v2 no permite eludirlo. Las filas 16–17 aplican el rechazo por indefinición del dueño, sin inferir restitución.

### Verificación histórica y escenarios de la revisión

[Medición inicial 5/6](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6045#issuecomment-7942795490). **Medición estructural histórica T05 ⑤ · 6/6** sobre el paso 50 persistido. 11 nodos y 17/17 aristas cotejadas por origen, condición y destino.

La edición no activa. La reactivación de MAKER pasa por revisión. La de CHECKER pasa por autoaprobación. Ambas llegan al control contractual ONB-016.

Se verificaron fuentes y límites del AS-IS, candidata con acción correctiva, dos terminales con motivos acumulados, conectividad desde el inicio hasta una salida, decisiones enlazadas con rechazo por defecto y rutas diferenciadas. Los escenarios de negocio son propuestas sin ejecución productiva.

| Caso | Resultado esperado |
|---|---|
| Solo cambio laboral o económico permitido por esquema y sin cambio de situación | Conservar identidad y estado. CMO-004 v2 |
| CHECKER inicia reactivación según ONB-015 | Autoaprobar solo la reactivación iniciada por CHECKER |
| Tras término contractual con onboarding aplicable, nuevo contrato, autorización independiente y firma nueva | Preservar contrato cerrado sin duplicar identidad ni habilitar retiros |
| Activar sin base contractual definida | RECHAZADO con motivos, sin restablecer vínculo |
| MAKER sin conformidad CHECKER | RECHAZADO sin reactivar |

## Candidata para R2 · SALY-TRA-002

- Condición propuesta cuando tra_edicion_reactiva es verdadero. La edición de datos cambia por sí sola la baja a activo.
- Efecto BLOQUEAR. Rechazar el cambio de situación y dirigir a Activar sin levantar bloqueos.
- Parámetros de evaluación — situación anterior, acción, rol, autorizaciones, causal de término.
- Autoridad propuesta del dueño SALY. Derivación para revisión a partir de las referencias citadas, sin aprobación de la formulación.
- Casos de prueba propuestos
  - contacto ya validado → rechazar edición y derivar a Onboarding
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

## Recibo histórico anterior a la corrección

Procesos SALY · 11/11 COMPLETED · EXEC-PROFILE-GATE2-798950ACD09D493C5772EF03 · [entrada](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6626) → [proceso y G05](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6627) → [juicio en contexto](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6628).

Huella del candidato `edfad30ecda4a12f780f7c75a81b6c4a01122280c44077bf4c62c49546d1f6e2`. Sin ejecución de casos de negocio ni promoción.
