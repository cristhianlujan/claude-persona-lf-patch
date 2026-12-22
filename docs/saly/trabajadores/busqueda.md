# SALY · Trabajadores · Búsqueda

**Procesos SALY · 11/11 · PASS en contexto** · EXEC-PROFILE-GATE2-40D368EA44A4C6748904315E

[Pedido](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6815) → [Mapa y validación](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6817) → [Juicio](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6819). SHA-256 del candidato `ed8ccfd820b6c1540426a722cbb5f3c86d53281bced3ee3f50083d9128f8ba50`.

## AS-IS y fuentes

D-23 aparece como autoridad de CMO-004 y CMO-026. Esas referencias no definen filtros, acceso ni resultados de búsqueda.

Lectura de saly.nucleo_regla_versiones por código y versión. Reutilizar estas referencias sin recrearlas.

- SALY-CMO-004 v2 · CANDIDATA · CMO-DEC-20261201. CMO no modifica tipo/número documental, nombres, apellidos, nacimiento, contacto validado ni datos bancarios del colaborador. La empresa mantiene exclusivamente campos laborales y económicos autorizados por esquema versionado; en discrepancia consume ONB-004/028 y conserva historial. Bloquear cualquier intento de alterar los campos excluidos. Binding pendiente.
- SALY-CMO-026 v2 · CANDIDATA · D-23. Portal dispone de carga individual, mantenimiento y baja masiva e individual con variantes como la carga; detalle fuera de alcance. Definición de negocio; binding runtime pendiente. La existencia de estos canales no autoriza dar de baja ni reactivar en la carga de altas.
- SALY-ONB-031 v2 · CANDIDATA · Baja no inicia por sí misma; consumir autorización RRHH, canales 013, MAKER/CHECKER 014/015 y estado activo elegible 010. Rechazo previo requiere resolución acreditada y autoridad; no levantar seguridad ni habilitar por mera carga. La autorización de reactivación no elude la nueva evidencia contractual de ONB-016.

Contraste en repo con [vectores CMO](../../../sandbox/lf_contract_gate_test/nucleo_ci/saly_nucleo_carga_masiva_vectores_v1.json) y [ONB](../../../sandbox/lf_contract_gate_test/nucleo_ci/saly_nucleo_onboarding_vectores_v1.json). En saly.nucleo_nodos existen EMPRESAS y CARGA_MASIVA. No se acreditó pantalla propia, tabla operativa de trabajadores ni función de este flujo en el esquema saly. Una definición candidata no prueba ejecución.

## TO-BE propuesto

Propuesta por validar. Delimitar empresa y permiso acreditado → consultar criterio permitido → mostrar coincidencias autorizadas o resultado vacío → seleccionar vínculo sin cambiarlo.

Decisión del dueño del 22/12. Cada registro termina APROBADO o RECHAZADO con todos sus motivos y acciones. Si falta definición, RECHAZADO y explicitar el dato o decisión faltante. No crear estados intermedios por registro. La aprobación de lote se trata aparte.

### Recorrido revisado tras la auditoría

El recibo, el SHA y la medición del paso 50 corresponden al [mapa anterior](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/38f02e96c46ccfe651ee5b28611f53da99415cbe/docs/saly/trabajadores/busqueda.md). Esta revisión documental conserva la numeración. No se volvió a ejecutar el perfil.

Una consulta válida sin coincidencias termina correctamente sin seleccionar un vínculo. APROBADO se refiere a la consulta, no al trabajador.

| Origen | Condición o acción | Destino |
|---|---|---|
| VALIDAR | Empresa, autoridad, identidad o datos insuficientes o caso indefinido. Corregir o acreditar. Acumular los motivos y acciones de corrección. | RECHAZADO |
| START | Recibir datos y evidencia sin alterar el vínculo | VALIDAR |
| CONSULTAR | Propuesta sin validar. Resultado incierto o ámbito no verificable. Verificar autorización y repetir consulta. Acumular los motivos y acciones de corrección. | RECHAZADO |
| VALIDAR | Propuesta sin validar. Permiso y ámbito de lectura acreditados, criterio admitido | CONSULTAR |
| CONSULTAR | Propuesta sin validar. Cero coincidencias verificadas | SIN_COINCIDENCIAS |
| SIN_COINCIDENCIAS | Propuesta sin validar. Mostrar resultado vacío y terminar sin selección | APROBADO |
| CONSULTAR | Propuesta sin validar. Una o más coincidencias autorizadas | CON_COINCIDENCIAS |
| CON_COINCIDENCIAS | Propuesta sin validar. Mostrar lista y permitir selección sin mutación | ELEGIR |
| ELEGIR | Propuesta sin validar. Selección ajena al conjunto autorizado. Restablecer consulta. Acumular los motivos y acciones de corrección. | RECHAZADO |
| ELEGIR | Propuesta sin validar. Se elige un vínculo autorizado | SELECCIONAR |
| SELECCIONAR | Propuesta sin validar. Mostrar ficha en modo lectura | APROBADO |
| ELEGIR | Propuesta sin validar. El usuario cierra sin seleccionar. Sin cambios. | APROBADO |

Las actividades no son estados del registro. Las únicas salidas terminales son APROBADO y RECHAZADO.

**Solo 1–2 tienen sustento en el recuento de Calidad.** Las filas 3–12 son hipótesis de diseño, incluidos los ejemplos inferiores. Si falta definición, rechazar con todos los motivos. La [adenda D-23 §8](https://drive.google.com/open?id=1hXEEO2BoPpCdvVlrhwuVn3mLs16OBOeG) acredita empleados cargados y estados en Administración. No define el buscador, sus permisos ni sus salidas.

**Salida transversal omitida en la fila 9**. Desde cualquier punto, incluida una ficha autorizada, intento de escritura → RECHAZADO con todos los motivos, sin cambios y con remisión al canal correspondiente (SALY-TRA-005 v1, candidata). La selección ajena es otra hipótesis. La salida transversal se documenta aparte y no aumenta el denominador.

### Verificación histórica y escenarios de la revisión

[Medición inicial 5/6](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6045#issuecomment-7942795490). **Medición estructural histórica T05 ⑤ · 6/6** sobre el paso 50 persistido. 9 nodos y 12/12 aristas cotejadas por origen, condición y destino.

Un conjunto vacío termina sin seleccionar. Solo una lista con coincidencias conduce a la selección opcional. No se infieren permisos de CMO-004/026.

Se verificaron fuentes y límites del AS-IS, candidata con acción correctiva, dos terminales con motivos acumulados, conectividad desde el inicio hasta una salida, decisiones enlazadas con rechazo por defecto y rutas diferenciadas. Los escenarios de negocio son propuestas sin ejecución productiva.

| Caso | Resultado esperado |
|---|---|
| Cero coincidencias verificadas | Mostrar resultado vacío y terminar sin selección |
| Una o más coincidencias autorizadas | Mostrar lista y permitir selección sin mutación |
| Se elige un vínculo autorizado | Mostrar ficha en modo lectura |
| Selección fuera de alcance | RECHAZADO sin exposición de datos |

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

## Recibo histórico anterior a la corrección

Procesos SALY · 11/11 COMPLETED · EXEC-PROFILE-GATE2-4716BC08240C597061734CBE · [entrada](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6636) → [proceso y G05](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6637) → [juicio en contexto](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6638).

Huella del candidato `809c3db38f27b3c4526005fd088537be9bff25fdc0f97fea1a29f0f7ad14b981`. Sin ejecución de casos de negocio ni promoción.
