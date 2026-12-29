# Reglas como datos — referencia de API y consumo
<!-- indice: {"tarea": "Juzgar una regla candidata", "seccion": "15-acción-juzgar", "envio": "Issue con lf-profile-resume-governed"} -->
<!-- indice: {"tarea": "Publicar una regla", "seccion": "16-acción-promover", "envio": "Issue con lf-profile-resume-governed"} -->
<!-- indice: {"tarea": "Deprecar una regla", "seccion": "17-acción-deprecar", "envio": "Issue con lf-profile-resume-governed"} -->
<!-- indice: {"tarea": "Leer qué reglas rigen en un módulo", "seccion": "18-plataformanucleo_reglas_efectivas_v1", "envio": "Consulta SQL de solo lectura", "tipos": ["REGLA"]} -->
<!-- indice: {"tarea": "Consultar cuánto lleva esperando el CI", "seccion": "activación-y-consulta", "envio": "Consulta SQL de solo lectura", "piezas": ["ci_wait_age_seconds"]} -->

## R2 A · API de reglas por negocio (candidata, 22/12/2026)

**Entrada.** Issue abierto con un objeto JSON sin Markdown y etiqueta
`lf-profile-resume-governed`. El workflow autorizado en main envía OIDC al
caller, acción `nucleo_rule_governed_v1`. Edge conserva el objeto y calcula su
huella. La RPC verifica identidad del dueño, firma, alcance, vigencia y preimagen.
Se mantienen 60 000 caracteres en el Issue y 65 536 bytes en Edge. Dividir por
tamaño y por negocio, con un run nuevo por lote. No enviar credenciales.

| Campo | Contrato |
|---|---|
| schema_version | LF_NUCLEO_RULE_REQUEST_V1 |
| negocio | plataforma (por omisión), lf_ops o saly. Un valor por Issue |
| reglas | Lista no vacía en orden de ejecución. Para una sola regla también se admiten los campos de fila directamente en la raíz |
| Fila | op, regla, expected_version, expected_hash, payload y opcionalmente catalogo para proponer |
| Pin | 0 y null en alta. Para el resto usar versión y SHA-256 del **paquete** del negocio, obtenidos de la puerta o su recibo |
| proponer | Ficha completa y pruebas según PROPUESTA vigente. Plataforma v3 conserva validation_report. lf_ops y saly v2 conservan controles y proyectan sus bloqueantes a ese informe |
| juzgar | G05 primero. hash_evaluado igual al de paquete, regla, veredicto, puntajes de la rúbrica vigente, juez, modo CONTEXTO_ACTUAL, revisor_es_productor true, llamadas_modelo 0 y evidencia_ref. En saly, aprobacion_perfil acredita al perfil que aprueba (§2.8) |
| promover | decision según contrato. Requiere mandato de publicación. Con nota de 85 o más puede publicar automáticamente. En SALY exige además la aprobación de un perfil (§2.8) |
| deprecar | autoridad vigente y motivo. La puerta usa la versión publicada vigente y su hash de versión |

### Cómo agregar un módulo

1. Leer el padre y el ámbito del negocio en nucleo_nodos y sus parámetros.
   Adjuntar a la primera propuesta únicamente las altas necesarias. Las claves
   siguientes son listas de objetos, en orden de inserción.

| catalogo | Campos |
|---|---|
| nodos | codigo, padre, nota. Nivel MODULO |
| familias | codigo, dominio, origen, descripcion, tipo, estado y min_pruebas (por defecto EN_FORMACION y 2) |
| autoridades | codigo, tipo, descripcion con referencia a la decisión real |
| hechos | codigo y campo_id, o tabla_ref y columna_ref, o tipo_dato, unidad y descripcion |
| vocabulario | familia, hecho, origen |
| casuisticas | familia, naturaleza, codigo, descripcion, forma opcional |

2. Vincular alcance, familia, autoridad, condición, efecto y pruebas de la ficha.
   Las guardas de cada tabla permanecen activas. Una colisión o propuesta
   rechazada revierte sus altas. Las demás filas conservan su resultado.
   El [ejemplo ejecutable PG17](../../../supabase/tests/lf_nucleo_rule_business_pg17.sql)
   crea el mismo módulo ficticio en dos negocios y revierte la prueba completa.
3. Recuperar el recibo y revisar la candidata antes de juzgar. Para corregir
   origen usar `op=proponer` y `payload.tipo=REVISION` con ficha completa,
   pruebas, version_anterior, hash_anterior (version_sha256), motivo_revision
   y origen.proponente acreditado por la fuente de origen. Mantener solicitante.
   Si falta autor real, recuperar la evidencia antes de enviar. El control 10
   devuelve SIN_CAMBIOS si solo cambia origen. Incluir una aclaración sustentada
   en la descripción o una prueba pertinente. Conservar historial y volver a
   evaluar el paquete nuevo. No trasladar el juicio anterior.

**Salida.** Una fila devuelve receipt y result. El lote devuelve results en el
mismo orden, con receipt.identity.negocio e indice desde 1, identidad OIDC,
request_sha256 del sobre, hashes de versión y paquete, disposition y receipt_sha256.
El evento GOVERNANCE_AUDIT incluye negocio, recibo y resultado. Repetir el mismo
run y sobre recupera los recibos originales. Otro contenido exige un run nuevo.
OK confirma transporte. Revisar cada disposition y result.code/action antes de
continuar. Una fila sin identidad válida recibe rechazo_fila y regla null.
Negocio desconocido bloquea el sobre. Corregir el negocio antes de reenviar.
Las referencias a juicios independientes más abajo son evidencia histórica.

## 0. Encabezado

**Pieza:** Núcleo normativo / reglas como datos (PDP y PEP).  
**Documento:** v2.5 · 2026-12-18, Lima. P2c cerrado: productor activo y cuatro reglas publicadas en sombra con juicio, recibos y readback de vigencia.
**Origen publicado:** #5698 merge 52e816f4 (paquete), #6031 merge 7b0761ef, #6032 merge 7e1a552e, #6033 merge 406f80f9.  
**Control de auditoría 9:** plantilla obligatoria. Cada PR siguiente que modifique esta pieza actualiza esta referencia, estados y evidencia en su mismo diff. No aprobar sin documentación de consumo.

| Pieza | Estado al corte |
|---|---|
| [#6031](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6031) P1 | PUBLICADA. Migración 20261216230000: efectos ESPERAR/CORREGIR, catálogo de errores con acción, nodos PEP. |
| [#6032](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6032) P1b | PUBLICADA. Migración 20261216232000: control de código de resultado, contradicción y reporte íntegro. |
| [#6033](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6033) P2 | PUBLICADA. Migración 20261216234500: administración por Issue/OIDC, G05 y auditoría. Instalación no equivale a acreditación live de cada operación. |
| [#6037](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6037) P2b | PUBLICADA. Migración 20261217004500, observación CI, catálogo y tres propuestas. |
| [#6041](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6041) P2j | PUBLICADA. Migración 20261217042000, registro de juicios. |
| P3 / P3b | Publicados #6051 y #6055. Falta acreditar el consumo de estas tres versiones en sombra. |

<a id="p2c"></a>
### P2c · Corte del 17 de diciembre de 2026

En el primer corte las tres reglas eran CANDIDATA v1 con proponente GPT, impacto REVISAR y plazo de 14 días; sus fechas eran NULL. El segundo corte, abajo, acredita dos promociones a sombra, no consumo exigible. ETAPA.ADMISION aplica por HEREDA a MODULO.D06. La herencia identifica el alcance y queda pendiente el recibo de consumo sin efectos.

| Regla | Propuesta | Evento G05 y run OIDC (intento 1) | package_sha256 |
|---|---|---|---|
| ENF_CI_PENDING | [#6067](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6067) | [23032](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50146674340) | `ba8570be7c413453c5a777d4b5d7e7b54460978f55f09707ca0f2a1cc7e9ce7c` |
| ENF_CI_STALLED | [#6068](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6068) | [23033](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50146947415) | `92841e99a6d81eea993006a8accb9297830b6f81a1c15de8ef6a196ae3223b63` |
| ENF_CI_REJECTED | [#6069](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6069) | [23034](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50147172950) | `5b31615ef8bbdd63beada51c86c8467a1cf25fda2530c3652016556c2277859e` |

Los tres recibos coinciden con lf_eventos. Las 16 pruebas registradas reproducen los resultados esperados. Con NUCLEO.CI_STALL_AFTER_SECONDS en 1800, PENDING espera ante UNDETERMINED o NONTERMINAL por debajo del umbral. STALLED pide corregir por D07 desde el umbral para NONTERMINAL. REJECTED pide corregir según el informe del rechazo terminal de PASE. TERMINAL_PASS no activa ninguna.

No repetir propuestas. Se cerró el primer lote con tres juicios auténticos; conservar historia y pines. Seguir §3.1 solo con juicio vigente, decisión aplicable y autorización del dueño. Verificar por versión fechas separadas por 14 días y observación de D06 sin efectos anticipados.



### P2c · Continuación: corte 17:20 Lima y ejecución posterior

Mandato del dueño: promover únicamente STALLED y REJECTED tras PASS, corregir PENDING v1 DEVOLVER, nueva regla para agotamiento de lectura indeterminada, todo con sombra de 14 días. No se cambian STALLED/REJECTED ni P4/P5.

| Regla | Juicio registrado | Evento / juicio DB | Disposición de juicio |
|---|---|---|---|
| ENF_CI_STALLED v1 | [#6072](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6072) | 23035 / 94 | JUICIO_REGISTRADO · PASS |
| ENF_CI_REJECTED v1 | [#6073](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6073) | 23036 / 95 | JUICIO_REGISTRADO · PASS |
| ENF_CI_PENDING v1 | [#6074](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6074) | 23037 / 96 | JUICIO_REGISTRADO · DEVOLVER |

Los juicios son CLAUDE, INDEPENDIENTE, revisor_es_productor=false, sobre los package_sha256 del primer corte; PENDING v1 permanecía candidata al corte, sin aprobación; la revisión v2 del 18/12 la deja DESCARTADA, preservando su juicio. CAL_ACCIONABLE y COH_EFECTO=0 por UNDETERMINED sin plazo. Los dos PASS se promovieron con payload vacío; no se necesitó decisión MANUAL. Los recibos G05 se cotejaron con los eventos y los hashes persistidos.

| Regla/versión | Issue / run | Disposición / evento | publicada_desde UTC | exigible_desde UTC | plazo_ok / en_sombra |
|---|---|---|---|---|---|
| ENF_CI_STALLED v1 | [#6075](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6075) / [50171235366](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50171235366) | PROMOVIDA_AUTO / 23038 | 2026-12-17T22:18:21.615408+00:00 | 2026-12-31T22:18:21.615408+00:00 | true / true |
| ENF_CI_REJECTED v1 | [#6076](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6076) / [50171414587](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50171414587) | PROMOVIDA_AUTO / 23039 | 2026-12-17T22:19:26.680696+00:00 | 2026-12-31T22:19:26.680696+00:00 | true / true |

Readback: PUBLICADA, ETAPA.ADMISION/HEREDA, ambas fechas exactas +14 días; no se infiere aplicación efectiva de D06 a partir de fechas. Las dos respuestas íntegras del log terminal phase=NUCLEO_RULE, con todos los campos de primer nivel, son:

```json
{
  "http_status": 200,
  "phase": "NUCLEO_RULE",
  "reply": {
    "outcome": "OK",
    "receipt": {
      "disposition": "PROMOVIDA_AUTO",
      "evidence_schema_version": "nucleo-rule-governed-receipt/v1",
      "identity": {
        "actor_id": "259964988",
        "repository": "cristhianlujan/claude-persona-lf-patch",
        "run_attempt": "1",
        "run_id": "50171235366",
        "workflow_ref": "cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main",
        "workflow_sha": "20922a8616bf3168d2a65b27868c31d2ac47f8d7"
      },
      "op": "promover",
      "package_sha256": "92841e99a6d81eea993006a8accb9297830b6f81a1c15de8ef6a196ae3223b63",
      "receipt_sha256": "87553bc119b0d07c3a929ef20af27d0fb87496fdbfd76ac501373e658d58c62a",
      "regla": "ENF_CI_STALLED",
      "request_sha256": "eabb1358e9639540fac3b4756b3cb4fa36109093ea09d1c384bd0cb442023772",
      "version": 1,
      "version_sha256": "d628f848885f8bc35864caf9561cd0c7f2c3f4f4147d872c5964630e327e7421"
    },
    "replayed": false,
    "result": {
      "componentes": {
        "calidad": 1,
        "frescura": 1,
        "juicio": true,
        "profundidad": 1,
        "semantica": 1
      },
      "decision": "AUTO",
      "evaluacion_id": 94,
      "hash_paquete": "92841e99a6d81eea993006a8accb9297830b6f81a1c15de8ef6a196ae3223b63",
      "motivos": [],
      "nota": 100,
      "regla": "ENF_CI_STALLED",
      "resultado": "PROMOVIDA_AUTO",
      "version": 1
    }
  },
  "verified": true
}
```

```json
{
  "http_status": 200,
  "phase": "NUCLEO_RULE",
  "reply": {
    "outcome": "OK",
    "receipt": {
      "disposition": "PROMOVIDA_AUTO",
      "evidence_schema_version": "nucleo-rule-governed-receipt/v1",
      "identity": {
        "actor_id": "259964988",
        "repository": "cristhianlujan/claude-persona-lf-patch",
        "run_attempt": "1",
        "run_id": "50171414587",
        "workflow_ref": "cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main",
        "workflow_sha": "20922a8616bf3168d2a65b27868c31d2ac47f8d7"
      },
      "op": "promover",
      "package_sha256": "5b31615ef8bbdd63beada51c86c8467a1cf25fda2530c3652016556c2277859e",
      "receipt_sha256": "29dc94cf75fc4be4f531f2adaab2cd8082d9acc1e6bd87a6096d59276f8cca6c",
      "regla": "ENF_CI_REJECTED",
      "request_sha256": "7c2b8c53e0f42523dc2e7e965f643a458af5a81a0049bd29e33fa3f9316a19b9",
      "version": 1,
      "version_sha256": "f4afa828d397c1cc5dc76b43b67be428cbc54fe5b9a5b7fbbf3621a308bfbe18"
    },
    "replayed": false,
    "result": {
      "componentes": {
        "calidad": 1,
        "frescura": 1,
        "juicio": true,
        "profundidad": 1,
        "semantica": 1
      },
      "decision": "AUTO",
      "evaluacion_id": 95,
      "hash_paquete": "5b31615ef8bbdd63beada51c86c8467a1cf25fda2530c3652016556c2277859e",
      "motivos": [],
      "nota": 100,
      "regla": "ENF_CI_REJECTED",
      "resultado": "PROMOVIDA_AUTO",
      "version": 1
    }
  },
  "verified": true
}
```

#### Reparación de PENDING: diagnóstico histórico y preparación (17/12)

- Al corte histórico, en catálogo vivo solo existían `ci_observation_state` y `ci_run_age_seconds` para CI. `private.lf_ci_run_observation_facts_v1` (#6037, `supabase/migrations/20261217035505_lf_nucleo_ci_observation_v1.sql`) deja age0 NULL para evidencia ausente, inválida, sujeto distinto y terminal sin veredicto PASE. No sustituirlo por 0, ni fingir que `UNDETERMINED AND ci_run_age_seconds >= umbral` funciona.
- P3b (#6055) ya tiene deadline acotado, backoff y salida D07 por `lf_d06_transition_ci_v1`: no ampliar la espera del carrier. El origen disponible para una edad de espera verificable es `private.lf_execution_transition_receipts_v1.recorded_at`, identidad/ocurrencia/run exactos, verificación de receipt_sha256 y reloj del servidor. Un primer tick debe persistir ancla; ticks/reintentos del mismo episodio conservan ancla, no reinician por lectura fallida. Una observación extranjera no puede fijar el reloj. Si falta ancla no se declara PASS; se conserva la salida acotada ya instalada.
- Declaración candidata al 17/12, **entonces no aplicada**; publicada después por #6081, calificada por #6084 y activada por #6085 (ver §6), sin nuevas tablas, mismo vocabulario/parametrización. La puerta #6033/#6041 ofrece solo proponer/juzgar/promover/deprecar; no hay operación de registro de hechos por Issue. El control 4 de `nucleo_regla_proponer_v1` rechaza hechos fuera del vocabulario. Aplicar solo por ACTUALIZACION_DB_LF → migración clasificada → PASE/PG17 → Train, coordinada con #6066 (P4 sustituye la transición D06); no escritura directa. No basta registrar el catálogo: acreditar el productor y su compatibilidad antes de juicio/promoción.
```sql
-- Propuesta de datos, NO ejecutar directamente.
INSERT INTO plataforma.nucleo_hechos(codigo,tipo_dato,unidad,descripcion)
VALUES ('ci_wait_age_seconds','number','segundos',
 'Edad gobernada de espera CI: edad de corrida verificada cuando NONTERMINAL; edad del episodio de espera persistido cuando UNDETERMINED, calculada por reloj servidor y sujeto exacto.');
INSERT INTO plataforma.nucleo_familia_vocabulario(familia,hecho,origen)
VALUES ('TIMEOUT_RETRY','ci_wait_age_seconds','CURADO');
-- Reusar NUCLEO.CI_STALL_AFTER_SECONDS; unidad compatible segundos.
```
- Revisión compatible de productor/resolución: no cambiar semántica de ci_run_age_seconds ni versiones STALLED/REJECTED; ci_wait_age_seconds=ci_run_age_seconds para NONTERMINAL; para UNDETERMINED, elapsed desde ancla persistida del mismo episodio. Sin valor válido → ruta fail-closed con deadline/acción D07 existente, nunca permiso. El plan P4 ya modifica public.lf_execution_transition_decide_v1; no modificar su rama. Calificar la extensión del productor sobre la revisión que resulte del frente P4, con pruebas SQL de evidencia ausente, intento distinto, primer tick y continuidad, frontera -1/0/+1, regresión no terminal y PASE exacto, sin reset ni nueva autoridad. Antes de promover ambas reglas, exigir recibos G05 de propuesta, juicio en el mismo contexto real, y readback del hecho/productor.

| Issue preparado al 17/12 | Regla y pin | Efecto / condición | Estado histórico (estado vivo en §6) |
|---|---|---|---|
| [#6077](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6077) | ENF_CI_PENDING REVISION v2; expected_version=1, expected_hash=package de #6067, hash_anterior=version de #6067 | ESPERAR si NONTERMINAL o UNDETERMINED y ci_wait_age_seconds < parámetro | CUERPO RAW PREPARADO, no etiquetado, no CANDIDATA |
| [#6078](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6078) | ENF_CI_UNDETERMINED_EXPIRED NUEVA, expected_version=0, expected_hash=null | CORREGIR si UNDETERMINED y ci_wait_age_seconds >= parámetro | CUERPO RAW PREPARADO, no etiquetado, no CANDIDATA |

Los cuerpos contienen 12 pruebas declarativas cada uno, 24/24 en evaluación local de la condición (no PG17, no G05 live) y 0 solapamientos para los 12 pares estado/edad del borde. Se conserva el código instalado TIMEOUT_RETRY_CI_READER_EXHAUSTED y su acción de recuperar el mismo sujeto con lector servidor y respaldo autenticado; descripción exige no declarar PASS. Los cuerpos se prepararon desde la cuenta del dueño; no enviarlos antes del readback del hecho, porque sería rechazo conocido de vocabulario. Reconciliar pin de PENDING v1 y la ausencia de la nueva regla antes de aplicar etiqueta `lf-profile-resume-governed` a cada Issue (no duplicar). Solo luego del recibo CANDIDATA y el paquete exacto están habilitados los dos juicios CLAUDE. Promover tras PASS por la misma ruta y comprobar +14 días. El 17:20 Lima el dueño autorizó las propuestas y promoción de las dos PASS, no falsificar productor ni proclamar aplicada la declaración.

### Para quién es

| Consumidor | Responsabilidad y alcance |
|---|---|
| D06 — PEP admisión/enforcement | `MODULO.D06`, hijo de `ETAPA.ADMISION`: decide continuidad según paquete y evidencia; P3 pendiente. |
| D07 — PEP corrección | `MODULO.D07`, hijo de `ETAPA.CORRECCION`: atiende causas, acciones y reevaluación autorizadas; no decide publicación normativa. |
| PASE — PEP validación | `MODULO.PASE`, hijo de `ETAPA.VALIDACION`: emite validación determinista y juicio final de CI; comparte la herramienta de validación. |
| Creator — PEP construcción | `MODULO.CREATOR`, hijo de `ETAPA.CONSTRUCCION`: consume las obligaciones aplicables al alcance y contrato de construcción, sin codificar reglas de negocio en el runtime. |
| PEP futuro | Declara su nodo y contrato; recupera paquete y hechos con pines; aplica efectos solo con autoridad propia. |
| Administrador de reglas: agente, revisor, dueño | Propone, solicita juicio en el mismo contexto, promueve y depreca por ruta gobernada; dueño autoriza. El revisor abre Issues por `gh api` desde la cuenta del dueño ya autorizada. |

Los nodos publicados no prueban que todos estos PEP ya consuman el paquete de manera efectiva. Cada integración necesita calificación y readback propios.


### Flujo de uso

1. Administrador recupera ficha, autorización y pin → §1.3/1.4 → recibo de candidata §2.2.
2. El procedimiento del mismo contexto juzga según §1.5 → registra juicio.
3. Administrador promueve §1.6 → sombra/fecha exigible y readback §3.
4. PEP recupera contexto §1.9, nodo §1.8 y paquete §1.11 (lista §1.10 opcional) → fija manifest/digest y lee histórico §1.12 si reanuda.
5. PEP recupera hechos, valida G05 §1.14; CI §1.15 pendiente → cálculo §1.13 → aplica efecto solo con autoridad de transición, registra recibo y revalida.
6. Administrador depreca §1.7 → cierre de vigencia e histórico; retiro formal pendiente.

### Autenticación y permisos

El agente no obtiene service_role ni JWT: revisor usa gh api desde cuenta autorizada del dueño, Issues etiquetados disparan workflow `.github/workflows/lf-edge-deploy-credential-readback.yml` job native-profile-resume, entorno lf-edge-deploy, OIDC RS256 de Actions. Edge lf-profiles-governance-caller-v1 valida y llama RPC con service_role. Claims repo/main/workflow/event/env/actor/run/intento/tiempo; no se confunde identidad OIDC con identidad de modelo. ACL confirmada por pg_proc: wrapper postgres/service_role; G05 lf_governance_owner_v3/postgres/service_role; funciones plataforma del paquete/puertas solo postgres; no EXECUTE de anon, authenticated ni supabase_read_only_user. Binding interno no concede acceso directo. El conector RO verificó catálogo, firmas, ACL y datos, no ejecutó funciones sin permiso.

### Convenciones

- Hash de paquete incluye material/pruebas y, según contrato, ficha/código de resultado; hash de versión es distinto; nunca intercambiar. Wrapper deprecar verifica hash de paquete y pasa hash de versión a puerta.
- Errores: code/action/domain en failures de validation_report; errores singulares del wrapper code/action; funciones SQL de lectura pueden lanzar excepción o retornar status/reason, sin campo code/action, no inventarlos. §2.3/2.11 da correspondencias y acciones.
- Transporte OK no implica aceptación: disposition y readback son obligatorios. Idempotencia por run/intento + solicitud exacta; no repetir efecto al perder respuesta. Consultas puras reproducibles con pines/fecha exactos, no prometen inmutabilidad CURRENT.
- Ejemplos: solo se denominan **captura de respuesta** las salidas literales obtenidas de PG17/readback. En cada captura se mantienen **todos los campos de primer nivel**; si se omite contenido interno, se marca con `"..."` y se indica que es extracto editorial, no JSON para enviar. Los fixtures son aislados, no autoridad live. Aserción PASS no equivale a captura. Donde falta el objeto completo se marca CAPTURA PENDIENTE y se indica cómo obtenerlo en el replay sin efecto. Evidencia: PASE #5698 run 48544015570, #6033 run 49939994211, candidato #6037 run 49953703232, candidato #6041 run 49951472758. No se ejecutaron puertas con permisos no disponibles.

## 1. Referencia

### 1.1. public.lf_nucleo_rule_governed_v1

- **Tipo:** Función SQL SECURITY DEFINER, RPC interno del Edge.
- **Firma:** `public.lf_nucleo_rule_governed_v1(p_request jsonb, p_request_preimage text, p_request_sha256 text, p_oidc_token text) RETURNS jsonb`.
- **Estado:** PUBLICADO #6033 · merge `406f80f990b9362bd6acf7d35d29d50d84a8704f`.
- **Versión/ciclo:** v1 vigente para proponer/promover/deprecar; extensión compatible juzgar pendiente #6041. No operación retirar.
- **Permisos:** RPC: postgres y service_role; NO PUBLIC, anon, authenticated ni lector RO. El revisor abre/etiqueta Issue con gh api bajo cuenta del dueño autorizada. No exponer service_role ni JWT.
- **Efectos/idempotencia:** Verifica G05, preimagen/hash, RS256, claims y pin bajo lock; llama puerta; persiste recibo en public.lf_eventos atómicamente. Idempotente por run_id/run_attempt y request_sha256/identity; si replay no vuelve a escribir. Rechazo previo a recibo no implica evento.

**Parámetros**

| Nombre | Tipo | Obligatorio | Descripción / valores |
| --- | --- | --- | --- |
| p_request | jsonb | Sí | §2.1; op y payload exactos |
| p_request_preimage | text | Sí | Preimagen JSON equivalente, <=65536 bytes, calculada en Edge |
| p_request_sha256 | text | Sí | 64 hex calculados sobre preimagen UTF8 |
| p_oidc_token | text | Sí | JWT RS256 de workflow autorizado; no en Issue |

**Respuesta**

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| outcome | string | Siempre en respuesta RPC | OK o BLOCKED |
| receipt | object | OK | nucleo-rule-governed-receipt/v1 §2.2 |
| result | object | OK no replay | Resultado de puerta o code/action del rechazo |
| replayed | boolean | OK | true si mismo run/intento y solicitud ya registrada |
| code | string | BLOCKED | Código de admisión, pin o replay |
| action | string | BLOCKED | Acción concreta |
| validation_report | object | Admisión fallida | Reporte de dominios fallidos §2.3 |

**Errores**

| Código / estado | Cuándo ocurre | Acción |
| --- | --- | --- |
| NUCLEO_GOVERNED_ADMISSION_FAILED | G05, preimagen, firma, alcance, identidad, owner o tiempo inválidos | Corregir todos los failures antes de reenviar |
| NUCLEO_REQUEST_PIN_STALE | Versión/hash no son los actuales | Releer versión/hash paquete; no reescribir solicitud antigua |
| NUCLEO_OIDC_RUN_REPLAY_MISMATCH | Mismo run/intento con hash/identidad distinta | Reconciliar y emitir solicitud diferente por nuevo Issue/run |
| NUCLEO_DOOR_REJECTED | Excepción de puerta sin acción de catálogo | Revisar contrato y estado; no aceptar disposition RECHAZADA |
| NUCLEO_RECEIPT_INVALID | G05 del recibo falla; transacción revertida | Reconciliar contrato G05 y material antes de reintentar |

**Ejemplo de llamada y respuestas**

Fragmento ejecutable del test aislado `supabase/tests/lf_nucleo_rules_oidc_pg17.sql`, que inicializa `p`, `digest0`, `signed0` y clave RSA efímera; ejecutar el carrier PG17 publicado, no enviar estas fixtures a producción.
```sql
r:=public.lf_nucleo_rule_governed_v1(p,p::text,digest0,signed0);
r0:=public.lf_nucleo_rule_governed_v1(p,p::text,digest0,signed0);
-- negativo firmado/no firmado del mismo test:
r:=public.lf_nucleo_rule_governed_v1(p,p::text,encode(sha256(convert_to(p::text,'UTF8')),'hex'),'fake');
```


OK — captura íntegra pendiente (incluido receipt/result/replayed).

Error — captura íntegra pendiente (incluido validation_report si admisión fallida).

**Captura pendiente:** el log terminal acredita las aserciones, no serializa el objeto completo de esta llamada. No se presenta una proyección como respuesta. En el replay aislado del test referenciado, imprimir la variable de retorno inmediatamente después de la llamada y antes de las aserciones/rollback (`RAISE NOTICE 'API_RESPONSE %', r;` o `SELECT` del objeto completo, según el ejemplo). Conservar salida, SHA, run y caso exacto; no ejecutar mutaciones live para completar una captura.

**Evidencia:** [PG17 R-P2, PASE #6033, run 49939994211 / job 153925237019](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/49939994211/job/153925237019) · R_P2_PG17_PASS 12/12. Se proyectan campos asertados; hashes dinámicos se recuperan del recibo, no se inventan.


### 1.2. Edge nucleo_rule_governed_v1

- **Tipo:** Acción Edge.
- **Firma:** `POST /functions/v1/lf-profiles-governance-caller-v1 ; Authorization: Bearer <OIDC> ; {action:"nucleo_rule_governed_v1",request:object}`.
- **Estado:** PUBLICADO #6033 · merge `406f80f990b9362bd6acf7d35d29d50d84a8704f`.
- **Versión/ciclo:** v1 vigente; sin sucesor publicado específico al corte. Evolución por versión compatible, pines y readback; deprecación/retiro solo por gobernanza, sin borrar histórico.
- **Permisos:** Solo caller OIDC verificado, entorno lf-edge-deploy y cuenta del dueño para mutación. El Edge usa service_role internamente; cliente no lo obtiene.
- **Efectos/idempotencia:** Valida envelope, serializa preimagen canónica, calcula request SHA256 y llama §1.1. Sin tablas propias; hereda idempotencia RPC.

**Parámetros**

| Nombre | Tipo | Obligatorio | Descripción / valores |
| --- | --- | --- | --- |
| action | string | Sí | nucleo_rule_governed_v1 |
| request | object | Sí | §2.1, máximo preimagen 65536 bytes |
| Authorization | HTTP header | Sí | Bearer token OIDC válido de workflow |

**Respuesta**

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| HTTP status | integer | Siempre | 200 si outcome OK; 400 envelope; 409 BLOCKED; 502 excepción RPC |
| body | json | Siempre | §1.1, o error Edge con code/action/validation_report |

**Errores**

| Código / estado | Cuándo ocurre | Acción |
| --- | --- | --- |
| NUCLEO_EDGE_ENVELOPE_INVALID | Acción o claves adicionales inválidas | Enviar solo action y request |
| NUCLEO_EDGE_REQUEST_INVALID | request no objeto | Enviar objeto Issue exacto |
| NUCLEO_EDGE_OIDC_REQUIRED | Token ausente | Usar workflow autorizado |
| NUCLEO_EDGE_REQUEST_TOO_LARGE | Excede presupuesto | Reducir material |
| NUCLEO_EDGE_RPC_FAILED | Excepción RPC | Reconciliar recibo antes de reintentar |

**Ejemplo de llamada y respuestas**

Ejecutar test de integración del carrier ya existente: `deno test supabase/functions/lf-profiles-governance-caller-v1/nucleo_rule_test.ts`. Su llamada real usa `handleNucleoRule({action:NUCLEO_RULE_ACTION,request},"verified-fixture",rpc,respond)` con RPC stub para aislar transporte; firma real se verifica separadamente en §1.1.

OK — el stub de la prueba devuelve exactamente el objeto literal siguiente, **fixture definida en fuente, no captura del log**:
```json
{"outcome":"OK"}
```


Error — captura íntegra del body HTTP pendiente; el test aserta HTTP 400 y tres fallos. Para obtenerla, imprimir `await r.clone().text()` antes de consumir el body, y `r.status`.

**Captura pendiente:** el log terminal acredita las aserciones, no serializa el objeto completo de esta llamada. No se presenta una proyección como respuesta. En el replay aislado del test referenciado, imprimir la variable de retorno inmediatamente después de la llamada y antes de las aserciones/rollback (`RAISE NOTICE 'API_RESPONSE %', r;` o `SELECT` del objeto completo, según el ejemplo). Conservar salida, SHA, run y caso exacto; no ejecutar mutaciones live para completar una captura.

**Evidencia:** [nucleo_rule_test.ts](../../../supabase/functions/lf-profiles-governance-caller-v1/nucleo_rule_test.ts), [PG17 R-P2, PASE #6033, run 49939994211 / job 153925237019](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/49939994211/job/153925237019); test de transporte separado de mutación live.


### 1.3. Issue gobernado LF_NUCLEO_RULE_REQUEST_V1

- **Tipo:** Issue gobernado (API GitHub + carrier).
- **Firma:** `POST repos/{owner}/{repo}/issues {title,body}; POST repos/{owner}/{repo}/issues/{number}/labels {labels:["lf-profile-resume-governed"]}`.
- **Estado:** PUBLICADO #6033 · merge `406f80f990b9362bd6acf7d35d29d50d84a8704f`.
- **Versión/ciclo:** v1 vigente; sin sucesor publicado específico al corte. Evolución por versión compatible, pines y readback; deprecación/retiro solo por gobernanza, sin borrar histórico.
- **Permisos:** Revisor Claude abre Issue con gh api desde cuenta autorizada del dueño (actor_id=repository_owner_id=259964988). OIDC lo obtiene Actions; no bot alterno. El dueño autoriza efectos; no se envía automáticamente una mutación desde esta guía.
- **Efectos/idempotencia:** Crea Issue, etiqueta, dispara issues:labeled sobre Issue abierto no PR. Job native-profile-resume ejecuta parser/Edge y conserva artefacto. Reconciliar título/cuerpo/label/run antes de enviar; no duplicar Issue por timeout.

**Parámetros**

| Nombre | Tipo | Obligatorio | Descripción / valores |
| --- | --- | --- | --- |
| title | string | Sí | Identificable por op/regla/revisión/merge SHA |
| body | string | Sí | Exactamente un objeto JSON §2.1, <=60000 caracteres, sin Markdown |
| number | integer | Sí para etiqueta | Número del Issue creado/reconciliado |
| labels | array<string> | Sí | lf-profile-resume-governed |

**Respuesta**

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| number | integer | Creación GitHub | Número del Issue |
| labels | array | API de etiqueta | Etiqueta aplicada; no confirma ejecución |
| phase | string | Artefacto | NUCLEO_RULE |
| http_status | integer | Artefacto | HTTP Edge |
| verified | boolean | Artefacto | Chequeo identidad, operación y recibo |
| reply | object | Artefacto | §1.1; verificar disposition |

**Errores**

| Código / estado | Cuándo ocurre | Acción |
| --- | --- | --- |
| PROFILE_GOVERNED_ISSUE_TRIGGER_INVALID | Evento distinto de labeled, Issue cerrado/PR/repo inválido | Corregir Issue/label por ruta vigente |
| PROFILE_GOVERNED_ISSUE_BODY_JSON_INVALID | JSON inválido | Enviar JSON puro |
| NUCLEO_REQUEST_SCHEMA_INVALID | Envelope inválido | Corregir campos; recuperar reporte completo |
| NUCLEO_OIDC_OWNER_REQUIRED | Actor diferente del dueño | Usar autorización y cuenta vigente |

**Ejemplo de llamada y respuestas**

Receta ejecutable §3.1 solo con autorización; prueba publicada `python3 -m unittest discover -s sandbox/lf_contract_gate_test/profile_execution_runtime -p test_profile_resume_issue_request.py` verifica `test_nucleo_rule_issue_transport` con solicitud `proponer`.

OK — captura íntegra del parser/artefacto pendiente; el test aserta equivalencia completa de data.

Error — captura íntegra del error del parser pendiente; registrar todas las propiedades de la excepción y failures; no sustituir por un código aislado.

**Captura pendiente:** el log terminal acredita las aserciones, no serializa el objeto completo de esta llamada. No se presenta una proyección como respuesta. En el replay aislado del test referenciado, imprimir la variable de retorno inmediatamente después de la llamada y antes de las aserciones/rollback (`RAISE NOTICE 'API_RESPONSE %', r;` o `SELECT` del objeto completo, según el ejemplo). Conservar salida, SHA, run y caso exacto; no ejecutar mutaciones live para completar una captura.

**Evidencia:** [PG17 R-P2, PASE #6033, run 49939994211 / job 153925237019](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/49939994211/job/153925237019) + test_profile_resume_issue_request.py. No se abrió un Issue real para validar esta documentación.


### 1.4. Acción proponer

- **Tipo:** Issue gobernado → RPC → puerta SQL.
- **Firma:** `op=proponer; plataforma.nucleo_regla_proponer_v1(p jsonb,p_aplicar boolean) RETURNS jsonb`.
- **Estado:** PUBLICADO #6032 · merge `7e1a552e1a165e639bc2342857aa421111772e5c`; carrier PUBLICADO #6033 · merge `406f80f990b9362bd6acf7d35d29d50d84a8704f`.
- **Versión/ciclo:** v1 vigente; sin sucesor publicado específico al corte. Evolución por versión compatible, pines y readback; deprecación/retiro solo por gobernanza, sin borrar histórico.
- **Permisos:** RPC: postgres y service_role; NO PUBLIC, anon, authenticated ni lector RO. El revisor abre/etiqueta Issue con gh api bajo cuenta del dueño autorizada. No exponer service_role ni JWT. Puerta SQL directa: EXECUTE: postgres; NO PUBLIC, anon, authenticated, service_role ni supabase_read_only_user. Consumir mediante binding gobernado existente; no ampliar ACL. Ejemplos SQL solo PG17 aislado con rol de fixture, no por el conector RO.
- **Efectos/idempotencia:** p_aplicar=false valida sin escribir; wrapper usa true. Admisión positiva crea/revisa CANDIDATA, aplicación y pruebas; puede descartar candidata anterior por REVISION autorizada. Idempotencia por §1.1, no por reabrir Issue.

**Parámetros**

| Nombre | Tipo | Obligatorio | Descripción / valores |
| --- | --- | --- | --- |
| regla | string | Sí | Código de catálogo |
| expected_version | integer | Sí | Pin exacto, ver acción |
| expected_hash | string/null | Sí | Hash paquete, no hash_version |
| payload | object | Sí | Campos siguientes |
| payload.* | object | Sí | Ficha completa §2.4; NUEVA pin 0/null; CAMBIO/REVISION pin actual según puerta |
| p_aplicar | boolean | Sí en SQL | false dry-run; true candidata (wrapper) |

**Respuesta**

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| outcome | string | Siempre en respuesta RPC | OK o BLOCKED |
| receipt | object | OK | nucleo-rule-governed-receipt/v1 §2.2 |
| result | object | OK no replay | Resultado de puerta o code/action del rechazo |
| replayed | boolean | OK | true si mismo run/intento y solicitud ya registrada |
| code | string | BLOCKED | Código de admisión, pin o replay |
| action | string | BLOCKED | Acción concreta |
| validation_report | object | Admisión fallida | Reporte de dominios fallidos §2.3 |
| result.resultado | string | Resultado puerta | CANDIDATA / EVALUADA_SIN_ESCRIBIR / RECHAZADA |
| result.tipo | string | Puerta | Tipo resuelto |
| result.version | integer/null | Puerta | Versión asignada si escrita |
| result.clasificacion | JSON | Puerta | Clasificación de propuesta |
| result.bloqueantes, avisos | integer | Puerta | Contadores |
| result.controles | array | Puerta | n/control/ok/bloqueante/detalle; codigo y accion si falla |
| result.validation_report | object | Puerta | §2.3 |

**Errores**

| Código / estado | Cuándo ocurre | Acción |
| --- | --- | --- |
| NUCLEO_PROPUESTA_CONTROL_FALLIDO | Control determinista falla | Corregir todos los controles |
| NUCLEO_RESULTADO_CODIGO_INVALIDO | Falta código/acción registrada | Registrar acción de catálogo y codigo_resultado |
| NUCLEO_CONTRADICCION_REGLA / NUCLEO_CONTRADICCION_INDETERMINADA | Solapamiento o no demostrada disjunción | Reformular condiciones/efecto o ampliar evaluador |
| NUCLEO_REVISION_SCOPE_CONFLICT / VERSION_CONFLICT | Cambio concurrente | Releer aplicación y versión/hash |

**Ejemplo de llamada y respuestas**

Prueba publicada §1.1 (rechazo auditado) y `supabase/tests/lf_rules_as_data_p1b_pg17.sql`, dry-run `r:=plataforma.nucleo_regla_proponer_v1(p||'{"codigo_resultado":"NUCLEO_EFECTO_INVALIDO"}',false);` con p de fixture del test. Caso completo ENF_CI_PENDING §3.1, **pendiente**; candidato #6041 también prueba propuesta OK real del wrapper.

OK — **respuesta real histórica de la puerta en replay M1, anterior a la extensión #6032** (no es el envelope RPC actual; no contiene aún validation_report). Fuente: 2026-12-17T00:19:06.3198714Z NOTICE:  M1_PROPOSE M1-C01. Recorte interno en controles, marcado con `"..."`; todos los campos superiores originales:
```json
{
  "tipo": "NUEVA",
  "avisos": 0,
  "version": 1,
  "controles": [
    {
      "n": 0,
      "ok": true,
      "control": "Código libre",
      "detalle": "",
      "bloqueante": true
    },
    "..."
  ],
  "resultado": "CANDIDATA",
  "bloqueantes": 0,
  "clasificacion": "NUEVA"
}
```

**Respuesta de proponer vigente por RPC / #6032:** captura completa pendiente. El reporte completo de admisión del payload candidato está en §2.3.

Error — **respuesta real histórica de puerta anterior a #6032**, no envelope RPC. Fuente: 2026-12-17T00:19:06.3374946Z NOTICE:  M1_NEGATIVE_FIXED_COMMISSION. Se mantienen todos los campos de primer nivel y controles fallidos relevantes; recorte interno marcado:
```json
{
  "tipo": "NUEVA",
  "avisos": 0,
  "version": null,
  "controles": [
    {
      "n": 5,
      "ok": false,
      "control": "Sin datos fijos",
      "detalle": "Valores fijos en la condición: 3.5, 3.5. Reemplácelos por {\"param\":\"SCOPE.CLAVE\"} de lf_global_config.",
      "bloqueante": true
    },
    {
      "n": 15,
      "ok": false,
      "control": "Pruebas se ejecutan y pasan",
      "detalle": "entrada {\"m1_resumen_checkout_en_presentacion\": true, \"m1_resumen_checkout_corresponde_seleccion\": true} dio true y se esperaba false; entrada {\"m1_resumen_checkout_en_presentacion\": false, \"m1_resumen_checkout_corresponde_seleccion\": false} dio true y se esperaba false",
      "bloqueante": true
    },
    "..."
  ],
  "resultado": "RECHAZADA",
  "bloqueantes": 2,
  "clasificacion": "NUEVA"
}
```

**Error vigente #6032/#6033:** captura íntegra pendiente (incluido validation_report).

**Captura pendiente:** el log terminal acredita las aserciones, no serializa el objeto completo de esta llamada. No se presenta una proyección como respuesta. En el replay aislado del test referenciado, imprimir la variable de retorno inmediatamente después de la llamada y antes de las aserciones/rollback (`RAISE NOTICE 'API_RESPONSE %', r;` o `SELECT` del objeto completo, según el ejemplo). Conservar salida, SHA, run y caso exacto; no ejecutar mutaciones live para completar una captura.

**Evidencia:** [PG17 R-P2, PASE #6033, run 49939994211 / job 153925237019](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/49939994211/job/153925237019) · R_P1B_PG17_PASS 29/29; [PG17 candidato #6041, run 49951472758 / job 153964177475](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/49951472758/job/153964177475) 7/7 solo candidato. No hay acreditación de propuesta exitosa live por OIDC en el material revisado.


### 1.5. Acción juzgar

- **Tipo:** Issue gobernado → RPC → puerta SQL.
- **Firma:** `op=juzgar; plataforma.nucleo_juicio_registrar_v1(p jsonb) RETURNS jsonb`.
- **Estado:** PENDIENTE #6041 (e0db8c70). Puerta SQL interna existente; op pública no publicada.
- **Versión/ciclo:** Extensión de v1 propuesta; publicar después de #6037 y probar todas las ramas G05; no activar antes.
- **Permisos:** RPC: postgres y service_role; NO PUBLIC, anon, authenticated ni lector RO. El revisor abre/etiqueta Issue con gh api bajo cuenta del dueño autorizada. No exponer service_role ni JWT. Puerta SQL EXECUTE: postgres; NO PUBLIC, anon, authenticated, service_role ni supabase_read_only_user. Consumir mediante binding gobernado existente; no ampliar ACL. Ejemplos SQL solo PG17 aislado con rol de fixture, no por el conector RO.
- **Efectos/idempotencia:** Inserta juicio en el mismo contexto en nucleo_juicios con paquete exacto; recibo y evento atómicos; idempotencia de §1.1. No publica.

**Parámetros**

| Nombre | Tipo | Obligatorio | Descripción / valores |
| --- | --- | --- | --- |
| regla | string | Sí | Código de catálogo |
| expected_version | integer | Sí | Pin exacto, ver acción |
| expected_hash | string/null | Sí | Hash paquete, no hash_version |
| payload | object | Sí | Campos siguientes |
| payload.* | object | Sí | §2.8; versión CANDIDATA y hash_evaluado igual al paquete |

**Respuesta**

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| outcome | string | Siempre en respuesta RPC | OK o BLOCKED |
| receipt | object | OK | nucleo-rule-governed-receipt/v1 §2.2 |
| result | object | OK no replay | Resultado de puerta o code/action del rechazo |
| replayed | boolean | OK | true si mismo run/intento y solicitud ya registrada |
| code | string | BLOCKED | Código de admisión, pin o replay |
| action | string | BLOCKED | Acción concreta |
| validation_report | object | Admisión fallida | Reporte de dominios fallidos §2.3 |
| result.resultado | string | Éxito | JUICIO_REGISTRADO |
| result.juicio_id,version | integer | Éxito | ID y versión |
| result.calidad,semantica,coherencia | number | Éxito | Dimensiones 0..1 |
| result.aviso | object | PASS sin aprobacion_perfil y perfil obligatorio | code PERFIL_APROBACION_FALTANTE, familia, perfiles que pueden aprobar y action. No bloquea: el juicio queda guardado |
| result.code/action | string | Rechazo | Error y acción |

**Errores**

| Código / estado | Cuándo ocurre | Acción |
| --- | --- | --- |
| NUCLEO_JUICIO_PROPONENTE_NO_ACREDITADO | Origen sin proponente canónico | Proponer revisión gobernada, no inferir solicitante |
| NUCLEO_JUICIO_HASH_DISTINTO / NUCLEO_REQUEST_PIN_STALE | Hash de juicio/pin obsoleto | Releer y volver a juzgar |
| NUCLEO_JUICIO_RUBRICA_INCOMPLETA / VEREDICTO_INCOHERENTE | Criterio faltante o PASS bajo umbral | Completar rúbrica/observaciones y corregir veredicto |

**Ejemplo de llamada y respuestas**

**Solo sandbox candidato:** `supabase/tests/lf_nucleo_rule_governed_judgement_pg17.sql` crea req y token efímero: `r:=public.lf_nucleo_rule_governed_v1(req,req::text,encode(sha256(convert_to(req::text,'UTF8')),'hex'),token);`. Negativo del mismo test cambia `jsonb_set(req,'{payload,juez}','"GPT"')`. No ejecutable con op=juzgar contra #6033 publicado.

OK — captura íntegra pendiente de candidato #6041 (result y receipt completos).

Error — captura íntegra pendiente del autojuicio y del hash obsoleto. Solo aserciones registradas; no reconstruir receipt.

**Captura pendiente:** el log terminal acredita las aserciones, no serializa el objeto completo de esta llamada. No se presenta una proyección como respuesta. En el replay aislado del test referenciado, imprimir la variable de retorno inmediatamente después de la llamada y antes de las aserciones/rollback (`RAISE NOTICE 'API_RESPONSE %', r;` o `SELECT` del objeto completo, según el ejemplo). Conservar salida, SHA, run y caso exacto; no ejecutar mutaciones live para completar una captura.

**Evidencia:** [PG17 candidato #6041, run 49951472758 / job 153964177475](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/49951472758/job/153964177475) · R_P2A_PG17_PASS 7/7, rollback; no acreditación live.


### 1.6. Acción promover

- **Tipo:** Issue gobernado → RPC → puerta SQL.
- **Firma:** `op=promover; plataforma.nucleo_regla_promover_v1(p_regla text,p_decision jsonb DEFAULT NULL) RETURNS jsonb`.
- **Estado:** PUBLICADO #6033 · merge `406f80f990b9362bd6acf7d35d29d50d84a8704f`.
- **Versión/ciclo:** v1 vigente; sin sucesor publicado específico al corte. Evolución por versión compatible, pines y readback; deprecación/retiro solo por gobernanza, sin borrar histórico.
- **Permisos:** RPC: postgres y service_role; NO PUBLIC, anon, authenticated ni lector RO. El revisor abre/etiqueta Issue con gh api bajo cuenta del dueño autorizada. No exponer service_role ni JWT. Puerta SQL EXECUTE: postgres; NO PUBLIC, anon, authenticated, service_role ni supabase_read_only_user. Consumir mediante binding gobernado existente; no ampliar ACL. Ejemplos SQL solo PG17 aislado con rol de fixture, no por el conector RO.
- **Efectos/idempotencia:** Evalúa candidato, inserta evaluación; MANUAL inserta decisión auténtica; AUTO o MANUAL APROBAR publica y fija fechas, cierra antecesora. Recibo §1.1. No autoaprueba la autorización humana.

**Parámetros**

| Nombre | Tipo | Obligatorio | Descripción / valores |
| --- | --- | --- | --- |
| regla | string | Sí | Código de catálogo |
| expected_version | integer | Sí | Pin exacto, ver acción |
| expected_hash | string/null | Sí | Hash paquete, no hash_version |
| payload | object | Sí | Campos siguientes |
| payload.decision | object/null | No | Solo si evaluación MANUAL: autoridad vigente, decision APROBAR/RECHAZAR, motivo >=10 |
| p_regla | text | Sí SQL | Código de regla |
| p_decision | jsonb | No SQL | Default null |

**Respuesta**

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| outcome | string | Siempre en respuesta RPC | OK o BLOCKED |
| receipt | object | OK | nucleo-rule-governed-receipt/v1 §2.2 |
| result | object | OK no replay | Resultado de puerta o code/action del rechazo |
| replayed | boolean | OK | true si mismo run/intento y solicitud ya registrada |
| code | string | BLOCKED | Código de admisión, pin o replay |
| action | string | BLOCKED | Acción concreta |
| validation_report | object | Admisión fallida | Reporte de dominios fallidos §2.3 |
| result.resultado | string | Puerta | PROMOVIDA_AUTO, PROMOVIDA_MANUAL, PENDIENTE_DECISION, NO_APLICA, RECHAZADA_POR_DUENO o decisión de evaluación |
| result.* | object | Según evaluación | Material íntegro de nucleo_regla_evaluar_v1: ver §2.9; no se inventan campos si NO_APLICA |

**Errores**

| Código / estado | Cuándo ocurre | Acción |
| --- | --- | --- |
| NUCLEO_DECISION_NO_APLICA | Decision humana fuera de MANUAL | Atender motivos y no enviar decisión |
| NUCLEO_DECISION_AUTORIDAD_NO_VIGENTE | Autoridad inválida | Usar autoridad vigente |
| NUCLEO_REGLA_INEXISTENTE | Regla inexistente | Revisar código |
| NUCLEO_PUBLICAR_SIN_PROMOCION | Sin evaluación/aprobación exacta | Promover por puerta |
| BLOQUEADA / DEVUELTA | Juicio/criterios/dependencias no satisfechos | Atender motivos; no publicar |

**Ejemplo de llamada y respuestas**

PG17 candidato #6041: `p:=req||jsonb_build_object('op','promover','payload','{}'::jsonb); r:=public.lf_nucleo_rule_governed_v1(p,p::text,encode(sha256(convert_to(p::text,'UTF8')),'hex'),current_setting('lf.r_p2_extra3'));` después de juicio fixture. Puerta publicada admite solo juicio ya persistido.

OK — **respuesta real completa de la puerta de promoción en PG17**, no wrapper OIDC. Fuente: 2026-12-17T00:20:13.2613924Z NOTICE:  ZERO_COST_PROMOTION_PASS.
```json
{"nota": 99, "regla": "ZERO_COST_ONLY", "motivos": [{"detalle": "COH_TEXTO_CONDICION (0.9): Clasificación de indisponibilidad/cuota y emisión de códigos requieren evidencia del consumidor; el predicado cubre el bloqueo.", "dimension": "JUEZ"}], "version": 1, "decision": "AUTO", "resultado": "PROMOVIDA_AUTO", "componentes": {"juicio": true, "calidad": 1.000, "frescura": 1, "semantica": 0.950, "profundidad": 1.000}, "hash_paquete": "a877252559e7aa647d26fdeafb72bbcda45d3b1a150d4f7ac948849ab0755b65", "evaluacion_id": 15}
```

Para el caso #6041 sombra de 14 días, captura íntegra del wrapper pendiente.

Error — captura íntegra pendiente de la rama BLOCKED/DEVUELTA o excepción de puerta; no sustituir por proyección.

**Captura pendiente:** el log terminal acredita las aserciones, no serializa el objeto completo de esta llamada. No se presenta una proyección como respuesta. En el replay aislado del test referenciado, imprimir la variable de retorno inmediatamente después de la llamada y antes de las aserciones/rollback (`RAISE NOTICE 'API_RESPONSE %', r;` o `SELECT` del objeto completo, según el ejemplo). Conservar salida, SHA, run y caso exacto; no ejecutar mutaciones live para completar una captura.

**Evidencia:** [PG17 candidato #6041, run 49951472758 / job 153964177475](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/49951472758/job/153964177475) prueba cadena completa en candidato; [PG17 R-P2, PASE #6033, run 49939994211 / job 153925237019](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/49939994211/job/153925237019) prueba pin stale y contrato publicado. Éxito de promoción mediante OIDC publicado no acreditado live; no inventar captura.


### 1.7. Acción deprecar

- **Tipo:** Issue gobernado → RPC → puerta SQL.
- **Firma:** `op=deprecar; plataforma.nucleo_regla_deprecar_v1(p_regla text,p_version integer,p_hash_version text,p_autoridad text,p_motivo text) RETURNS jsonb`.
- **Estado:** PUBLICADO #6033 · merge `406f80f990b9362bd6acf7d35d29d50d84a8704f` (puerta existente anterior).
- **Versión/ciclo:** v1 vigente; sin sucesor publicado específico al corte. Evolución por versión compatible, pines y readback; deprecación/retiro solo por gobernanza, sin borrar histórico.
- **Permisos:** RPC: postgres y service_role; NO PUBLIC, anon, authenticated ni lector RO. El revisor abre/etiqueta Issue con gh api bajo cuenta del dueño autorizada. No exponer service_role ni JWT. Puerta SQL EXECUTE: postgres; NO PUBLIC, anon, authenticated, service_role ni supabase_read_only_user. Consumir mediante binding gobernado existente; no ampliar ACL. Ejemplos SQL solo PG17 aislado con rol de fixture, no por el conector RO.
- **Efectos/idempotencia:** Cierra una publicación, cambia regla a DEPRECADA, inserta nucleo_deprecaciones; conserva versión PUBLICADA e histórico. Wrapper verifica package0 y pasa hash0 de versión a puerta (confirmado en fuente #6033); idempotencia por run.

**Parámetros**

| Nombre | Tipo | Obligatorio | Descripción / valores |
| --- | --- | --- | --- |
| regla | string | Sí | Código de catálogo |
| expected_version | integer | Sí | Pin exacto, ver acción |
| expected_hash | string/null | Sí | Hash paquete, no hash_version |
| payload | object | Sí | Campos siguientes |
| payload.autoridad | string | Sí | Autoridad vigente |
| payload.motivo | string | Sí | >=10 caracteres |
| p_hash_version | text | Sí SQL | Hash de versión traducido por wrapper; NO hash paquete |

**Respuesta**

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| outcome | string | Siempre en respuesta RPC | OK o BLOCKED |
| receipt | object | OK | nucleo-rule-governed-receipt/v1 §2.2 |
| result | object | OK no replay | Resultado de puerta o code/action del rechazo |
| replayed | boolean | OK | true si mismo run/intento y solicitud ya registrada |
| code | string | BLOCKED | Código de admisión, pin o replay |
| action | string | BLOCKED | Acción concreta |
| validation_report | object | Admisión fallida | Reporte de dominios fallidos §2.3 |
| result.regla | string | Éxito | Identidad |
| result.version | integer | Éxito | Versión cerrada |
| result.estado | string | Éxito | DEPRECADA |
| result.hash_version | string | Éxito | Huella de versión |
| result.autoridad,motivo | string | Éxito | Autoridad y razón |
| result.vigente_hasta | timestamp string | Éxito | Cierre de vigencia |

**Errores**

| Código / estado | Cuándo ocurre | Acción |
| --- | --- | --- |
| NUCLEO_DEPRECAR_NO_VIGENTE | Regla no vigente | No repetir efecto |
| NUCLEO_DEPRECAR_VERSION_OBSOLETA | Pin de versión/hash incorrecto | Releer publicación |
| NUCLEO_DEPRECAR_AUTORIDAD_NO_VIGENTE / SIN_MOTIVO | Autorización o motivo inválido | Verificar autoridad/motivo |
| NUCLEO_DEPRECAR_CANDIDATA_PENDIENTE / DEPENDIENTE_VIGENTE | Candidata o dependiente activo | Resolver por ruta gobernada |
| NUCLEO_DEPRECAR_CIERRE_INEXACTO / ESTADO_INEXACTO | No cambia exactamente una fila | Abortar y reconciliar |

**Ejemplo de llamada y respuestas**

Test histórico de puerta `sandbox/lf_contract_gate_test/nucleo_ci/deprecacion_pg17.sql`, carrier sustituye @SCHEMA@ y prepara fixture `code='ZZT-DEPRECACION'`, `h1` recuperado. `r:=@SCHEMA@.nucleo_regla_deprecar_v1(code,1,h1,'ZZT-Q','Deprecación sintética autorizada en fixture');` Negativo usa `repeat('0',64)` en lugar de h1. No ejecutar fuera de fixture.

OK — captura íntegra de la puerta y del wrapper pendiente.

Error — captura íntegra de excepción de puerta pendiente; no se registró objeto de respuesta en la prueba revisada.

**Captura pendiente:** el log terminal acredita las aserciones, no serializa el objeto completo de esta llamada. No se presenta una proyección como respuesta. En el replay aislado del test referenciado, imprimir la variable de retorno inmediatamente después de la llamada y antes de las aserciones/rollback (`RAISE NOTICE 'API_RESPONSE %', r;` o `SELECT` del objeto completo, según el ejemplo). Conservar salida, SHA, run y caso exacto; no ejecutar mutaciones live para completar una captura.

**Evidencia:** Fuente del test histórico DEP_PASS 02/05/06/07, firma y traducción verificadas en readback/fuente publicada; no se obtuvo log terminal de ese test concreto ni hay filas de deprecación live (count=0). OK/error de puerta son aserciones del test, **pendiente acreditación del ejemplo extremo a extremo publicado**.


#### Acción descartar

- **Tipo:** Issue gobernado → RPC → puerta SQL. Siempre dentro de la lista `reglas`.
- **Firma:** `op=descartar; <negocio>.nucleo_version_descartar_v1(p_regla text,p_autoridad text,p_motivo text) RETURNS jsonb`, en `plataforma`, `lf_ops` y `saly`.
- **Parámetros:** `regla`, `expected_version` y `expected_hash` (huella del paquete) de la candidata abierta; `payload.autoridad` vigente y `payload.motivo` de 10 caracteres o más. Ningún otro campo.
- **Efectos:** la candidata pasa a `DESCARTADA`. Conserva versión, pruebas y juicios. Si hay una versión publicada, sigue vigente; si no la hay, la regla queda `RETIRADA`. No se deshace.
- **Respuesta:** `receipt.disposition=DESCARTADA`. El motivo y la autoridad quedan en `lf_eventos.payload.result`.
- **Errores:** `NUCLEO_REQUEST_PIN_STALE` (no hay candidata abierta, o cambió), `NUCLEO_REQUEST_SCHEMA_INVALID`, `NUCLEO_DESCARTE_AUTORIDAD_NO_VIGENTE`.
- **Uso y ejemplo:** [candidata devuelta de una regla ya publicada](proponer_una_regla.md#candidata-devuelta-de-una-regla-ya-publicada). Prueba: `supabase/tests/lf_nucleo_descartar_candidata_pg17.sql`, 11 casos por negocio.

### 1.8. plataforma.nucleo_reglas_efectivas_v1

- **Tipo:** Función SQL STABLE.
- **Firma:** `plataforma.nucleo_reglas_efectivas_v1(p_nodo text,p_fecha timestamptz DEFAULT now()) RETURNS TABLE(regla text,clave text,version integer,nodo_origen text,modo text,distancia integer,conflicto text)`.
- **Estado:** PUBLICADO Núcleo previo; nodos PEP #6031 merge `7b0761ef0889b05e21ea2be78387e95edfb0b156`.
- **Versión/ciclo:** v1 vigente; sin sucesor publicado específico al corte. Evolución por versión compatible, pines y readback; deprecación/retiro solo por gobernanza, sin borrar histórico.
- **Permisos:** EXECUTE: postgres; NO PUBLIC, anon, authenticated, service_role ni supabase_read_only_user. Consumir mediante binding gobernado existente; no ampliar ACL. Ejemplos SQL solo PG17 aislado con rol de fixture, no por el conector RO.
- **Efectos/idempotencia:** Solo lectura/cálculo; sin INSERT/UPDATE ni autoridad de efecto. Repetir con mismos datos/pines y fecha reproduce resultado, sin efectos; CURRENT cambia con datos/fecha.

**Parámetros**

| Nombre | Tipo | Obligatorio | Descripción / valores |
| --- | --- | --- | --- |
| p_nodo | text | Sí | Nodo registrado en nucleo_nodos (GLOBAL, MODULO.D06, etc.) |
| p_fecha | timestamptz | No | Default now(); fijar fecha |

**Respuesta**

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| regla,clave | text | Cada fila | Identidad y clave |
| version | integer | Cada fila | Versión publicada seleccionada |
| nodo_origen | text | Cada fila | Nodo aplicado/ancestro |
| modo | text | Cada fila | HEREDA/FIJA/SOLO_AQUI |
| distancia | integer | Cada fila | 0 propio, >0 ancestros |
| conflicto | text/null | Cada fila | MISMO_NIVEL/FIJA_IGNORA_ESPECIALIZACION o null |

**Errores**

| Código / estado | Cuándo ocurre | Acción |
| --- | --- | --- |
| NUCLEO_NODO_INEXISTENTE | Nodo no registrado | Usar nucleo_nodos |
| MISMO_NIVEL | Dos reglas misma clave/distancia | Resolver conflicto, no elegir arbitrariamente |

**Ejemplo de llamada y respuestas**


```sql
SELECT * FROM plataforma.nucleo_reglas_efectivas_v1('MODULO.D06',now());
-- Nodo inexistente: rechazo según definición publicada.
SELECT * FROM plataforma.nucleo_reglas_efectivas_v1('NO_EXISTE',now());
```


OK — captura íntegra de filas de esta función pendiente.

Error — captura literal de SQLSTATE/mensaje pendiente.

**Captura pendiente:** el log terminal acredita las aserciones, no serializa el objeto completo de esta llamada. No se presenta una proyección como respuesta. En el replay aislado del test referenciado, imprimir la variable de retorno inmediatamente después de la llamada y antes de las aserciones/rollback (`RAISE NOTICE 'API_RESPONSE %', r;` o `SELECT` del objeto completo, según el ejemplo). Conservar salida, SHA, run y caso exacto; no ejecutar mutaciones live para completar una captura.

**Evidencia:** PG17 P1 16/16 [PG17 R-P2, PASE #6033, run 49939994211 / job 153925237019](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/49939994211/job/153925237019) y catálogo RO; sin ejecutar SQL con privilegios no disponibles.


### 1.9. plataforma.nucleo_contexto_consumo_v1

- **Tipo:** Función SQL IMMUTABLE.
- **Firma:** `plataforma.nucleo_contexto_consumo_v1(p_stage jsonb,p_effect_scope text) RETURNS jsonb`.
- **Estado:** PUBLICADO #5698 · merge `52e816f42e3893460bc79ea88ea4c0c0408abe7f`.
- **Versión/ciclo:** v1 vigente; sin sucesor publicado específico al corte. Evolución por versión compatible, pines y readback; deprecación/retiro solo por gobernanza, sin borrar histórico.
- **Permisos:** EXECUTE: postgres; NO PUBLIC, anon, authenticated, service_role ni supabase_read_only_user. Consumir mediante binding gobernado existente; no ampliar ACL. Ejemplos SQL solo PG17 aislado con rol de fixture, no por el conector RO.
- **Efectos/idempotencia:** Solo lectura/cálculo; sin INSERT/UPDATE ni autoridad de efecto. Repetir con mismos datos/pines y fecha reproduce resultado, sin efectos; CURRENT cambia con datos/fecha.

**Parámetros**

| Nombre | Tipo | Obligatorio | Descripción / valores |
| --- | --- | --- | --- |
| p_stage | jsonb | Sí | LF_OPERATION_STAGE_CONTEXT_V1 PRESENT/CURRENT; §2.5 |
| p_effect_scope | text | Sí | No vacío, igual al contexto de ocurrencia si presente |

**Respuesta**

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| status | string | Siempre | CONTEXT_MAPPED / UNDETERMINED |
| context | object | OK | §2.5 contexto derivado |
| step_contract_ref,step_contract_sha256 | string | OK | Contrato de paso |
| request_ref,execution_id,event_id | JSON string/null | OK | Identidades disponibles |
| context_authority_verified | boolean | OK | false |
| effect_authority | boolean | Siempre | false |
| reason | string | Error | Causa |

**Errores**

| Código / estado | Cuándo ocurre | Acción |
| --- | --- | --- |
| STAGE_CONTEXT_UNATTESTED | Contexto faltante o no CURRENT/PRESENT | Recuperar reader gobernado |
| STEP_CONTRACT_UNATTESTED / EVENT_CONTRACT_UNATTESTED | Contrato de paso/evento inválido | Recuperar pin y material exacto |
| HARNESS_OCCURRENCE_CONTEXT_MISMATCH | Ocurrencia no coincide | Reconciliar contrato/identidad |

**Ejemplo de llamada y respuestas**


```sql
SELECT plataforma.nucleo_contexto_consumo_v1(
 jsonb_build_object('schema_version','LF_OPERATION_STAGE_CONTEXT_V1','state','PRESENT','mode','CURRENT',
 'operation_code','FIXTURE_FLOW','operation_revision_sha256',repeat('a',64),'domain','PLATAFORMA',
 'request_ref','FIXTURE_REQUEST','stage',jsonb_build_object('step_id','fixture_step','contract_code','FIXTURE_CONTRACT',
 'contract_ref','fixture/step','contract_sha256',repeat('b',64),'lifecycle_stage','E4'),
 'event',jsonb_build_object('state','PRESENT','event_code','FIXTURE_SHARED_EVENT','contract_version',1,
 'contract_ref','fixture/event','contract_sha256',repeat('c',64))), 'FIXTURE_EFFECT');
SELECT plataforma.nucleo_contexto_consumo_v1(NULL,'FIXTURE_EFFECT');
```


OK — captura íntegra del JSON CONTEXT_MAPPED pendiente.

Error — captura íntegra del JSON UNDETERMINED pendiente.

**Captura pendiente:** el log terminal acredita las aserciones, no serializa el objeto completo de esta llamada. No se presenta una proyección como respuesta. En el replay aislado del test referenciado, imprimir la variable de retorno inmediatamente después de la llamada y antes de las aserciones/rollback (`RAISE NOTICE 'API_RESPONSE %', r;` o `SELECT` del objeto completo, según el ejemplo). Conservar salida, SHA, run y caso exacto; no ejecutar mutaciones live para completar una captura.

**Evidencia:** [PG17 MN2, PASE #5698, run 48544015570 / job 149143367805](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/48544015570/job/149143367805) · MN2_ADAPTER_PASS 7/7, definición actual confirmada RO.


### 1.10. plataforma.nucleo_consumo_listar_v1

- **Tipo:** Función SQL STABLE.
- **Firma:** `plataforma.nucleo_consumo_listar_v1(p_nodo text,p_fecha timestamptz,p_contexto jsonb,p_limit integer,p_cursor jsonb DEFAULT NULL) RETURNS jsonb`.
- **Estado:** PUBLICADO #5698 · merge `52e816f42e3893460bc79ea88ea4c0c0408abe7f`.
- **Versión/ciclo:** v1 vigente; sin sucesor publicado específico al corte. Evolución por versión compatible, pines y readback; deprecación/retiro solo por gobernanza, sin borrar histórico.
- **Permisos:** EXECUTE: postgres; NO PUBLIC, anon, authenticated, service_role ni supabase_read_only_user. Consumir mediante binding gobernado existente; no ampliar ACL. Ejemplos SQL solo PG17 aislado con rol de fixture, no por el conector RO.
- **Efectos/idempotencia:** Solo lectura/cálculo; sin INSERT/UPDATE ni autoridad de efecto. Repetir con mismos datos/pines y fecha reproduce resultado, sin efectos; CURRENT cambia con datos/fecha.

**Parámetros**

| Nombre | Tipo | Obligatorio | Descripción / valores |
| --- | --- | --- | --- |
| p_nodo | text | Sí | Nodo registrado en nucleo_nodos (GLOBAL, MODULO.D06, etc.) |
| p_fecha | timestamptz | Sí | Fecha de evaluación fijada, no nula |
| p_contexto | jsonb | Sí | Contexto de §2.5, derivado del contrato gobernado |
| p_limit | integer | Sí | 1..100 |
| p_cursor | jsonb/null | No | Default null; {snapshot_digest,offset} devuelto por página anterior |

**Respuesta**

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| status | string | Siempre | LISTED / INVALID_REQUEST / STALE_OR_INVALID_CURSOR |
| snapshot_digest | string SHA256 | LISTED | Huella de selección |
| total | integer | LISTED | Total de filas |
| items | array | LISTED | domain,rule_code,revision,digest,applicability,reason,transition,groups |
| next_cursor | object/null | LISTED | snapshot_digest,offset o null |
| context_authority_verified | boolean | LISTED | false |
| effect_authority | boolean | Siempre | false |

**Errores**

| Código / estado | Cuándo ocurre | Acción |
| --- | --- | --- |
| INVALID_REQUEST | Límite, fecha o contexto inválido | Corregir parámetros |
| STALE_OR_INVALID_CURSOR | Cursor no coincide con snapshot/offset | Reiniciar lectura con misma fecha/contexto, no avanzar cursor a mano |

**Ejemplo de llamada y respuestas**


```sql
SELECT plataforma.nucleo_consumo_listar_v1('GLOBAL',now(),'{"operation_code":"FIXTURE_OP","operation_revision_sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","lifecycle_stage":"DISPATCH","event_contract_ref":"FIXTURE/DISPATCH","effect_scope":"FIXTURE_ISOLATED"}'::jsonb,2,NULL);
SELECT plataforma.nucleo_consumo_listar_v1('GLOBAL',now(),'{"operation_code":"FIXTURE_OP","operation_revision_sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","lifecycle_stage":"DISPATCH","event_contract_ref":"FIXTURE/DISPATCH","effect_scope":"FIXTURE_ISOLATED"}'::jsonb,0,NULL);
```


OK — captura íntegra de LISTED y todos sus campos, incluido cursor, pendiente.

Error — captura íntegra de INVALID_REQUEST/STALE_OR_INVALID_CURSOR pendiente.

**Captura pendiente:** el log terminal acredita las aserciones, no serializa el objeto completo de esta llamada. No se presenta una proyección como respuesta. En el replay aislado del test referenciado, imprimir la variable de retorno inmediatamente después de la llamada y antes de las aserciones/rollback (`RAISE NOTICE 'API_RESPONSE %', r;` o `SELECT` del objeto completo, según el ejemplo). Conservar salida, SHA, run y caso exacto; no ejecutar mutaciones live para completar una captura.

**Evidencia:** [PG17 MN2, PASE #5698, run 48544015570 / job 149143367805](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/48544015570/job/149143367805) · MN2_LIST_PASS 9/9; fecha estable en transacción y fixture de catálogo del test.


### 1.11. plataforma.nucleo_consumo_paquete_v1

- **Tipo:** Función SQL STABLE.
- **Firma:** `plataforma.nucleo_consumo_paquete_v1(p_nodo text,p_fecha timestamptz,p_contexto jsonb) RETURNS jsonb`.
- **Estado:** PUBLICADO #5698 · merge `52e816f42e3893460bc79ea88ea4c0c0408abe7f`.
- **Versión/ciclo:** v1 vigente; sin sucesor publicado específico al corte. Evolución por versión compatible, pines y readback; deprecación/retiro solo por gobernanza, sin borrar histórico.
- **Permisos:** EXECUTE: postgres; NO PUBLIC, anon, authenticated, service_role ni supabase_read_only_user. Consumir mediante binding gobernado existente; no ampliar ACL. Ejemplos SQL solo PG17 aislado con rol de fixture, no por el conector RO.
- **Efectos/idempotencia:** Solo lectura/cálculo; sin INSERT/UPDATE ni autoridad de efecto. Repetir con mismos datos/pines y fecha reproduce resultado, sin efectos; CURRENT cambia con datos/fecha.

**Parámetros**

| Nombre | Tipo | Obligatorio | Descripción / valores |
| --- | --- | --- | --- |
| p_nodo | text | Sí | Nodo registrado en nucleo_nodos (GLOBAL, MODULO.D06, etc.) |
| p_fecha | timestamptz | Sí | Fecha de evaluación fijada, no nula |
| p_contexto | jsonb | Sí | Contexto de §2.5, derivado del contrato gobernado |

**Respuesta**

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| status | string | Siempre | COMPOSED / INVALID_REQUEST / UNDETERMINED |
| manifest | object | COMPOSED | NUCLEO_PACKAGE_MANIFEST_V1 §2.6 |
| digest | string SHA256 | COMPOSED | Huella canónica del manifest |
| context_authority_verified | boolean | COMPOSED | false; no atestación |
| effect_authority | boolean | Siempre | false |
| reason | string | Según error | Causa concreta |
| rule | string | Error de regla | Código de regla |
| parameter | string | Error de parámetro | Referencia de parámetro |

**Errores**

| Código / estado | Cuándo ocurre | Acción |
| --- | --- | --- |
| INVALID_REQUEST | Fecha null o contexto no objeto | Corregir entrada |
| RULE_REFERENCE_NOT_REPLAYABLE | Versión sin material histórico verificable | Recuperar regla/hash exactos |
| PARAMETER_REFERENCE_MISSING / INVALID | Parámetro faltante o inválido | Recuperar config versionada sin fallback |
| APPLICABILITY_NOT_BOUND / SPATIAL_CONFLICT | Disposición de regla indeterminada | Resolver binding/conflicto, no confundir COMPOSED con PASS |

**Ejemplo de llamada y respuestas**


```sql
SELECT plataforma.nucleo_consumo_paquete_v1('GLOBAL',now(),'{"operation_code":"FIXTURE_OP","operation_revision_sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","lifecycle_stage":"DISPATCH","event_contract_ref":"FIXTURE/DISPATCH","effect_scope":"FIXTURE_ISOLATED"}'::jsonb);
SELECT plataforma.nucleo_consumo_paquete_v1('GLOBAL',NULL,'{"operation_code":"FIXTURE_OP","operation_revision_sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","lifecycle_stage":"DISPATCH","event_contract_ref":"FIXTURE/DISPATCH","effect_scope":"FIXTURE_ISOLATED"}'::jsonb);
```


OK — captura íntegra de COMPOSED pendiente, incluido manifest/digest.

Error — captura íntegra de la salida de guarda pendiente.

**Captura pendiente:** el log terminal acredita las aserciones, no serializa el objeto completo de esta llamada. No se presenta una proyección como respuesta. En el replay aislado del test referenciado, imprimir la variable de retorno inmediatamente después de la llamada y antes de las aserciones/rollback (`RAISE NOTICE 'API_RESPONSE %', r;` o `SELECT` del objeto completo, según el ejemplo). Conservar salida, SHA, run y caso exacto; no ejecutar mutaciones live para completar una captura.

**Evidencia:** [PG17 MN2, PASE #5698, run 48544015570 / job 149143367805](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/48544015570/job/149143367805) · MN2_PACKAGE_PASS 7/7; fuente publicada y readback de firma/ACL.


### 1.12. plataforma.nucleo_consumo_paquete_releer_v1

- **Tipo:** Función SQL STABLE.
- **Firma:** `plataforma.nucleo_consumo_paquete_releer_v1(p_manifest jsonb,p_expected_digest text) RETURNS jsonb`.
- **Estado:** PUBLICADO #5698 · merge `52e816f42e3893460bc79ea88ea4c0c0408abe7f`.
- **Versión/ciclo:** v1 vigente; sin sucesor publicado específico al corte. Evolución por versión compatible, pines y readback; deprecación/retiro solo por gobernanza, sin borrar histórico.
- **Permisos:** EXECUTE: postgres; NO PUBLIC, anon, authenticated, service_role ni supabase_read_only_user. Consumir mediante binding gobernado existente; no ampliar ACL. Ejemplos SQL solo PG17 aislado con rol de fixture, no por el conector RO.
- **Efectos/idempotencia:** Solo lectura/cálculo; sin INSERT/UPDATE ni autoridad de efecto. Repetir con mismos datos/pines y fecha reproduce resultado, sin efectos; CURRENT cambia con datos/fecha.

**Parámetros**

| Nombre | Tipo | Obligatorio | Descripción / valores |
| --- | --- | --- | --- |
| p_manifest | jsonb | Sí | Manifest original §2.6 |
| p_expected_digest | text | Sí | SHA256 original, no recalcular sustituyendo material |

**Respuesta**

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| status | string | Siempre | REPLAYABLE_REFERENCES / UNDETERMINED |
| digest | string | OK | Huella original |
| rule_count | integer | OK | Reglas verificadas |
| historical_only,pin_authority_verified | boolean | OK | true,false |
| effect_authority | boolean | Siempre | false |
| reason | string | Error | Causa |
| parameter | string | Error param | Referencia inválida |

**Errores**

| Código / estado | Cuándo ocurre | Acción |
| --- | --- | --- |
| PACKAGE_DIGEST_OR_DOMAIN_INVALID | Manifest/domain/hash inválidos | Releer pin exacto |
| RULE_IDENTITY_DUPLICATE_OR_MISSING | Identidad repetida/ausente | Recuperar manifest original |
| RULE_OR_PARAM_REFERENCE_INVALID / PARAMETER_REFERENCE_INVALID / REFERENCE_FORMAT_INVALID | Referencia no recuperable | Reconciliar histórico y formato |

**Ejemplo de llamada y respuestas**


```sql
WITH p AS (SELECT plataforma.nucleo_consumo_paquete_v1('GLOBAL',now(),'{"operation_code":"FIXTURE_OP","operation_revision_sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","lifecycle_stage":"DISPATCH","event_contract_ref":"FIXTURE/DISPATCH","effect_scope":"FIXTURE_ISOLATED"}'::jsonb) x)
SELECT plataforma.nucleo_consumo_paquete_releer_v1(x->'manifest',x->>'digest') FROM p;
SELECT plataforma.nucleo_consumo_paquete_releer_v1('{}'::jsonb,repeat('0',64));
```


OK — captura íntegra de REPLAYABLE_REFERENCES pendiente.

Error — captura íntegra de UNDETERMINED pendiente.

**Captura pendiente:** el log terminal acredita las aserciones, no serializa el objeto completo de esta llamada. No se presenta una proyección como respuesta. En el replay aislado del test referenciado, imprimir la variable de retorno inmediatamente después de la llamada y antes de las aserciones/rollback (`RAISE NOTICE 'API_RESPONSE %', r;` o `SELECT` del objeto completo, según el ejemplo). Conservar salida, SHA, run y caso exacto; no ejecutar mutaciones live para completar una captura.

**Evidencia:** [PG17 MN2, PASE #5698, run 48544015570 / job 149143367805](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/48544015570/job/149143367805) · MN2_PACKAGE_PASS 7/7, test de relectura y manipulación de digest/regla/param.


### 1.13. plataforma.nucleo_consumo_decision_calcular_v1

- **Tipo:** Función SQL STABLE.
- **Firma:** `plataforma.nucleo_consumo_decision_calcular_v1(p_nodo text,p_fecha timestamptz,p_contexto jsonb,p_ocurrencia jsonb,p_observaciones jsonb) RETURNS jsonb`.
- **Estado:** PUBLICADO #5698 · merge `52e816f42e3893460bc79ea88ea4c0c0408abe7f`.
- **Versión/ciclo:** v1 vigente; sin sucesor publicado específico al corte. Evolución por versión compatible, pines y readback; deprecación/retiro solo por gobernanza, sin borrar histórico.
- **Permisos:** EXECUTE: postgres; NO PUBLIC, anon, authenticated, service_role ni supabase_read_only_user. Consumir mediante binding gobernado existente; no ampliar ACL. Ejemplos SQL solo PG17 aislado con rol de fixture, no por el conector RO.
- **Efectos/idempotencia:** Solo lectura/cálculo; sin INSERT/UPDATE ni autoridad de efecto. Repetir con mismos datos/pines y fecha reproduce resultado, sin efectos; CURRENT cambia con datos/fecha.

**Parámetros**

| Nombre | Tipo | Obligatorio | Descripción / valores |
| --- | --- | --- | --- |
| p_nodo | text | Sí | Nodo registrado en nucleo_nodos (GLOBAL, MODULO.D06, etc.) |
| p_fecha | timestamptz | Sí | Fecha de evaluación fijada, no nula |
| p_contexto | jsonb | Sí | Contexto de §2.5, derivado del contrato gobernado |
| p_ocurrencia | jsonb | Sí | §2.7: ejecución, evento, contrato y autoridad referenciada |
| p_observaciones | jsonb array | Sí | Una por grupo aplicable; hechos y evidence_refs exactos, §2.7 |

**Respuesta**

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| schema_version | string | Cálculo | NUCLEO_DECISION_CALCULATION_V1 |
| status | string | Siempre | VIOLATION/CALCULATED_COMPLIANT/UNDETERMINED o status de paquete fallido |
| occurrence | object | Cálculo | Ocurrencia exacta |
| package_digest | string | Cálculo | Huella manifest |
| manifest | object | Cálculo | §2.6 |
| groups | array | Cálculo | rule_code,revision,digest,condition_path,calculation |
| due,unresolved,violations,not_due | integer | Cálculo | Contadores |
| observations_digest,calculation_digest | string | Cálculo | Huellas |
| context_authority_verified,fact_authority_verified | boolean | Cálculo | false |
| effect_authority | boolean | Siempre | false |
| reason | string | Error previo | Causa; si falla paquete conserva sus campos |

**Errores**

| Código / estado | Cuándo ocurre | Acción |
| --- | --- | --- |
| OCCURRENCE_BINDING_INVALID | Ocurrencia no coincide con contexto | Recuperar identidad y autorización |
| UNDETERMINED | Grupo sin hechos/referencias, duplicado, no aplicable resuelto o no hay due | Recuperar material; nunca PASS por ausencia |
| VIOLATION | Condición verdadera | Aplicar efecto por autoridad PEP y conservar evidencia |

**Ejemplo de llamada y respuestas**

Fragmento del fixture `mn2_applicability_pg17.sql`, que recupera ctx, occ y obs reales de prueba: 
```sql
r:=plataforma.nucleo_consumo_decision_calcular_v1('GLOBAL',now(),ctx,occ,jsonb_build_array(jsonb_set(obs,'{facts,next_eligible_step_dispatched}','false'::jsonb)));
r:=plataforma.nucleo_consumo_decision_calcular_v1('GLOBAL',now(),ctx,occ||'{"effect_scope":"WRONG"}'::jsonb,jsonb_build_array(obs));
```


OK — captura íntegra del cálculo VIOLATION (incluido manifest/groups/contadores/huellas) pendiente.

Error — captura íntegra de UNDETERMINED pendiente.

**Captura pendiente:** el log terminal acredita las aserciones, no serializa el objeto completo de esta llamada. No se presenta una proyección como respuesta. En el replay aislado del test referenciado, imprimir la variable de retorno inmediatamente después de la llamada y antes de las aserciones/rollback (`RAISE NOTICE 'API_RESPONSE %', r;` o `SELECT` del objeto completo, según el ejemplo). Conservar salida, SHA, run y caso exacto; no ejecutar mutaciones live para completar una captura.

**Evidencia:** [PG17 MN2, PASE #5698, run 48544015570 / job 149143367805](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/48544015570/job/149143367805) · MN2_DECISION_PASS 6/6.


### 1.14. private.fn_lf_typed_evidence_payload_valid_v3

- **Tipo:** Función SQL de validación G05.
- **Firma:** `private.fn_lf_typed_evidence_payload_valid_v3(p_schema text,p_payload jsonb) RETURNS boolean`.
- **Estado:** PUBLICADO #6033 · merge `406f80f990b9362bd6acf7d35d29d50d84a8704f` (2 esquemas aditivos); ramas #6037 y #6041 pendientes.
- **Versión/ciclo:** v3 vigente. Preservar todas las ramas existentes al agregar operaciones; no cambiar contrato previo sin sucesión.
- **Permisos:** EXECUTE lf_governance_owner_v3, postgres, service_role; no PUBLIC/anon/authenticated/RO. Llamada dentro de puerta gobernada.
- **Efectos/idempotencia:** Valida estructura, tipos y hashes según registro G05; no escribe ni atesta fuente. Idempotente.

**Parámetros**

| Nombre | Tipo | Obligatorio | Descripción / valores |
| --- | --- | --- | --- |
| p_schema | text | Sí | Esquema registrado activo |
| p_payload | jsonb | Sí | Material exacto a validar |

**Respuesta**

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| resultado | boolean | Siempre según esquema | true válido, false inválido |

**Errores**

| Código / estado | Cuándo ocurre | Acción |
| --- | --- | --- |
| false | Forma/tipo/hash/versión inválidos | Corregir esquema exacto; caller genera code/action/domain; no inventar error SQL |

**Ejemplo de llamada y respuestas**


```sql
SELECT private.fn_lf_typed_evidence_payload_valid_v3('LF_NUCLEO_RULE_REQUEST_V1','{"schema_version":"LF_NUCLEO_RULE_REQUEST_V1","op":"proponer","regla":"R_P2_PROBE","expected_version":0,"expected_hash":null,"payload":{"codigo":"R_P2_PROBE"}}'::jsonb);
SELECT private.fn_lf_typed_evidence_payload_valid_v3('LF_NUCLEO_RULE_REQUEST_V1','{"schema_version":"LF_NUCLEO_RULE_REQUEST_V1","op":"proponer","regla":"R_P2_PROBE","expected_version":0,"expected_hash":null,"payload":{"codigo":"R_P2_PROBE"},"authority":"forged"}'::jsonb);
```


OK — el retorno es escalar booleano; aserción de PG17 exige `true`, no objeto JSON. Captura literal pendiente.

Error — aserción de PG17 exige `false` (no tiene otros campos); captura literal pendiente.

**Captura pendiente:** el log terminal acredita las aserciones, no serializa el objeto completo de esta llamada. No se presenta una proyección como respuesta. En el replay aislado del test referenciado, imprimir la variable de retorno inmediatamente después de la llamada y antes de las aserciones/rollback (`RAISE NOTICE 'API_RESPONSE %', r;` o `SELECT` del objeto completo, según el ejemplo). Conservar salida, SHA, run y caso exacto; no ejecutar mutaciones live para completar una captura.

**Evidencia:** [PG17 R-P2, PASE #6033, run 49939994211 / job 153925237019](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/49939994211/job/153925237019) · R_P2_G05_POSITIVE y FORGED.


### 1.15. private.lf_ci_run_observation_facts_v1

- **Tipo:** Función SQL STABLE SECURITY INVOKER.
- **Firma:** `private.lf_ci_run_observation_facts_v1(p_observation jsonb,p_expected_subject jsonb) RETURNS jsonb`.
- **Estado:** PENDIENTE #6037 (f5269857).
- **Versión/ciclo:** Candidato v1; no consumidor P3 instalado. Publicar y acreditar antes de uso.
- **Permisos:** Propuesto EXECUTE postgres/propietario y service_role; NO PUBLIC, anon, authenticated. No existe en catálogo publicado al corte.
- **Efectos/idempotencia:** Proyección pura CALLER_EVIDENCE. Compara sujeto independiente, valida G05, deriva edad y estado; no consulta GitHub ni escribe.

**Parámetros**

| Nombre | Tipo | Obligatorio | Descripción / valores |
| --- | --- | --- | --- |
| p_observation | jsonb | Sí | ci-run-observation/v1 §2.10 |
| p_expected_subject | jsonb | Sí | repository,pr,head_sha,run_id,run_attempt,workflow_ref,check_name del contexto gobernado |

**Respuesta**

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| source_kind | string | Siempre | CALLER_EVIDENCE |
| reason | string | Siempre | Razón de proyección |
| facts | object | Siempre | ci_observation_state string; ci_run_age_seconds number/null |
| validation_report | object/null | Siempre | Informe original si PASE_REJECTED |
| fact_authority_verified,effect_authority | boolean | Siempre | false |

**Errores**

| Código / estado | Cuándo ocurre | Acción |
| --- | --- | --- |
| CI_EVIDENCE_MISSING_OR_INVALID | G05 o evidencia inválida | Recuperar original |
| CI_SUBJECT_MISMATCH | SHA/run/intento u otro sujeto no coincide | Consultar corrida exacta |
| CI_TERMINAL_WITHOUT_PASE_VERDICT | Terminal sin PASS ni rechazo PASE acreditable | Conservar UNDETERMINED; no inventar juicio |

**Ejemplo de llamada y respuestas**

Fixture candidato: `r:=private.lf_ci_run_observation_facts_v1(obs,subject0);` y negativo `r:=private.lf_ci_run_observation_facts_v1(obs||'{"run_id":"9002"}',subject0);` desde `supabase/tests/lf_nucleo_ci_observation_pg17.sql` con obs no terminal a umbral-1. Ejemplo exacto de esquema §2.10.

OK — captura íntegra de proyección candidata pendiente.

Error — captura íntegra de UNDETERMINED candidata pendiente.

**Captura pendiente:** el log terminal acredita las aserciones, no serializa el objeto completo de esta llamada. No se presenta una proyección como respuesta. En el replay aislado del test referenciado, imprimir la variable de retorno inmediatamente después de la llamada y antes de las aserciones/rollback (`RAISE NOTICE 'API_RESPONSE %', r;` o `SELECT` del objeto completo, según el ejemplo). Conservar salida, SHA, run y caso exacto; no ejecutar mutaciones live para completar una captura.

**Evidencia:** [PG17 candidato #6037, run 49953703232 / job 153971574219](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/49953703232/job/153971574219) · R_P2B_PG17_PASS 36/36; no publicación ni consumo D06.


## 2. Esquemas compartidos

Los esquemas G05 publicados son los dos de §2.1–2.2; §2.10 está pendiente. Los demás son contratos JSON internos o de transporte, no afirmar que están registrados en G05. Todos los ejemplos son fragmentos de fixtures o datos de contrato, no material de autoridad live. Valores variables se recuperan por readback.

### 2.1. LF_NUCLEO_RULE_REQUEST_V1 (G05)

| Nombre | Tipo | Obligatorio | Descripción / valores |
| --- | --- | --- | --- |
| schema_version | string | Sí | LF_NUCLEO_RULE_REQUEST_V1 |
| op | string | Sí | proponer/promover/deprecar; juzgar pendiente #6041 |
| regla | string | Sí | Código ^[A-Z][A-Z0-9_-]{1,159}$, además restricciones de catálogo |
| expected_version | integer | Sí | 0 para NUEVA; positiva para pin existente |
| expected_hash | string/null | Sí | Hash paquete 64 hex; null solo versión 0 |
| payload | object | Sí | Según acción; sin credenciales |

Ejemplo exacto de forma (test #6033, no ficha completa):

```json
{
  "schema_version": "LF_NUCLEO_RULE_REQUEST_V1",
  "op": "proponer",
  "regla": "R_P2_PROBE",
  "expected_version": 0,
  "expected_hash": null,
  "payload": {
    "codigo": "R_P2_PROBE"
  }
}
```

G05 true; puerta puede RECHAZAR por ficha incompleta. Las tres solicitudes completas de CI están en el commit candidato #6037.

### 2.2. nucleo-rule-governed-receipt/v1 (G05)

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| evidence_schema_version | string | Sí | nucleo-rule-governed-receipt/v1 |
| identity | object | Sí | repository,workflow_ref,workflow_sha,run_id,run_attempt,actor_id (strings) |
| op | string | Sí | Operación exacta, juzgar pendiente |
| regla | string | Sí | Código de regla |
| version | integer | Sí | 0 o positiva |
| package_sha256,version_sha256 | string/null | Sí | 64 hex, null ambos si version 0 |
| request_sha256,receipt_sha256 | string | Sí | 64 hex, receipt_sha256 sobre objeto sin ese campo |
| disposition | string | Sí | Resultado concreto de puerta |

Captura íntegra del recibo pendiente: en PG17 R-P2 ejecutar fixture §1.1 y registrar `r->'receipt'` completo; se asertan evidence_schema_version válido, version=0, disposition=RECHAZADA, identity.run_id=999000001 y request_sha256=digest0. La prueba comprueba exactamente una fila de lf_eventos y mismo recibo en replay.

### 2.3. lf-validation-report/v1 (JSON común)

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| schema_version | string | En reporte SQL #6032/#6033 | lf-validation-report/v1 |
| verdict | string | Sí | PASS/FAIL |
| domains | object | #6032; opcional en wrapper | Mapa dominio→PASS/FAIL |
| failures | array | Sí | {domain:string,code:string,action:string cuando disponible,detail opcional} |
| failure_count | integer | Sí | Cantidad failures |
| domains_not_run | array<string> | #6032; no siempre en wrapper | Dominios no ejecutados |

**Respuesta real completa del esquema de reporte de admisión ENF_CI_PENDING (#6037, candidato)**, registrada en PG17 2026-12-17T01:49:09.0517681Z NOTICE:  R_P2B_SCOPE_ADMISSION_PASS ENF_CI_PENDING. Esto es el objeto validation_report, no el resultado completo de la puerta:
```json
{"domains": {"Código libre": "PASS", "Alcance existe": "PASS", "Familia existe": "PASS", "Sin datos fijos": "PASS", "Autoridad vigente": "PASS", "Impacto declarado": "PASS", "Origen del cambio": "PASS", "Campos obligatorios": "PASS", "Parámetros existen": "PASS", "Dependencias existen": "PASS", "Unidades compatibles": "PASS", "Casuísticas conocidas": "PASS", "Condición bien formada": "PASS", "Parámetros con valor real": "PASS", "Pruebas se ejecutan y pasan": "PASS", "Datos dentro del vocabulario": "PASS", "Textos fijos en la condición": "PASS", "Clase coherente con el alcance": "PASS", "Código de resultado y acción": "PASS", "Pruebas mínimas de la familia": "PASS", "Pruebas relativas al parámetro": "PASS", "Clasificación contra lo existente": "PASS", "Efecto coherente con la naturaleza": "PASS", "Sin conflicto con reglas fijas superiores": "PASS"}, "verdict": "PASS", "failures": [], "failure_count": 0, "schema_version": "lf-validation-report/v1", "domains_not_run": []}
```

No inventar action si la fuente no trae; resolver con catálogo. El ejemplo es fixture de reporte, no rechazo real de PR.

### 2.4. Ficha de propuesta (JSON de puerta)
| Nombre | Tipo | Obligatorio | Descripción / valores |
| --- | --- | --- | --- |
| codigo,clave | string | Sí | Código y clave únicos; catálogo impone formato |
| tipo | string | Sí | NUEVA/CAMBIO/REVISION según identidad y estado |
| familia,naturaleza,clase | string | Sí | Familia activa; CONDUCTA/DEFINICION; TRANSVERSAL/BACKEND/PANTALLA |
| alcance,modo | string | Sí | Nodo existente; HEREDA/FIJA/SOLO_AQUI |
| titulo,descripcion | string | Sí | Texto suficiente según puerta |
| condicion | object | Sí | AST de condición: hecho/param/lit u operador con operandos |
| efecto | string | Sí | Vocabulario versionado NUCLEO.EFECTOS_* |
| codigo_resultado | string | Condicional | Obligatorio CONDUCTA BLOQUEAR/ESPERAR/CORREGIR, catálogo con acción |
| autoridad,dueno,impacto | string | Sí | Autoridad vigente, responsable, NINGUNO/REVISAR/IMPLEMENTAR |
| origen | object | Sí | tipo/ref/solicitante; proponente canónico para juzgar #6041 |
| pruebas | array<object> | Sí | casuistica,entrada,esperado; conjunto suficiente |
| plazo_dias | integer/null | No | >=0; valor explícito o política vigente |
| depende | array<string> | No | Reglas existentes, sin ciclo |
| aplicabilidad | object | No para propuesta; necesaria para consumo exigible | Metadatos NUCLEO_APPLICABILITY_V1 según contrato vigente |

Ejemplo completo, sin omitir campos: [ENF_CI_PENDING candidato](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/f5269857d2ff4676bb68aa6682053c9fe41ee0f1/sandbox/lf_contract_gate_test/nucleo_ci/r_p2b/ci_pending.json), §3.2 obtiene JSON byte exacto. Origen GPT; HEREDA ETAPA.ADMISION, ESPERAR, plazo 14, TIMEOUT_RETRY_CI_PENDING, condición UNDETERMINED o NONTERMINAL y edad < parámetro inicial 1800. **Pendiente publicación**; prueba 36/36, no binding operativo. El catálogo de efectos de CONDUCTA contiene BLOQUEAR,RECHAZAR,AVISAR,EXIGIR,PERMITIR,OCULTAR,MOSTRAR,ESPERAR,CORREGIR; DEFINICION CALCULAR,CLASIFICAR,DEFINIR,FORMATEAR (readback config_global). TRANSVERSAL admite GLOBAL/AMBITO, no MODULO.

### 2.5. LF_OPERATION_STAGE_CONTEXT_V1 y contexto de consumo (JSON interno)

| Nombre | Tipo | Obligatorio | Descripción / valores |
| --- | --- | --- | --- |
| schema_version,state,mode | string | Sí | LF_OPERATION_STAGE_CONTEXT_V1/PRESENT/CURRENT |
| operation_code,operation_revision_sha256,domain | string | Sí | Identidad, hash 64 hex, dominio |
| execution_id/request_ref | string | Al menos uno | Identidad de ejecución o solicitud |
| stage | object | Sí | step_id,contract_code,contract_ref,contract_sha256,lifecycle_stage |
| event | object | Sí | state PRESENT,event_code,contract_ref,contract_sha256,contract_version entero positivo; event_id si disponible |
| occurrence | object | No | LF_HARNESS_OCCURRENCE_BINDING_V1, harness_action,event_id,execution_id,operation_revision_sha256,step_id,step_contract_sha256,event_contract_ref,event_contract_sha256,event_contract_version,domain,effect_scope; coincidencia exacta |

Contexto derivado: operation_code, operation_revision_sha256, lifecycle_stage, event_contract_ref, effect_scope, event_contract_sha256, event_contract_version, domain (todos requeridos por mapper), harness_action y occurrence_schema_version si ocurrencia declarada. Ejemplo completo §1.9; ejemplo de contexto mínimo aislado §1.10. Nunca usar fixture como atestación.

### 2.6. NUCLEO_PACKAGE_MANIFEST_V1, cursor y detalle (JSON interno)

| Campo | Tipo | Presencia | Significado |
| --- | --- | --- | --- |
| schema_version | string | Sí | NUCLEO_PACKAGE_MANIFEST_V1 |
| domain,node_ref,at_utc | string | Sí | plataforma, nodo, fecha UTC canónica |
| context | object | Sí | §2.5 |
| rules | array | Sí | Cada item: rule_code string, revision integer, digest string, applicability string, disposition object, parameter_refs object |
| rules[].parameter_refs | map | Sí | Por referencia scope.key: domain,scope,config_key,valid_from,digest |
| rules[].disposition | object | Sí | status, reason si indeterminado; groups y transition cuando corresponde |
| groups[] | array<object> | Condicional | condition_path array, disposition string, required_facts array, referencias de resolver si disponibles |

Cursor: snapshot_digest string y offset integer, ambos obligatorios si cursor no null. Ejemplo ejecutable de manifest/cursor: ejecutar §1.10/1.11 y seleccionar resultado `->'manifest'` o `->'next_cursor'`; no rellenar hashes de muestra. Readback histórico §1.12 usa exactamente manifest/digest devueltos.

### 2.7. Ocurrencia, observaciones y NUCLEO_DECISION_CALCULATION_V1

| Nombre | Tipo | Obligatorio | Descripción / valores |
| --- | --- | --- | --- |
| occurrence.request_sha256 | string | Sí | 64 hex |
| occurrence.execution_id,event_id,authority_receipt_ref | string | Sí | No vacíos |
| occurrence.effect_scope,operation_revision_sha256,event_contract_ref | string | Sí | Iguales al contexto |
| observations[] | object | Sí por grupo | rule_code string,revision integer,digest string,condition_path array,occurrence object,facts object,evidence_refs object |
| facts.<fact_code> | JSON tipado no nulo | Sí | Exactos requeridos por grupo/nucleo_hechos, sin extras |
| evidence_refs.<fact_code> | string | Sí | Referencia no vacía por hecho |

Salida campo por campo §1.13. Ejemplo exacto PG17 de ocurrencia/observación y cálculo §1.13 en mn2_applicability_pg17.sql; un grupo conforme no prueba conformidad global. 

### 2.8. Juicio en el mismo contexto (payload extensión G05, PENDIENTE #6041)
| Nombre | Tipo | Obligatorio | Descripción / valores |
| --- | --- | --- | --- |
| regla | string | Sí | Igual envelope |
| hash_evaluado | string | Sí | 64 hex del paquete |
| veredicto | string | Sí | PASS/DEVOLVER |
| puntajes | object | Sí | Mapa criterio activo→{puntaje:number 0..1,observacion:string si <1, >=10 caracteres} |
| juez | string | Sí | Identidad canónica ^[A-Z][A-Z0-9_-]{1,79}$, CLAUDE en este frente |
| modo | string | Sí | CONTEXTO_ACTUAL |
| revisor_es_productor | boolean | Sí | true |
| llamadas_modelo | integer | Sí | 0 |
| evidencia_ref | string | Sí | Referencia real >=5 caracteres |
| aprobacion_perfil | object | Solo saly | {perfil, ejecucion}. Solo con veredicto PASS |

**Aprobación por perfil (SALY).** Sin ella la evaluación da BLOQUEADA con motivo PERFIL, sea cual sea la nota.

1. El perfil sale de `NUCLEO_EVAL.PERFILES_APROBADORES` según la familia y debe ser distinto de `origen.proponente`. Si propuso el perfil de la familia, aprueba el suplente. Una familia ausente queda bloqueada.
2. El perfil escribe su dictamen como una línea propia de `risks` (`remaining_risks` en PERFIL-QUALITY-PACK): `nucleo://saly/<REGLA>@<VERSION>?paquete=<HASH_PAQUETE>&dictamen=APROBAR`, o `DEVOLVER`. Una línea por regla. Mencionar la regla no la aprueba.
3. La ejecución debe ser EJECUCION_PERFIL_LF de ese perfil, para SALY, COMPLETED, con los pasos 50 y 70 aprobados y resultado READY_FOR_REVIEW o PASS_TO_COMPOSER.
4. Registrar el juicio con `"aprobacion_perfil":{"perfil":"PERFIL-…","ejecucion":"EXEC-…"}`. Un rechazo devuelve todos los fallos en `validation_report`.
   Un PASS sin `aprobacion_perfil` se guarda y devuelve `result.aviso` con los perfiles de la familia (§1.5).
5. Otro contenido o versión exige otro dictamen. La publicación vuelve a comprobarlo.
6. Con perfil y nota de 85 o más, `promover` publica. MOTOR_DISPONIBLE y las familias de tipo LEGAL esperan además la decisión del dueño (`FAMILIAS_SIEMPRE_MANUAL`, `TIPOS_SIEMPRE_MANUAL`).

`saly.nucleo_vigentes_sin_perfil_v1()` lista las publicadas sin aprobación acreditada. lf_ops tiene el mismo motor con `NUCLEO_EVAL.PERFIL_OBLIGATORIO=false`.

Ejemplo: el test candidato genera j con jsonb_object_agg sobre nucleo_rubrica activa, hash_evaluado=hp y juez CLAUDE; SQL exacto §1.5. No copiar puntuaciones fixture a producción.

### 2.9. Decisión de promoción y deprecación

| Nombre | Tipo | Obligatorio | Descripción / valores |
| --- | --- | --- | --- |
| decision | object/null | No | Solo promoción MANUAL |
| decision.autoridad,decision.decision,decision.motivo | string | Si decision objeto | Autoridad vigente; APROBAR/RECHAZAR; motivo >=10 |
| autoridad,motivo | string | Sí en deprecar | Autoridad vigente y motivo >=10 |

Ejemplo de promoción AUTO: `"payload":{}` en el envelope §3.2. Resultado de evaluación se conserva íntegro (decision, versión, hash_paquete, evaluacion_id cuando registrada, nota/motivos/componentes según puerta); no exigir material inexistente en NO_APLICA. Ejemplo de payload de deprecación en fixture §1.7 usa autoridad ZZT-Q, motivo de fixture; no autoridad de producción.

### 2.10. ci-run-observation/v1 (G05, PENDIENTE #6037)

| Nombre | Tipo | Obligatorio | Descripción / valores |
| --- | --- | --- | --- |
| evidence_schema_version | string | Sí | ci-run-observation/v1 |
| repository | string | Sí | owner/repo |
| pr | integer | Sí | >0 |
| head_sha | string | Sí | 40 hex |
| run_id | string | Sí | Entero positivo en string |
| run_attempt | integer | Sí | >0 |
| workflow_ref,check_name | string | Sí | No vacíos |
| status | string | Sí | queued,in_progress,waiting,pending,requested,completed |
| conclusion | string/null | Sí | null no terminal; completed success/failure/cancelled/timed_out/action_required/neutral/skipped/stale/startup_failure |
| created_at,observed_at | string timestamp | Sí | Válidos, observed_at>=created_at |
| validation_report | object/null | Sí | Null o FAIL original de completed/failure; failures y failure_count consistentes, domain/code, action no vacía si presente; domains_not_run opcional; >=1 failure o dominio pendiente |

Ejemplo exacto candidato:

```json
{
  "evidence_schema_version": "ci-run-observation/v1",
  "repository": "fixture/any-repo",
  "pr": 37,
  "head_sha": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
  "run_id": "9001",
  "run_attempt": 1,
  "workflow_ref": ".github/workflows/pase.yml",
  "check_name": "PASE",
  "status": "in_progress",
  "conclusion": null,
  "created_at": "2026-12-01T00:00:00Z",
  "observed_at": "2026-12-01T00:00:01Z",
  "validation_report": null
}
```

G05 PASS en #6037. La proyección no autentica el origen. Solo PASE/failure con informe completo → PASE_REJECTED; success terminal → TERMINAL_PASS; otros terminales sin veredicto → UNDETERMINED. Hechos ci_observation_state y ci_run_age_seconds; null no es hecho no nulo exigible.

### 2.11. Catálogo compartido de errores

Fuente de acciones: `plataforma.nucleo_errores`, readback RO al corte. Resolver el código exacto y devolver su acción; no inventar códigos ni omitir FAIL. La tabla incluye errores NUCLEO_* del catálogo publicado (administración, lectura, evaluación y guardas de integridad).

| Código | Significado | Acción |
|---|---|---|
| `NUCLEO_CONTRADICCION_INDETERMINADA` | No se pudo demostrar disjunción de condiciones con efectos incompatibles | Resolver el solapamiento con condiciones verificables o ampliar el evaluador determinista antes de proponer. |
| `NUCLEO_CONTRADICCION_REGLA` | Condiciones simultáneas con decisiones incompatibles en el mismo nodo | Reformular condiciones o efectos para eliminar el solapamiento; conservar el alcance autorizado. |
| `NUCLEO_DECISION_AUTORIDAD_NO_VIGENTE` | La autoridad de la decisión no está vigente | Usar una autoridad vigente de nucleo_autoridades |
| `NUCLEO_DECISION_NO_APLICA` | Se envió una decisión humana para una evaluación que no es MANUAL | Atender los motivos de la evaluación |
| `NUCLEO_DEPRECAR_AUTORIDAD_NO_VIGENTE` | La autoridad indicada no está vigente | Verificar la autoridad correspondiente; no sustituirla. |
| `NUCLEO_DEPRECAR_CANDIDATA_PENDIENTE` | La regla tiene una candidata pendiente | Resolver la candidata por la ruta autorizada antes de deprecar. |
| `NUCLEO_DEPRECAR_CIERRE_INEXACTO` | No se cerró exactamente una versión | Abortar y verificar estado, versión y vigencia. |
| `NUCLEO_DEPRECAR_DEPENDIENTE_VIGENTE` | Una regla vigente depende de esta regla | Evaluar dependencia y obtener autorización para resolverla. |
| `NUCLEO_DEPRECAR_ESTADO_INEXACTO` | No se cambió exactamente una identidad vigente | Abortar y comprobar estado y concurrencia. |
| `NUCLEO_DEPRECAR_NO_VIGENTE` | La identidad no está vigente | No deprecar candidatas, borradores, deprecadas o retiradas. |
| `NUCLEO_DEPRECAR_SIN_MOTIVO` | El motivo no cumple la longitud mínima | Registrar un motivo concreto de la decisión autorizada. |
| `NUCLEO_DEPRECAR_VERSION_OBSOLETA` | La versión/hash no coincide con la publicación abierta | Releer la publicación vigente y validar el hash antes de solicitar deprecación. |
| `NUCLEO_DESCARTE_AUTORIDAD_NO_VIGENTE` | La autoridad del descarte no está vigente | Usar una autoridad vigente |
| `NUCLEO_DESCARTE_SIN_CANDIDATA` | La regla no tiene versión candidata que descartar | Revisar la regla |
| `NUCLEO_DESCARTE_SIN_MOTIVO` | Falta el motivo del descarte | Indicar un motivo de al menos 10 caracteres |
| `NUCLEO_EFECTO_CONFIG_INVALIDO` | Vocabulario de conducta ausente o inválido | Restaurar la versión vigente del vocabulario de conducta. |
| `NUCLEO_EFECTO_INVALIDO` | Efecto ajeno al vocabulario de la naturaleza | Elegir un efecto del vocabulario vigente de la naturaleza. |
| `NUCLEO_ERROR_ACCION_INVALIDA` | Significado o acción correctiva insuficiente | Registrar significado y acción de al menos diez caracteres. |
| `NUCLEO_ERROR_CODIGO_INVALIDO` | Código sin prefijo de familia activa | Usar prefijo de familia activa o NUCLEO_ histórico. |
| `NUCLEO_ERROR_PEP_INVALIDO` | Puerta sin identidad de PEP registrado | Indicar un nodo MODULO.* registrado como puerta. |
| `NUCLEO_EVAL_CONFIG_FALTA` | Falta un peso, umbral o plazo en la configuración de la instancia | Registrar el valor en la configuración global |
| `NUCLEO_EVAL_DECIMALES_INVALIDOS` | Los decimales del redondeo no son un entero entre 0 y 10 | Corregir el parámetro de decimales |
| `NUCLEO_EVAL_DIVISION_CERO` | Un cálculo divide entre cero con los valores de la prueba | Revisar el divisor o agregar una condición que lo excluya |
| `NUCLEO_EVAL_HECHO_SIN_VALOR` | Una prueba no trae valor para un dato de la condición | Agregar el dato a la entrada de la prueba |
| `NUCLEO_EVAL_LISTA_INVALIDA` | La suma recibió algo que no es una lista | Entregar el dato como lista en la entrada de la prueba |
| `NUCLEO_EVAL_NO_NUMERICO` | Un cálculo recibió un valor que no es número (o un elemento de la lista sin el campo) | Corregir el dato o el campo que se suma |
| `NUCLEO_EVAL_NODO_INVALIDO` | La condición tiene un nodo que no es un objeto | Corregir la forma de la condición |
| `NUCLEO_EVAL_OPERADOR_INVALIDO` | La condición usa un operador desconocido | Usar y, o, no, =, !=, >, >=, <, <=, +, -, *, /, max, min, suma o redondeo |
| `NUCLEO_EVAL_PARAM_INEXISTENTE` | La condición o una prueba usa un parámetro que no existe | Registrar el parámetro o corregir su nombre |
| `NUCLEO_EVAL_PESOS_INVALIDOS` | Los pesos de la evaluación no suman 100 | Corregir los pesos en la configuración |
| `NUCLEO_EVAL_UMBRALES_INVALIDOS` | El umbral de revisión es mayor que el automático | Corregir los umbrales en la configuración |
| `NUCLEO_HECHO_COLUMNA_INEXISTENTE` | Un hecho apunta a una columna que no existe | Corregir tabla y columna de referencia |
| `NUCLEO_HISTORIAL_INMUTABLE` | Se intentó cambiar o borrar un registro de historial | El historial solo admite inserciones |
| `NUCLEO_IMPLEMENTACION_VERSION_NO_PUBLICADA` | Se registró la implementación de una versión no publicada | Registrar solo versiones publicadas |
| `NUCLEO_JUICIO_HASH_DISTINTO` | El juez evaluó un contenido distinto del vigente | Volver a juzgar con el hash actual |
| `NUCLEO_JUICIO_RUBRICA_INCOMPLETA` | Falta un criterio de la rúbrica o su observación | Puntuar todos los criterios activos y observar los menores que 1 |
| `NUCLEO_JUICIO_SIN_VERSION_CANDIDATA` | La regla no tiene una versión candidata que juzgar | Proponer una versión antes de juzgar |
| `NUCLEO_JUICIO_VEREDICTO_INCOHERENTE` | Veredicto PASS con una dimensión bajo el umbral | Corregir el veredicto o los puntajes |
| `NUCLEO_NODO_INEXISTENTE` | El nodo pedido no existe en el árbol de alcance | Usar un código de nucleo_nodos |
| `NUCLEO_NODO_NIVEL_INVALIDO` | Un nodo cuelga de otro de nivel igual o inferior | Respetar GLOBAL, AMBITO, MODULO, PANTALLA, COMPONENTE |
| `NUCLEO_PARAMETRO_INEXISTENTE` | Se registraron metadatos de un parámetro que no existe en la configuración | Crear primero el parámetro |
| `NUCLEO_PROPUESTA_CONTROL_FALLIDO` | Control determinista de propuesta no satisfecho | Corregir el control identificado según el detalle devuelto. |
| `NUCLEO_PRUEBA_FUERA_DE_VERSION` | Se agregaron pruebas a una versión ya registrada | Las pruebas se registran con su versión; proponer un cambio |
| `NUCLEO_PRUEBA_INMUTABLE` | Se intentó cambiar o borrar una prueba | Proponer un cambio de la regla |
| `NUCLEO_PUBLICAR_NO_CANDIDATA` | La versión a publicar no está candidata | Revisar el estado de la versión |
| `NUCLEO_PUBLICAR_SIN_PROMOCION` | La versión no tiene evaluación AUTO ni aprobación sobre su contenido actual | Promover por nucleo_regla_promover_v1 |
| `NUCLEO_REGLA_INEXISTENTE` | La regla indicada no existe | Revisar el código de la regla |
| `NUCLEO_RELACION_CICLO` | Una dependencia o reemplazo cerraría un ciclo | Revisar las relaciones entre reglas |
| `NUCLEO_RESULTADO_CODIGO_INVALIDO` | Código de resultado ausente o sin acción correctiva registrada | Registrar el código y acción en nucleo_errores y enviar codigo_resultado. |
| `NUCLEO_REVISION_SCOPE_CONFLICT` | La aplicación de alcance cambió durante la revisión | Releer la aplicación sin crear otra ruta de escritura |
| `NUCLEO_REVISION_VERSION_CONFLICT` | Cambió la versión candidata mientras se revisaba | Releer versión y hash antes de reintentar |
| `NUCLEO_VERSION_ALTA_INVALIDA` | Una versión intentó nacer publicada o con fechas | Registrar por la puerta de propuesta |
| `NUCLEO_VERSION_INMUTABLE` | Se intentó cambiar el contenido de una versión | Proponer un cambio de la regla |
| `NUCLEO_VERSION_TRANSICION_FUERA_DE_RUTA` | Se cambió el estado de una versión sin pasar por promoción o descarte | Usar las puertas de promoción o descarte |
| `NUCLEO_VERSION_TRANSICION_INVALIDA` | Transición de estado de versión no permitida | Revisar el ciclo CANDIDATA, PUBLICADA, DESCARTADA |

**Candidatos, pendientes de publicación:** estos cinco códigos pertenecen a las migraciones indicadas, no al catálogo actual.

| Código | Significado | Acción |
|---|---|---|
| TIMEOUT_RETRY_CI_PENDING (#6037) | CI no terminal dentro del plazo o evidencia indeterminada | Consultar la misma corrida exacta o recuperar evidencia vigente; mantener ESPERAR y no cerrar el turno. |
| TIMEOUT_RETRY_CI_STALLED (#6037) | CI no terminal alcanzó el plazo del Núcleo | Diagnosticar y recuperar la corrida mediante D07 autorizado; conservar el mismo alcance. |
| TESTING_OBLIGATIONS_CI_REJECTED (#6037) | PASE emitió rechazo terminal para el candidato exacto | Aplicar todas las correcciones del validation_report de PASE y volver a empujar, sin repetir el juicio del PR ni cerrar el turno. |
| NUCLEO_JUICIO_PROPONENTE_NO_ACREDITADO (#6041) | No consta proponente de la versión candidata | Proponer una revisión gobernada con identidad canónica del proponente en origen.proponente; no imputar al solicitante humano. |

**Códigos de transporte publicados por #6033, no presentarlos como filas de nucleo_errores:** NUCLEO_REQUEST_SCHEMA_INVALID/OP_INVALID/RULE_INVALID/VERSION_INVALID/PAYLOAD_INVALID/HASH_INVALID (prefijo NUCLEO_REQUEST_ para cada uno): corregir esquema y reenviar por Edge; NUCLEO_OIDC_SIGNATURE_INVALID/SCOPE_INVALID/IDENTITY_INVALID/OWNER_REQUIRED/CLOCK_INVALID (prefijo NUCLEO_OIDC_): recuperar workflow/actor/token autorizados; NUCLEO_GOVERNED_ADMISSION_FAILED: atender todos los failures; NUCLEO_REQUEST_PIN_STALE: releer versión y hash; NUCLEO_OIDC_RUN_REPLAY_MISMATCH: reconciliar y usar Issue/run nuevos si otra solicitud; NUCLEO_DOOR_REJECTED: revisar puerta y contrato; NUCLEO_RECEIPT_INVALID: operación revertida, reconciliar G05. Parser/Edge pueden rechazar antes del RPC: conservar reporte y acción que realmente devuelvan, no inventar evento de base. UNDETERMINED y razones de paquete (p. ej. APPLICABILITY_NOT_BOUND, OCCURRENCE_BINDING_INVALID, PARAMETER_REFERENCE_MISSING) son disposiciones del cálculo, no códigos de catálogo nuevos.



## 3. Procedimientos

### 3.1. Ciclo y envío automatizado (referencias §1.1–1.7)

**Precondición común.** Autorización de publicación del dueño registrada. El revisor ejecuta `gh api` desde la cuenta del dueño, con actor_id=repository_owner_id (259964988); no bot ni credencial alternativa. Reconciliar Train, despliegue, contratos y pines; bloquear si falta evidencia. Para el ejemplo ENF_CI_PENDING, esperar #6037 publicado y después #6041 publicado con ambas extensiones G05 preservadas. El juicio es actividad independiente real, no un PASS autogenerado.

1. **Proponer.** Recuperar la ficha completa y pruebas desde el merge SHA inmutable. Verificar catálogo, clase/nodo, autoridad, condiciones, hechos y parámetros, código/acción, casos positivos/negativos y conflictos. Ejecutar G05 y puerta; para NUEVA expected_version=0 y expected_hash=null, para REVISION recuperar los pines actuales. Enviar un Issue por regla. Exigir disposition CANDIDATA, versión positiva y hashes reales, registrar receipt y readback. Si falla, corregir todos los FAIL antes de reemitir.
2. **Juzgar.** Con la versión/hash del paquete registrado, el procedimiento de juicio vigente evalúa la rúbrica activa y el material exacto; genera payload real con identidad y referencia de evidencia. Enviar Issue op=juzgar tras disponibilidad de #6041. Exigir JUICIO_REGISTRADO y juicio persistido sobre la versión/hash. Si DEVOLVER, preparar revisión y repetir ciclo; no promover. No existe todavía ruta Issue/OIDC de juzgar en #6033.
3. **Promover a sombra.** Con juicio vigente y PASS sobre el hash, enviar op=promover con payload {}. Si PENDIENTE_DECISION, recuperar decisión auténtica MANUAL del dueño y reemitir con pin actual; si BLOQUEADA/DEVUELTA/RECHAZADA, mantener candidata. No inventar una decisión. Para impacto REVISAR y plazo_dias=14, el Núcleo fija publicada_desde=now(), exigible_desde=publicada_desde + interval '14 days'. Verificar publicación, fechas y recibo persistido. Impacto NINGUNO usa plazo 0; si plazo no explícito se usa NUCLEO.PLAZO_IMPLEMENTACION_DIAS. No forzar sombra alterando fechas.
4. **Exigible.** No abrir Issue ni ejecutar UPDATE para vencer sombra: la selección por fecha cambia automáticamente en exigible_desde; nueva regla NOT_DUE antes; una sucesora puede conservar predecesora exigible por cadena exacta. Releer paquete en fecha autorizada, comprobar exigibilidad, binding y evidencia. Mantener pines de corridas en curso. P3 aplicará solo tras barrera de admisión y ausencia de ejecuciones, CLAIM y leases de la revisión anterior; plazo vencido por sí solo no habilita P3. Para extender sombra, revisión nueva.
5. **Deprecar (§1.7).** Reconciliar dependientes, candidata, autoridad y pin publicado; wrapper valida package_sha256 y traduce a version_sha256 (hash0), verificado en fuente publicada. Enviar deprecar por §1.3; exigir DEPRECADA, cierre vigente_hasta, nucleo_deprecaciones y recibo G05. La prueba de puerta histórica no acredita un caso live OIDC; reconciliar antes de declarar cierre.
6. **Retirar.** La identidad DEPRECADA sale de selección CURRENT y conserva historial; comprobar ausencia de selección, referencias y consumidores activos, mantener recuperación PINNED. RETIRADA existe en catálogo de estados, pero no se encontró puerta de retiro de regla ni op=retirar en wrapper/G05; **pendiente de ruta gobernada**, no inventar automatización ni borrar registros. El agente detiene esta transición con diagnóstico y evidencia hasta homologación de ruta. No equivale deprecar a RETIRADA.

### 3.2. Ejemplo real: ENF_CI_PENDING (payload candidato, no ejecución)

Fuente exacta: [ci_pending.json](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/f5269857d2ff4676bb68aa6682053c9fe41ee0f1/sandbox/lf_contract_gate_test/nucleo_ci/r_p2b/ci_pending.json) (incluye origen.proponente GPT). Reglas hermanas ci_stalled.json y ci_rejected.json en la misma ruta. Familia TIMEOUT_RETRY, clase TRANSVERSAL, naturaleza CONDUCTA, código TIMEOUT_RETRY_CI_PENDING, autoridad POL-LF-NATIVE-CONTINUATION, sombra 14 días. Casos reales del candidato: NONTERMINAL a 1799 s → true, 1800/1801 s → false; UNDETERMINED → true; TERMINAL_PASS/PASE_REJECTED → false. Pruebas usan expresiones relativas al parámetro, no literales fijos. No usar estos datos como evidencia de corrida live.

Comandos de referencia para el agente autorizado (no ejecutar en borrador):

```bash
set -euo pipefail
repo=cristhianlujan/claude-persona-lf-patch
test "$(gh api user --jq .id)" = 259964988
merge_sha=$(gh api "repos/$repo/pulls/6037" --jq 'select(.merged == true) | .merge_commit_sha')
test -n "$merge_sha"
test "$(gh api "repos/$repo/pulls/6041" --jq .merged)" = true
# Exigir además readback PASS de Train, deploy y G05 ambas ramas.
dir=sandbox/lf_contract_gate_test/nucleo_ci/r_p2b
gh api --method GET "repos/$repo/contents/$dir/ci_pending.json" -f ref="$merge_sha" --jq .content | base64 -d > proponer.json
jq -e '.op=="proponer" and .regla=="ENF_CI_PENDING" and .expected_version==0 and .expected_hash==null and .payload.origen.proponente=="GPT"' proponer.json >/dev/null
# Antes de abrir: reconciliar título/cuerpo, eventos, candidato, pin y envíos previos.
# Solo tras constatar ausencia de envío previo, ejecutar:
number=$(gh api --method POST "repos/$repo/issues" -f title="R-P2b proponer ENF_CI_PENDING @$merge_sha" -f body="$(cat proponer.json)" --jq .number)
gh api --method POST "repos/$repo/issues/$number/labels" -f 'labels[]=lf-profile-resume-governed'
```

El agente enumera Issues con `gh api --paginate "repos/$repo/issues?state=all&per_page=100"`, filtra título/cuerpo exactos y coteja eventos con `gh api "repos/$repo/issues/$number/events"`. Reutiliza solicitud existente sin modificar cuerpo; no reetiqueta mientras la corrida sea incierta. Para reintento sin efecto comprobado y autorizado, retirar/reponer etiqueta y recuperar nuevo run; no reemitir propuesta ya registrada con pin 0. Enumerar corridas con `gh api --paginate "repos/$repo/actions/workflows/lf-edge-deploy-credential-readback.yml/runs?event=issues&per_page=100"`, correlacionar actor, evento, etiqueta, tiempo, hash canónico y run/intento; no tomar simplemente último run. `gh run view "$run" --repo "$repo" --json status,conclusion,jobs` y `gh run download "$run" --repo "$repo" -n "profile-native-output-$run" -D "$dest"`. Leer profile-native-continuation.json o JSON phase=NUCLEO_RULE del log. Exigir success, verified=true, reply.outcome=OK, receipt exacto y disposición esperada, reconciliar con lf_eventos.

Para juzgar, promover y deprecar el agente reutiliza el mismo envío Issue/label/recuperación, con título único por op, regla, versión y merge SHA; cuerpo generado por `jq` desde readback, nunca hashes inventados:

```bash
# Variables version/package_sha256 recuperadas de recibo CANDIDATA reconciliado.
# juicio.json lo produce el procedimiento de juicio vigente sobre el paquete real,
# no este ejemplo. Debe contener la rúbrica y evidencia auténticas.
jq -e --arg hash "$package_sha256" '.regla=="ENF_CI_PENDING" and .hash_evaluado==$hash and .juez=="CLAUDE" and .modo=="CONTEXTO_ACTUAL" and .revisor_es_productor==true and .llamadas_modelo==0' juicio.json >/dev/null
jq -n --argjson v "$version" --arg h "$package_sha256" --slurpfile j juicio.json '{schema_version:"LF_NUCLEO_RULE_REQUEST_V1",op:"juzgar",regla:"ENF_CI_PENDING",expected_version:$v,expected_hash:$h,payload:$j[0]}' > juzgar.json
# Después de readback JUICIO_REGISTRADO + PASS vigente:
jq -n --argjson v "$version" --arg h "$package_sha256" '{schema_version:"LF_NUCLEO_RULE_REQUEST_V1",op:"promover",regla:"ENF_CI_PENDING",expected_version:$v,expected_hash:$h,payload:{}}' > promover.json
# Deprecación solo tras verificar pin publicado, dependencias y autoridad.
# autoridad/motivo provienen de decisión autorizada y pin publicado actual.
jq -n --argjson v "$version" --arg h "$package_sha256" --arg a "$autoridad" --arg m "$motivo" '{schema_version:"LF_NUCLEO_RULE_REQUEST_V1",op:"deprecar",regla:"ENF_CI_PENDING",expected_version:$v,expected_hash:$h,payload:{autoridad:$a,motivo:$m}}' > deprecar.json
```

El procedimiento completo de #6037 está en su [README candidato](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/f5269857d2ff4676bb68aa6682053c9fe41ee0f1/sandbox/lf_contract_gate_test/nucleo_ci/r_p2b/README.md) y el contrato de juicio de #6041 en [r_p2a](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/e0db8c70e21596f1e7c63b83e3125cf37a7780ed/sandbox/lf_contract_gate_test/nucleo_ci/r_p2a/README.md). Esta guía manda la reconciliación actual: origen.proponente ya está en los tres payloads; no reescribirlos.


### 3.3. Ciclo, auditoría y readback

```text
NUEVA → CANDIDATA → juicio exacto → evaluación / decisión → PUBLICADA en sombra
  → exigible por fecha → DEPRECADA (sale de CURRENT) → RETIRADA (ruta pendiente)
  └→ DEVOLVER / revisión nueva; conservar historial y pruebas
```

| Evidencia | Persistencia / readback |
|---|---|
| Propuesta | nucleo_reglas, nucleo_regla_versiones (ficha, origen, estado, hash), nucleo_aplicaciones, nucleo_regla_pruebas y relaciones. |
| Juicio | nucleo_juicios (regla/version, hash_evaluado, juez, modo, procedencia, evidencia_ref, rúbrica y dimensiones); no reemplazar juicio por reporte CI. |
| Promoción | nucleo_evaluaciones, nucleo_decisiones cuando MANUAL; nucleo_regla_versiones publicada_desde/exigible_desde/vigente_hasta. |
| Deprecación | nucleo_deprecaciones, estado DEPRECADA y vigencia cerrada, versiones y pruebas preservadas. |
| Cada puerta Issue/OIDC que llega al recibo | public.lf_eventos: evento_tipo GOVERNANCE_AUDIT, entidad_tipo NUCLEO_RULE, productor NUCLEO_RULE_GOVERNED_OIDC_V1, created_by_execution_id GITHUB-OIDC-NUCLEO-<run>-R<attempt>, payload.evidence_schema_version operational-event/v2, payload.nucleo_receipt validado por G05. Inserción atómica con puerta; acceptance_declared=false. No almacenar JWT. |
| Evidencia de transporte | Issue/cuerpo exacto, run/intento/workflow_sha, artefacto profile-native-output-<run>/profile-native-continuation.json, logs. Cotejar request_sha256 y receipt_sha256, no solo success. |
| Consumo PEP | Pinar manifest/digest y contexto por ejecución; conservar recibo de transición vigente (private.lf_execution_transition_receipts_v1 contiene occurrence, normative_status/reason/calculation_digest, receipt_sha256 y decision_material). P3 debe acreditar escritura/lectura y enlace a evidencia CI; no declarar recibo operativo nuevo ya activo. |

Consultas readback RO (no writes, no secretos):

```sql
SELECT v.regla,v.version,v.hash,v.estado,v.plazo_dias,v.publicada_desde,
       v.exigible_desde,v.vigente_hasta,
       v.exigible_desde = v.publicada_desde + interval '14 days' AS plazo_ok,
       v.publicada_desde <= now() AND now() < v.exigible_desde AS en_sombra,
       a.nodo,a.modo
FROM plataforma.nucleo_regla_versiones v
JOIN plataforma.nucleo_aplicaciones a ON a.regla=v.regla
WHERE v.regla='ENF_CI_PENDING' ORDER BY v.version;
SELECT id,entidad_codigo,created_by_execution_id,payload->'nucleo_receipt' AS recibo
FROM public.lf_eventos
WHERE evento_tipo='GOVERNANCE_AUDIT' AND entidad_tipo='NUCLEO_RULE'
  AND payload->>'producer'='NUCLEO_RULE_GOVERNED_OIDC_V1'
  AND entidad_codigo='ENF_CI_PENDING' ORDER BY id;
SELECT regla,version,hash_evaluado,juez,modo,veredicto,evidencia_ref
FROM plataforma.nucleo_juicios WHERE regla='ENF_CI_PENDING';
```

Tras promoción inmediata exigir publicada, plazo_ok y en_sombra verdaderos, ETAPA.ADMISION/HEREDA; tras fecha exigible, verificar nueva selección por nodo y transición exacta. Comparar versión/hash con recibos, juicio con package_sha256 (no confundir con version_sha256); un evento por run/intento, recibo íntegro, sin cambios a versiones ajenas. Verificar G05 en puerta autorizada, no simular validación mediante lectura de una etiqueta. Tras deprecación readback adicional de nucleo_deprecaciones y ausencia de CURRENT; historial permanece.


### 3.4. Incorporar PEP nuevo

1. Declarar nodo MODULO.* bajo AMBITO apropiado en nucleo_nodos por ruta constructiva autorizada; comprobar jerarquía, identidad estable, alcance y herencia. Si código de error nuevo, familia activa (o NUCLEO_ histórico), puerta MODULO.* registrada, significado y acción >=10 caracteres. No alterar árbol o catálogo con escritura directa.
2. Definir contrato de evento/paso, ocurrencia, effect_scope, productor/ref de cada hecho, esquema G05 y límites de autoridad. Registrar hechos/unidades, vocabulario de familia y parámetros en catálogos vigentes; seleccionar regla por alcance, no literal de operación. Proponer reglas y aplicabilidad por ruta del apartado 4.
3. Integrar por interfaz común: contexto → paquete CURRENT por nodo/fecha → pin → observaciones verificadas → cálculo → aplicación del PEP. En reanudación recuperar los pines existentes; no recalcular con revisión distinta. Guardar evidencia en registro/recibo vigente, no crear tabla paralela.
4. Validar determinísticamente G05 y todos los dominios aplicables con `validation_report` compartido (misma fuente que PASE); no saltar validadores ni repetirlos cognitivamente. Probar positivos, negativos, herencia y especialización, conflicto, sombra/exigibilidad, parámetros, evidencia ausente/obsoleta, rollback, reanudación, carga y límites, compatibilidad de consumidores antiguos.
5. Mapear efectos a transiciones autorizadas: BLOQUEAR no permite, ESPERAR conserva checkpoint y recupera evidencia, CORREGIR deriva al reparador y revalida sin cerrar; otros efectos según contrato. Persistir decisión, evidencia y siguiente acción; verificar readback y autoridad antes de cierre.
6. Calificar sucesor en sandbox y pasar PASE. Para corte, barrera de admisión compartida y condición verificable cero ejecuciones, CLAIM y leases activos de revisión anterior; revalidar bajo barrera para evitar carreras y activar automáticamente por ruta gobernada, con recibo y readback. Si hay actividad o evidencia insuficiente conservar revisión anterior. P3 implementará este patrón para D06.
7. Actualizar este contrato de consumo con PR, revisión, esquemas, errores, pasos y pruebas nuevas (checklist de auditoría punto 9). No cerrar ni marcar consumo acreditado sin evidencia efectiva.


## 4. Límites y pendientes

**Capturas de respuesta (control 9, mejora v2.1):** se revisaron cuatro logs terminales exactos. Solo se recuperaron cuerpos completos del replay histórico de propuesta (OK/error, antes de #6032), de la puerta SQL de promoción (OK) y del reporte G05/PG17 de admisión candidato ENF_CI_PENDING. No se presentaron estos objetos como respuestas del wrapper actual. Los logs de los demás casos emiten marcadores PASS y aserciones, no JSON íntegro. Readback RO al corte: cero filas de lf_eventos para producer NUCLEO_RULE_GOVERNED_OIDC_V1; current_user supabase_read_only_user sin EXECUTE de wrapper, G05 ni paquete. No hay PostgreSQL 17 local disponible. No se modificaron pruebas ni workflows para obtener nuevas capturas en este PR de documentación. Pendiente reproducir el carrier PG17 aislado con impresión íntegra por caso; conservar todos los campos de primer nivel, incluidos null, y recortar solo estructuras internas con `"..."`. No declarar acreditación completa de ejemplos hasta recuperarlas.


- #6037 y #6041 no mergeados al corte; publicar primero #6037, sincronizar #6041 con main y probar conteo/preservación de ramas G05 incluida CI y juzgar. No marcar ready por este documento.
- P3 diseño aceptado; no construcción/activación hasta cero ejecuciones, CLAIM y leases de revisión anterior bajo barrera. Las tres fichas CI carecen de binding de aplicabilidad; el consumo exigible requiere material y hechos no nulos. ESPERAR conserva checkpoint, CORREGIR usa D07 autorizado sin cerrar turno.
- Núcleo calcula, no otorga autoridad; G05 valida forma, no autenticidad/completitud ni independencia criptográfica del modelo. La contradicción de #6032 se limita a gramática acreditada (boolean/text =/!=, parámetros escalares); otros casos UNDETERMINED bloqueante.
- RETIRADA existe como estado, pero no se halló operación retirar gobernada; no simular retiro con UPDATE/DELETE, ni equiparar DEPRECADA con RETIRADA. No hay nueva infraestructura ni cambio D06/D07.
- Corrección de v1: el wrapper publicado invoca deprecar con hash0 de versión; no package0. Se elimina el supuesto bloqueo de traducción. La acreditación del ejemplo exitoso de deprecación OIDC live no está disponible; readback count(nucleo_deprecaciones)=0. El test histórico de puerta tiene aserciones pero no se recuperó evidencia terminal específica. Los ejemplos de mutación exitosa del wrapper proponer/promover están acreditados en sandbox candidato #6041, no como recorrido live de #6033. Otros ejemplos de guardas inferidos de definición están identificados como tales. No declarar punto 9 aprobado antes de completar las pruebas requeridas por el revisor.
- No DDL/DML directo, secretos, concesión de permisos, tokens pagados, fixtures de evidencia productiva ni reescritura histórica. Instalación por Train; efectos por puerta autorizada. 

## 5. Historial de cambios

| Versión | PR | Cambio |
|---|---|---|
| v1.0 | #6043 / 9ea4a9e2 | Ocho secciones, catálogo y receta CI, primera documentación. |
| v2.0 | #6043 / este commit | Plantilla API 0–5; firmas/ACL, parámetros, respuesta, errores por interfaz, ejemplos y evidencia PG17/readback; corrección de hash de deprecación. |
| v2.1 | #6043 / este commit | Respuestas reales recuperadas de logs, sin proyección de campos superiores; capturas no disponibles marcadas pendientes con receta de recuperación. |
| v2.2 | P2c · #6067–6069 | Propuestas y recibos cotejados con Actions y Núcleo. |
| v2.3 | #6071 · #6072–#6078 | Juicios, dos promociones AUTO con fechas/recibos íntegros; dos cuerpos de propuesta preparados, bloqueo real de hecho/productor. |
| v2.4 | #6085 / #6077–#6078 | ACTIVATE publicado y leído; dos candidatas nuevas con recibos G05; juicios/promociones pendientes al corte. |
| v2.5 | #6071 / #6104–#6107 | Juicio histórico y promoción AUTO de PENDING v2 / UNDETERMINED_EXPIRED v1, readback +14 días. P2c cerrado. |

Fuentes: [P1](../../../supabase/migrations/20261216230000_lf_nucleo_rules_as_data_p1_v1.sql), [P1b](../../../supabase/migrations/20261216232000_lf_nucleo_rules_as_data_p1b_v1.sql), [P2](../../../supabase/migrations/20261216234500_lf_nucleo_rules_as_data_oidc_v1.sql), [MN2](../../../supabase/migrations/20261210121000_lf_nucleo_plataforma_aplicabilidad_autonoma_v1.sql), [MN2 tests](../../../sandbox/lf_contract_gate_test/nucleo_ci/mn2_applicability_pg17.sql), [estándar](../../lf_construction_standard_v1.md).

 
## 6. P2c — productor de edad de espera CI (activo)

**Alcance:** P4 publicado (`1201d459`); no modifica STALLED v1 / REJECTED v1
ni sus versiones, juicios, sombra, plazos o códigos. #6075/#6076 promovidas
(eventos 23038/23039, exigibles 31/12/2026 a las 22:18:21.615408Z y 22:19:26.680696Z).
PENDING v1 devuelto por Claude (#6074), DESCARTADA por sucesión del 18/12. #6081 registró el productor, #6084 lo calificó y #6085 lo activó. #6077/#6078 despachadas solo después del readback de la activación. Ambas PUBLICADA tras juicio y promoción; en sombra, aún no exigibles al cierre (ver readback final).

### Activación y consulta

Solo el Train ACTIVATE puede invocar `private.lf_fact_producer_activate_v1(p_code text,p_revision text,p_qualification uuid,p_train text) RETURNS bigint`. Usa `ci_wait_age_seconds`, revisión `f695016693ff9806baeb8f7b50f0573591da6407a351e6e5776c2d47e9237c7d`, recibo `b26bf9fc-eff1-43ee-929d-7a7bc7a43038` y ejecución actual del Train. La suite `296e1bf0-a85a-49df-a707-f622ac9896b5` tiene 18 PASS en #6084. El identificador devuelto queda vinculado exclusivamente a MODULO.D06. Verificar el estado COMPLETED y `manifest.lf_component_activation_readback_v1` junto con la fila y el pin vigentes antes de despachar reglas. El recibo incluye la revisión, hashes de contrato y definición, calificación, Train de origen, suite, alcance, ID y sonda sin ancla. Las pruebas aisladas no habilitan el consumo.

El consumidor interno llama a `private.lf_d06_ci_wait_fact_v1(p_execution_id text,p_step_id text,p_run_id text) RETURNS jsonb`. Ejemplo reproducible de PG17 con el sujeto del ensayo y paso ajeno, una vez activo el pin:

```sql
SELECT private.lf_d06_ci_wait_fact_v1('ZZT-P4','different-step','9001')
       #> '{resolved,ci_wait_age_seconds}';
-- null JSON. Sin activación, la función completa devuelve NULL SQL.
```

Ante una excepción se revierte la transacción. Para `P2C_ACTIVATION_AUTHORITY_REQUIRED` comprobar el destino del Train. Para `P2C_ACTIVATION_SOURCE_DRIFT` cotejar contrato y función. Para `P2C_ACTIVATION_PROOF_MISMATCH` verificar la suite y #6084. Para `P2C_ACTIVATION_ALREADY_PRESENT` leer la activación existente y seguir sucesión. Para `P2C_ACTIVATION_READBACK_FAILED` revisar alcance, pin y sonda. Para `P2C_ACTIVATION_RECEIPT_CONFLICT` conciliar el manifiesto antes de reintentar.

| API privada | Firma / contrato |
|---|---|
| Productor | `private.lf_ci_wait_age_seconds_v1(p_execution_id text,p_step_id text,p_run_id text) RETURNS jsonb` |
| Resolución | `private.lf_d06_ci_wait_fact_v1(text,text,text) RETURNS jsonb` |
| Interfaz modular | `FACT_PRODUCER/ci_wait_age_seconds/<revision_sha256>`, major 1, scope MODULO.D06, READ_ONLY_NO_EFFECT |
| Consumo | `private.lf_d06_ci_observation_readback_v1(text,text,jsonb)` recupera identidad; `private.lf_d06_transition_ci_v1(jsonb,jsonb,timestamptz,timestamptz,text)` conserva presupuesto y recibe el hecho por el servidor; `private.lf_d06_package_enforcement_v2(jsonb,jsonb,jsonb,timestamptz,timestamptz,jsonb)` evalúa referencias exactas con G05 antes del Núcleo. No hay nuevo endpoint ni ALLOW por este hecho. |

**Entrada:** los tres IDs son obligatorios, el run debe ser numérico positivo. El readback existente recupera el run del contexto de D06, nunca una edad del caller. El productor solo lee la primera fila canónica de transición CI del mismo execution/step/run; compara los hashes de la decisión y del recibo CI interno, el execution y el step de la ocurrencia. Calcula floor(segundos entre recorded_at y statement_timestamp()); el reloj no es parámetro. No sustituye el plazo menor del carrier ni modifica el presupuesto D07. El primer tick sin recibo o material corrupto/ajeno devuelve desconocido, no cero/PASS; la salida anterior acotada sigue disponible.

**Respuesta:** `schema_version=LF_CI_WAIT_AGE_V1`, `resolved.ci_wait_age_seconds` (number|null), `execution_id`, `step_id`, `run_id`, `anchor_receipt_sha256` (sha256|null), `started_at` (timestamp|null), `observed_at` (reloj servidor), `effect_authority=false`. La resolución activa agrega `resolver_ref`, `activation_id`; sin activación válida devuelve SQL NULL. El consumidor conserva la edad G05 exacta de la corrida NONTERMINAL y el valor de observación terminal para evaluar NO_MATCH; para UNDETERMINED usa exclusivamente el hecho acreditado del recibo. No se acepta un valor suministrado externamente. El receipt D06 incorpora material del productor solo al evaluar una regla que lo refiere, de modo que reglas anteriores no adquieren otro origen.

| Resultado esperado, regla ligada por datos | Salida |
|---|---|
| UNDETERMINED, edad < parámetro | ESPERAR, siguiente tick mismo sujeto, menor de plazo existente y umbral |
| UNDETERMINED, edad >= parámetro | CORREGIR, TIMEOUT_RETRY_CI_READER_EXHAUSTED: recuperar lector servidor/broker, revalidar, no declarar PASS |
| NONTERMINAL | PENDING debajo del límite; STALLED desde el límite (edad original) |
| PASE_REJECTED | REJECTED, no solape |
| Falta ancla o resolución | Mantener E5 / salida previa con plazo; recuperar recibo exacto y revalidar, no reiniciar espera |

**Acreditación separada:** (1) registrar esta migración por Train; (2) obtener revisión y contrato exactos y evidencia PG17 terminal normalizada, con casos positivos/negativos; (3) migración única `lf_component_qualify_fact_producer_<revision>` usando `lf_component_qualify_v1`; (4) migración única `lf_component_activate_fact_producer_<revision>` con recibo exacto de QUALIFY y `lf_fact_producer_activate_v1`; cada paso tiene Train propio. No se fabrican recibos. (5) Readback activo y revisión; añadir a #6077/#6078 la referencia exacta de FACT_PRODUCER y binding de aplicabilidad, G05, OIDC y juicio en el mismo contexto. No publicar un PR en espera; preservar la sombra de 14 días y la recuperación automática.

**Ensayo:** `nucleo_ci/d06_ci_wait_age_pg17.py` y SQL adyacente, sobre clon real de P3b/D07c.3/P4. El clon D07 ya publicó PENDING v1 sintética: ensaya su CAMBIO a v2, no la identidad REVISION de #6077 (su v1 real seguía candidata al corte del ensayo). La prueba de activación PG17 usa únicamente catálogo/recibos sintéticos de fixture; conserva igualdad de decisiones anteriores, simula edad de recibo 1799/1800/1801, no reinicio, rechazo de caller/otro sujeto, ausencia y plazo menor. La salida JSON y los identificadores de revisión son evidencia del ensayo, no registro productivo.

### Readback gobernado y recibos de propuesta — 18/12/2026 (corte previo al juicio)

#6085 merge `71de783a833814a6e3fe4675f22a82eb53919665`, [Train R50350924914](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50350924914) COMPLETED, migración `20261218173611_lf_component_activate_fact_producer_f695016693ff9806baeb8f7b50f0573591da6407a351e6e5776c2d47e9237c7d.sql`. Readback RO de la fila ACTIVATE y del manifiesto de ejecución: `LF_P2C_ACTIVATION_READBACK_V1` PASS, activation_id=3, activation_current=true, MODULO.D06, revisión y calificación exactas de §6; sonda sin ancla `resolved.ci_wait_age_seconds=null`, effect_authority=false, no un PASS de CI. El PG17 19/19 es anterior al Train; no equivale a enforcement efectivo.

| Issue / regla | Recibo G05 / run OIDC (intento 1) | version | package_sha256 |
|---|---|---|---|
| #6077 ENF_CI_PENDING | 23052 / [50352217684](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50352217684) SUCCESS | 2 | `b47be5ceade340607d849ed0f8bbebd068f629940c4866b9e7389f301e13292f` |
| #6078 ENF_CI_UNDETERMINED_EXPIRED | 23053 / [50352221280](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50352221280) SUCCESS | 1 | `bb105534be933e8f1b36755e1e4324c9cc358c73bb4f3c770c16821604ab30c9` |

Ambas respuestas de job exacto `http_status=200, phase=NUCLEO_RULE, verified=true, reply.outcome=OK, replayed=false, disposition=CANDIDATA`. `validation_report` de 24/24 dominios PASS, 0 bloqueantes y 1 aviso no bloqueante por textos categóricos NONTERMINAL/UNDETERMINED (verificado vocabulario y 12 pruebas declarativas por regla). No confundir package_sha256 con version_sha256. Readback físico al corte de propuesta: ETAPA.ADMISION/HEREDA, plazo_dias=14, fechas publicada_desde y exigible_desde NULL. PENDING v1 DESCARTADA (no promovida); STALLED/REJECTED inalteradas, publicadas 17/12 y exigibles 31/12 a las fechas del corte anterior. Las acciones vigentes de TIMEOUT_RETRY_CI_PENDING y TIMEOUT_RETRY_CI_READER_EXHAUSTED se leyeron en nucleo_errores; las fichas acotan la espera al parámetro y al plazo existente.

El siguiente contrato se consumió por la misma ruta: juicio histórico y promoción solo PASS por orden 18/12 13:27 Lima. P5b #6083 permanece en borrador por orden del dueño 18/12 12:40 Lima, no se modifica.

### Cierre normativo P2c — 18/12/2026 (readback de publicación)

Juicio CLAUDE, INDEPENDIENTE, revisor_es_productor=false, PASS 7/7 por regla: #6104 (evento 23064 / run 50360233592) y #6105 (evento 23065 / run 50360235948). Ambos sobre los package_sha256 exactos del cuadro anterior. Orden dueño 13:27 Lima: promover las dos PASS. Issue/OIDC, sin decisión MANUAL ni escritura directa.

| Regla | Promoción / evento / evaluación | publicada_desde UTC | exigible_desde UTC | plazo_ok / en_sombra |
|---|---|---|---|---|
| ENF_CI_PENDING v2 | [#6106](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6106) / 23066 / 96, [R50360823688](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50360823688) SUCCESS, PROMOVIDA_AUTO | 2026-12-18T18:28:57.620487Z | 2027-01-01T18:28:57.620487Z | true / true |
| ENF_CI_UNDETERMINED_EXPIRED v1 | [#6107](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6107) / 23067 / 97, [R50360827373](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50360827373) SUCCESS, PROMOVIDA_AUTO | 2026-12-18T18:29:23.525486Z | 2027-01-01T18:29:23.525486Z | true / true |

RO: ambas PUBLICADA, plazo_dias=14, ETAPA.ADMISION/HEREDA, version_sha256 idéntico al de propuesta y juicio. Las cuatro reglas P2c están PUBLICADA con fechas +14 días y en_sombra=true al corte; PENDING v1 sigue DESCARTADA sin fechas. STALLED/REJECTED se preservaron (versiones, hashes y fechas originales). Las respuestas reales, completas a primer nivel, de los jobs 155362125960 y 155362371527 cotejan los recibos persistidos:

```json
{
  "http_status": 200,
  "phase": "NUCLEO_RULE",
  "reply": {
    "outcome": "OK",
    "receipt": {
      "disposition": "PROMOVIDA_AUTO",
      "evidence_schema_version": "nucleo-rule-governed-receipt/v1",
      "identity": {
        "actor_id": "259964988",
        "repository": "cristhianlujan/claude-persona-lf-patch",
        "run_attempt": "1",
        "run_id": "50360823688",
        "workflow_ref": "cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main",
        "workflow_sha": "f396e69a9d85850a4f69ecb8d46885e1dd5ec145"
      },
      "op": "promover",
      "package_sha256": "b47be5ceade340607d849ed0f8bbebd068f629940c4866b9e7389f301e13292f",
      "receipt_sha256": "6c04899ed49419e301aa41fb71a6c04adad3902c66b9b89eb65aeaeeae6a344f",
      "regla": "ENF_CI_PENDING",
      "request_sha256": "503ea7cc42e9e00d268e7bdf93dbf049a889cf5386e8da3f060992111e1d363e",
      "version": 2,
      "version_sha256": "e39193374d9174ee1d9f376636ce6c7e3cf592d186253c5e1b46493859e11670"
    },
    "replayed": false,
    "result": {
      "componentes": {
        "calidad": 1,
        "frescura": 1,
        "juicio": true,
        "profundidad": 1,
        "semantica": 1
      },
      "decision": "AUTO",
      "evaluacion_id": 96,
      "hash_paquete": "b47be5ceade340607d849ed0f8bbebd068f629940c4866b9e7389f301e13292f",
      "motivos": [],
      "nota": 100,
      "regla": "ENF_CI_PENDING",
      "resultado": "PROMOVIDA_AUTO",
      "version": 2
    }
  },
  "verified": true
}
```

```json
{
  "http_status": 200,
  "phase": "NUCLEO_RULE",
  "reply": {
    "outcome": "OK",
    "receipt": {
      "disposition": "PROMOVIDA_AUTO",
      "evidence_schema_version": "nucleo-rule-governed-receipt/v1",
      "identity": {
        "actor_id": "259964988",
        "repository": "cristhianlujan/claude-persona-lf-patch",
        "run_attempt": "1",
        "run_id": "50360827373",
        "workflow_ref": "cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main",
        "workflow_sha": "f396e69a9d85850a4f69ecb8d46885e1dd5ec145"
      },
      "op": "promover",
      "package_sha256": "bb105534be933e8f1b36755e1e4324c9cc358c73bb4f3c770c16821604ab30c9",
      "receipt_sha256": "0407be8715d9ff26a189d31b90cabebd5a216e1155fb7ec8a48e591169ea796c",
      "regla": "ENF_CI_UNDETERMINED_EXPIRED",
      "request_sha256": "0a147d01de85c67ee820d74b5a5151ef80194f84c18d169520d791494f1421e6",
      "version": 1,
      "version_sha256": "0262ae2ef1fac20481ca7e9664c9aa96541b75da6853562c1f53c8b14161452c"
    },
    "replayed": false,
    "result": {
      "componentes": {
        "calidad": 1,
        "frescura": 1,
        "juicio": true,
        "profundidad": 1,
        "semantica": 1
      },
      "decision": "AUTO",
      "evaluacion_id": 97,
      "hash_paquete": "bb105534be933e8f1b36755e1e4324c9cc358c73bb4f3c770c16821604ab30c9",
      "motivos": [],
      "nota": 100,
      "regla": "ENF_CI_UNDETERMINED_EXPIRED",
      "resultado": "PROMOVIDA_AUTO",
      "version": 1
    }
  },
  "verified": true
}
```

Cierre de P2c = productor activo, propuesta, juicio y publicación normativa en sombra, no activación exigible anticipada ni prueba de consumo del registrador real D06 (Frente A separado). Al alcanzar exigibilidad, usar el paquete/pin exactos y los controles de transición vigentes, sin alterar ejecuciones fijadas. No modificar #6083; P5b queda en borrador por decisión del dueño. EKB: #6100 preparado, pendiente publicación gobernada, no atribuir registros productivos sin readback.

### R2 · Respuesta y repetición de una operación por negocio

La primera respuesta incluye el informe completo de la puerta en `result` cuando lo emite.
El evento operativo conserva negocio, recibo íntegro y un resumen con `resultado`, `version`, `juicio_id`, `code` y `action` cuando aplican.
Al repetir el mismo run con la misma huella se devuelve ese resumen y el recibo original. Conservar el informe de la primera respuesta.
En #6614 el informe anidado declaraba PASS en un evento que prohíbe declarar aceptación. Ante un 502 comprobar recibos y versiones antes de reintentar.
