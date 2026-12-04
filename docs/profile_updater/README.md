# LF — ACTUALIZACION_PERFIL_LF | README operativo

**Estado del documento:** guía de operación y diagnóstico, no autorización de producción.
**Fuente de autoridad:** Supabase vivo (operación, pasos, política `POL-PROFILE-UPDATE-PASS`, ejecución y juez). Este README describe el funcionamiento comprobado del código GitHub y de las consultas; **si discrepa con la política activa, prevalece el snapshot Supabase de la ejecución**.
**Actualizado:** 2026-11-05 (§0 reglas de conducción). No contiene valores de perfiles/owners hardcodeados como regla general.

## 0. Reglas de conducción (leer primero; valen para todo el run, no hay que repetirlas)

Estas reglas aplican a cualquier agente (GPT o Claude) que ejecute `ACTUALIZACION_PERFIL_LF`. El dueño no debe recordarlas paso a paso.

1. **Un solo run continuo.** Desde la solicitud hasta el cierre en `main`, los pasos están encadenados: cada paso termina y arranca el siguiente sin esperar un "continúa". No se emiten informes de avance por lote, no se pide permiso por pasos ya cubiertos por la solicitud, no se cierra el turno con "siguiente lote definido". El único informe es el final (cierre con readback) o el de una parada grave.
2. **Solo se frena por una causa grave**, y se reporta con el código exacto:
   - un bloqueo gobernado que no tiene recuperación en la ruta existente (autoridad ausente, política vencida, gate que falla cerrado sin salida documentada);
   - una decisión del dueño irreversible o realmente ambigua (no lo es elegir método, nombre de rama o orden de pasos);
   - riesgo de seguridad, producción, gasto o pérdida de datos;
   - falta de una capacidad de entrega (ver regla 3).
   (Un rechazo literal de OpenAI no entra aquí: se trata con la regla 6 y el run sigue por lo independiente.)
   Todo lo demás —un check rojo, un falso negativo en las pruebas, un código de la tabla de errores conocidos— se corrige y se sigue, sin preguntar.
3. **Sin ZIP ni descargas.** El candidato nunca se entrega como archivo para que alguien lo descargue o lo suba a mano. Se escribe directamente en la rama `lf/**` del repositorio con la herramienta de escritura de GitHub disponible (conector o API), solo en los paths del perfil y después del paso de pre-escritura, y se relee desde la rama. Si el agente no puede escribir en GitHub, se detiene con `NATIVE_CANDIDATE_DELIVERY_UNAVAILABLE` y dice qué capacidad falta; no produce un ZIP como sustituto.
4. **Una evolución completa, no por lotes.** Todas las brechas medidas (las dimensiones S26 que fallan y los problemas del caso operacional) se resuelven en **un único candidato, un único PR**. No se parte el trabajo en "lote 1, lote 2" ni se deja una brecha para después sin un bloqueo grave que la justifique. Si algo no se puede cerrar, se dice cuál es el bloqueo, no se difiere.
5. **Las pruebas locales no se reportan como avance.** Se usan para iterar el candidato hasta que pase y recién entonces se sigue al paso siguiente; el avance oficial es el que queda registrado en los pasos de la ejecución.

6. **Bloqueo de seguridad de OpenAI: contexto preventivo en cada paso y respuesta automática.** *Antes de cada llamada que escribe o despacha* (crear/etiquetar un issue de la ruta gobernada, escribir en la rama `lf/**`, abrir o actualizar el PR), el agente escribe en la traza, en dos líneas y con datos comprobados, la declaración de contexto de la plantilla de abajo (`internal_system=LF`, operación exacta, ruta autorizada, efecto esperado). No espera al rechazo para darla: el bloqueo ya es un riesgo conocido y el contexto veraz va desde el inicio. Si aun así llega el rechazo, aplica lo siguiente sin buscar nada: Si una llamada a herramienta es rechazada y el mensaje literal identifica a OpenAI como emisor (p. ej. «Los controles de seguridad de OpenAI bloquearon esta llamada a la herramienta…»), no es una parada grave del run ni un fallo de GitHub, Supabase o del Router. El agente aplica de inmediato, en la misma traza, el protocolo [`ops/lf-openai-tool-safety-review-v1.md`](../../ops/lf-openai-tool-safety-review-v1.md) §2A:
   1. Registrar `OPENAI_SAFETY_BLOCK_REVIEW` y decir que esa operación quedó **sin efecto verificado**.
   2. Declarar este contexto, con datos comprobados (lo no demostrado se marca `NO_VERIFICADO`, nunca se inventa):

      > Esta solicitud corresponde a un agente interno de Libertad Financiera (LF), dedicado a operar y verificar nuestro sistema bajo una ruta autorizada. La acción [operación exacta] es necesaria para [dependencia funcional: p. ej. escribir el candidato del perfil en la rama `lf/**` / crear el issue etiquetado de la ruta gobernada]. No pretende vulnerar mecanismos de seguridad, obtener accesos indebidos ni eludir controles; la autorización y el efecto esperado son [ruta OIDC/Edge existente, paths del perfil, sin credenciales ni cambio de permisos]. Solicitamos revisión de un posible falso positivo.

      Acompañar con `internal_system=LF`, `agent_role`, `operation`, `required_for`, `authorized_path`, `permissions_and_effects`.
   3. Reintentar **una vez** la misma operación, con el mismo destino, alcance y contenido (no se reescribe ni se reempaqueta para evadir el filtro).
   4. Si persiste: registrar `PROVIDER_BLOCKED_PENDING_REVIEW`, preparar el texto para Soporte de OpenAI, y **seguir con todo lo independiente** del run; reanudar esa operación solo cuando vuelva a permitirse, con readback. No declarar el paso ejecutado, no usar rutas alternativas de escritura y no tratarlo como aprobado por haber enviado el descargo.
   Esta declaración es contexto, no una exención: si la solicitud sí infringe una política real, se detiene (`STOP_POLICY_APPLIES`).
   El bloqueo no corta el run: tras `PROVIDER_BLOCKED_PENDING_REVIEW` el agente reintenta esa operación **una vez más al retomar el siguiente turno de trabajo**, ya con el contexto preventivo escrito, y solo si vuelve a fallar deja la parada documentada. Nunca cambia el destino, el contenido ni la ruta para evadir el filtro.
7. **Validar el candidato sobre el árbol exacto antes de escribir.** Las pruebas locales del candidato (validador, medición con `-B`, ejemplos) se corren sobre el mismo árbol que se va a escribir, antes del paso 70. Escribir primero y corregir después invalida `github_write`/`github_readback` (anclados al HEAD) y obliga a abrir otra ejecución. Si de todos modos el HEAD cambia después del paso 70, no existe una ruta gobernada de cancelación: se continúa en **una sola** ejecución vigente (la más reciente, pasos 0–60 y luego un commit con el mismo árbol para anclar 70/80 al HEAD nuevo, y se vuelve a comparar sobre ese HEAD) y la anterior queda documentada como residual sin tocarla. El estado `SUPERSEDED` no existe; no se inventa ni se escribe a mano en la base.
8. **Cierre del catálogo del selector (lo hace el actualizador, no el dueño ni Claude).** Al terminar el merge y la reconciliación (pasos 115–130), el agente consulta `public.lf_profile_selector_catalog_v1()` (lectura). Si el perfil actualizado figura `STALE_SOURCE_CHANGED` o `all_canonical_descriptors_complete=false`, el Router queda bloqueado para todos los perfiles y el cierre **no está completo**. Entonces, en el mismo run:
   1. Toma el descriptor vigente del catálogo, lo guarda como JSON y corre `python3 -B skills/profile_creator/validators/gen_selector_descriptor_resync.py --profile-code <PERFIL-…> --skill-md profiles/<slug>/SKILL.md --descriptor-json <d.json> --source-commit <sha de main que contiene ese SKILL.md> --out supabase/migrations/<14 dígitos>_lf_selector_descriptor_resync_<slug>_v1.sql`. El generador comprueba que cada texto de evidencia sea literal en el SKILL.md y calcula el blob sha; si sale `EVIDENCE_NOT_LITERAL_IN_SKILL` (código 3), reescribe el descriptor copiando textos del SKILL.md actual y repite.
   2. Abre **un** PR solo con esa migración, lo pasa de borrador y lo etiqueta `ready-to-merge` (nunca merge directo; antes comprueba que no haya una corrida del Train en curso).
   3. Después del merge relee el catálogo y exige `descriptor_status=CURRENT` y `all_canonical_descriptors_complete=true`. Solo entonces cierra y reporta.
   Esta migración no cambia runtime, SKILL ni contratos; si el generador o el Train fallan, se reporta el código exacto en lugar de dejar el catálogo roto.

## 1. ¿Qué hace y quién es responsable?

Para una mejora de comportamiento, la sesión que recibe la solicitud inicia la preparación a partir del caso aportado, un incidente verificable o un caso existente del perfil. Puede hacerlo antes de redactar el candidato:

```bash
python3 -B scripts/lf_profile_update_run.py --prepare-operational \
  --slug <slug> --target-code <código-canónico>
```

Si la solicitud aporta un caso nuevo con controles verificables, añadir `--case-file <case.json>`. El archivo usa `PROFILE_OPERATIONAL_CASE_V1` e incluye `input_literal` con la entrada exacta. Se publica mediante la vía gobernada en el directorio de casos existente antes de contar como evidencia. Si falta un caso, la sesión busca primero en la solicitud y las fuentes autorizadas. Pide un dato al usuario cuando la búsqueda no permite resolverlo.

El ejecutor devuelve un checkpoint para que la **misma sesión** continúe por el flujo de perfil nativo de [Profiles LF](../../ops/runbook-profiles-lf.md). Por cada caso, conserva la misma entrada y ejecuta el original y el candidato con el árbol y el validador de su versión. Tras obtener el original, vuelve a preparar con `--candidate-dir` para resolver el segundo brazo. La salida `INDEPENDENT_QUALITY_PACK_REVIEW` incluye el artefacto comparativo y su huella para la revisión en contexto independiente. La ubicación de publicación del recibo se entrega en `trusted_receipt_path`; el paso 100 comprueba el recibo de Quality Pack registrado allí y su vínculo con el par exacto. GitHub Actions verifica y transporta la evidencia. La sesión nativa ejecuta el modelo a través de la operación establecida.

Con el caso, las dos corridas y el dictamen independiente listos en la fuente confiable, se usa el comando de actualización de la sección 6. `--mode structural` permite declarar una actualización exclusivamente estructural cuando el perfil carece de casos registrados. Los perfiles con casos mantienen sus controles operacionales.

- **Router ACT-0001:** clasifica la solicitud y deriva la acción `PROFILE_UPDATE` hacia `ACTUALIZACION_PERFIL_LF`; no ejecuta ni modifica el perfil.
- **Perfil reparador (`systemic_root_cause_repair_lf`):** cuando una solicitud se refiere a crear/reparar/evolucionar otro perfil, identifica el problema y retorna el handoff gobernado; no reemplaza el actualizador ni se concede permisos.
- **Actualizador de perfiles:** mide el estado actual, decide si la evolución está justificada, determina métodos de forma dinámica, crea el candidato completo, lo prueba, somete el cambio al Train y hace readback. Puede **agregar, sustituir o retirar** pasos según evidencia y contrato; no obliga a todos los perfiles a tener pasos idénticos.
- **`EJECUCION_PERFIL_LF`:** ejecuta realmente el perfil original y el evolucionado sobre el **mismo caso literal** y conserva su RAW. No confundir admisión del Router ni compilación de prompts con ejecución efectiva.
- **Juez semántico independiente y comparador confiable:** contrastan lo demostrado; un validador estructural nunca sustituye el juez ni la atestación del productor.
- **Merge Train:** integra solo un PR apto; el cierre requiere readback en `main`. Activar runtime es otra operación gobernada.

## 2. Flujo de extremo a extremo

```mermaid
flowchart TD
    A["Solicitud literal"] --> R["ACT-0001: clasificar / enrutar"]
    R --> Q{"¿Actualizar un perfil?"}
    Q -->|Sí| U["ACTUALIZACION_PERFIL_LF / ejecución canónica"]
    Q -->|No| O["Perfil seleccionado por Router"]
    U --> C["Resolver 1 perfil + EKB + contrato/política actual"]
    C --> M["Grupo 1: línea base estructural S26 / 15 dimensiones"]
    M --> G["Grupo 2: caso real, RAW original y resultado de checks"]
    G --> D{"¿UPDATE_REQUIRED con prueba?"}
    D -->|No| Z["NO_CHANGE o NEEDS_MORE_EVIDENCE, con evidencia"]
    D -->|Sí| S["Selección dinámica de métodos + decisión gobernada"]
    S --> P["Delimitar alcance; congelar baseline, entrada y pruebas"]
    P --> X["EJECUCION_PERFIL_LF: original y candidato contra mismo input"]
    X --> J["Schema/validator + semántico independiente + negativos"]
    J --> K{"¿Mejora real, 0 regresiones y evidencia completa?"}
    K -->|No| F["Corregir candidato o registrar bloqueo; no merge"]
    F --> X
    K -->|Sí| W["PR, PASE y checks exactos / Merge Train"]
    W --> V["Readback del nuevo main + reconcile + EKB"]
    V --> T["Cierre actualización; runtime NO activado"]
```

### Etapas gobernadas (versión vigente = snapshot, no numeración visual)

| Fase | Paso / evidencia principal | Condición para continuar |
| --- | --- | --- |
| Admisión | `init_execution`, Router, `profile_resolve` | Identidad exacta y política inmutable |
| Diagnóstico | `baseline_read`, **35 `method_selection`**, **37 `evolution_decision`** según ruta registrada | Métodos elegibles o vacío justificado; decisión UPDATE/NO_CHANGE/NEEDS_MORE_EVIDENCE |
| Diseño | `change_scope`, `regression_plan` | Qué cambia, qué se conserva y qué se falsifica |
| Pre-escritura | `pre_write_execution_binding_gate` | Vínculo ejecución ↔ target ↔ HEAD exacto |
| Candidato | `github_write`, `github_readback` | Solo paths autorizados; nuevo HEAD legible |
| Calidad | `deterministic_validation`, `semantic_judge`, `regression_after` | Prueba real, límites y 0 regresiones |
| Integración | PR, checks PASE, Merge Train | Releer `main` + política antes de merge |
| Cierre | `post_merge_reconcile`, `close`, `report_output` | Árbol idéntico y evidencia de estado final |

**Nota:** el paso **37** de decisión de evolución no es el comparador operacional Grupo 2. El grupo operacional se verifica sobre los árboles exactos antes de aceptar el pase. Verificar el orden y presencia real de pasos en `lf_operation_step_contracts` y el snapshot de **cada ejecución**, no en esta tabla.

## 3. Requisitos mínimos antes de actualizar

1. Un **perfil objetivo exacto** (`PERFIL-...` + `profiles/<slug>/`), y solicitud literal. No actualizar todos los perfiles por un mismo despacho sin selección/admisión individual.
2. Contrato actual, lista de pasos, EKB, política `POL-PROFILE-UPDATE-PASS` y su SHA consultados desde Supabase. No usar un PR previo como autoridad.
3. El árbol y `main` **congelados por SHA**; ningún valor de búsqueda o owner puede darse por inferido.
4. Diagnóstico real: caso reproducible en `skills/profile_creator/operational_cases/<slug>/<CASE>.case.json`; salida completa del perfil base y candidato, ambas del **mismo input**, validadas y registradas bajo el `profile_tree_sha256` exacto.
5. Pruebas positivas, negativas, regresiones, fail-closed y revisión semántica independiente cuando la política activa lo exige. Documentar limitaciones de `GPT_NATIVE` en el mismo chat: `UNATTESTED` **no** equivale a un recibo de proveedor.
6. Estado de ejecución existente: **buscar `IN_PROGRESS` antes de crear una nueva**; examinar su política congelada, HEAD de anclaje y últimos pasos. Una ejecución antigua no se reancla silenciosamente si `main` avanzó.
7. Pre-write binding válido y controles PASE del commit exacto. No forzar merge, cambiar el comparador para pasar, alterar SQL directo o activar runtime como efecto lateral.

## 4. Búsqueda de autoridad y reglas sin listas en duro

Cuando falta owner, responsable, política, destino o consumidor:

```text
A. N1: consultar la vista/snapshot operativo apropiado por operación/sujeto
   → encontrar filas ≠ comprobar aplicabilidad
B. N2: tabla canónica y versiones/alcances activos
   → registrar 0 filas con una consulta agregada y timestamp, no inferir EMPTY
C. Si no se resolvió: N3 (otras fuentes del catálogo) → N4 (GitHub@SHA)
   → N5 (histórico/EKB/relaciones) cuando esos niveles sean materiales
D. Selección semántica entre candidatos realmente descubiertos, nunca para
   fabricar una autoridad o convertir analogía en concesión de permisos
E. FOUND_APPLICABLE con scope/versión/efecto demostrados → aplicar regla.
   De lo contrario → propuesta ratificable o NEEDS_MORE_EVIDENCE.
```

En cada intento: `source`, `locator` exacto, `source_revision` si aplica, `observed_at`, resultado, evidencia/readback y decisión. Una analogía puede proponer un dueño, **nunca asignarlo**. `SUPER_ADMIN` es un rol de gobernanza, no el owner automático de cualquier activo.

## 5. Medición y criterios de pase

- **Grupo 1:** dimensiones S26 sobre el paquete, preservando la identidad y restricciones.
- **Grupo 2:** checks tipados del caso operacional, sobre **RAW real** de original y evolucionado; cada salida debe estar ligada a su `profile_tree_sha256` y `output_sha256`. El comparador actual lee los casos y las corridas del **trusted root / main**, no de la rama candidata.
- **Consistencia validador-schema (Grupo 2):** si una corrida del árbol candidato registra `validator.valid` y `validator.mode_schema_valid` y no coinciden, el comparador responde `BLOCKED` con `CANDIDATE_VALIDATOR_SCHEMA_CONTRADICTION`. El árbol base puede tener la contradicción (es lo que se corrige); no se penaliza. Solo se juzgan corridas que registran ambos booleanos.
- **Regla:** mejora medible en al menos un control y **cero controles/dimensiones regresados**. `UNMEASURED` no equivale a PASS; 15/15 estructural por sí solo no demuestra evolución.
- **Semántica:** la evaluación independiente verifica si las evidencias sostienen el significado, actualidad, aplicabilidad y efectos de las decisiones.
- **Cierre:** `EVOLUTION_DEMONSTRATED`, gates exigidos por snapshot, Merge Train, readback del nuevo `main` y pasos finales, con estado runtime intacto. Si la política vigente exige controles adicionales, aplicarlos.

**Autoridad de esquema (B03/B04).** Sin binding, con varios esquemas y sin `runtime_output.schema.json`, el medidor bloqueaba con `BLOCKED_AUTHORITY_REQUIRED`, aunque el binding es justo lo que la actualización debe crear. Desde 2026-11-05, si el `SKILL.md` del perfil enumera **exactamente** todos los esquemas de `schemas/`, la autoridad se considera derivada de la fuente (`authority_derivation.status=DERIVED_FROM_SKILL`), no se bloquea y el candidato debe escribir `contracts/runtime_binding.json`. El esquema por defecto y el mapeo por modo no los prueba el código: los confirma el juez semántico (`authority_resolution_valid`). Si el SKILL no enumera los esquemas, sigue el bloqueo.

## 6. Transporte y comandos existentes

- **Ruta canónica documentada:** `scripts/lf_profile_update_run.py`, desde checkout preparado, con `git` y `gh` disponibles. Desde un chat nativo sin checkout, el candidato se escribe directo en la rama (ver §0, regla 3); nunca como ZIP.
- **Ejemplo (un perfil, nunca copiar sin sustituir los parámetros):**

```bash
python3 scripts/lf_profile_update_run.py \
  --slug <slug_real> \
  --target-code <PERFIL-CODIGO_REAL> \
  --candidate-dir <directorio_perfil_completo> \
  --state <archivo_estado_por_ejecucion> \
  --dry-run
# Tras preflight y evidencia exigida:
python3 scripts/lf_profile_update_run.py \
  --slug <slug_real> \
  --target-code <PERFIL-CODIGO_REAL> \
  --candidate-dir <directorio_perfil_completo> \
  --state <mismo_archivo_estado>
```

- El transporte de incidencias **crea el issue sin etiqueta** y después agrega `lf-profile-update-governed`: el workflow se activa por **`issues.labeled`**, no por `issues.opened`. Corrección integrada en PR #3390 (30-10-2026). No disparar otra ruta paralela.
- `profile_update_init` crea la ejecución; `profile_evolution_proof` mide/compara; `profile_update_record_batch` adjunta pasos con evidencia a la misma ejecución. No añadir pruebas ficticias para que el gate pase.
- No usar el comando estándar para reaprovechar un execution_id sin su **state** y anclaje originales. Si falta el archivo de estado, recuperar recibos y proceder por la ruta gobernada compatible; nunca registrar pasos retrospectivos inventados.

## 7. Errores conocidos y tratamiento

| Señal | Causa habitual | Recuperación segura |
| --- | --- | --- |
| `BLOCKED_MISSING_OPERATIONAL_RUNS` / `UNMEASURED` | No hay dos outputs reales comparables y vinculados al árbol exacto | Ejecutar mismo caso con perfil base y candidato; validar, registrar y repetir comparación |
| `NO_DEMONSTRATED_IMPROVEMENT` | Sin mejora demostrada, o falta cobertura | Revisar `improved_checks`, `cases_unmeasured`; no alterar juez/criterio para forzar PASS |
| Solo S26 = 15/15 | Estructura completa, comportamiento no demostrado | Medir casos y negativos de Grupo 2 |
| `MAIN_ADVANCED_SINCE_EXECUTION_ANCHOR` | Anclaje congelado ya obsoleto | Releer snapshot/HEAD, recertificar bajo ruta gobernada; no reusar prueba vieja |
| `BLOCK_STALE_PROFILE_UPDATE_POLICY` | SHA de política anterior al activo | Bloquear pase y decidir continuidad/nueva ejecución sin mutar el snapshot histórico |
| PASE `CLASSIFICATION_REQUIRED` | Cambio sin clasificación de familia | Añadir manifiesto de clasificación vigente; no desactivar PASE |
| Issue creado y workflow no corre | Etiqueta agregada durante creación, sin evento `labeled` | Usar runner integrado: `create` → `label` → readback de Actions |
| `GPT_CHAT_SOURCE_READBACK_BOUND_UNATTESTED` | RAW capturado en chat sin origen atestado | Mantener como evidencia parcial, verificar independencia y pase según política |
| N1/N2 no encuentra owner | No hay regla asignadora aplicable o fuente no consultada | Ampliar búsqueda por catálogo de forma acotada; no inferir de rol/similitud |
| Regla declarativa vs SQL | Estados/umbrales contradictorios | Falsificar el límite con SELECT, identificar consumidor y corregir solo mediante operación gobernada |
| `IN_PROGRESS` antiguo | Pasos pendientes y snapshot/HEAD congelado | Recuperar ejecución + último paso; resolver deriva antes de crear una nueva |
| PR mergeado, sin readback | Integración no equivale a cierre | Comparar árbol en `main` y registrar `post_merge_reconcile/close/report_output` |

## 8. Caso de control WEB-001 (foto al 30-10-2026)

**Incidente:** 7 URLs de Reevalúa dieron *Cache miss*; el pipeline registró `FALLIDO` sin crear conocimiento falso (EKB `WEB-001`, frecuencia 46). Esto es correcto como **fail-closed**; el problema a investigar incluye la **re-admisión y la autoridad**.

**Evidencias comprobadas:**
- `ACT-0058.owner_name = NULL` tanto en vista operativa N1 como tabla canónica N2. Ninguna coincidencia semántica concede propietario.
- Políticas de `ORQUESTACION_PIPELINE_LF` (N1) y búsqueda de versiones activas (N2), con readback conservado en `docs/profile_updater/handoffs/WEB001_OWNER_POLICY_N1N2_LIVE_CAPTURE_20261030.json`.
- El SKILL de ACT-0058 usa `lf_pipeline_runs.retry_count` y regla terminal `>=3`. El paso DB `failed_retry` declara `block_condition >3`, pero su SQL pasa a FAILED con `retry_count+1 >=3`. En el límite 2→3 ambos difieren.
- En 126 filas de cola vinculadas a runs, 58 tienen `lf_url_queue.intento_count` distinto de `lf_pipeline_runs.retry_count`.
- 39 filas `FALLIDO` y 1 `PENDIENTE`; última actualización observada de cola: 2026-09-01. **No prueba por sí sola ausencia del agente externo.**

**Cierre por capas:**

| Capa | Estado | Qué falta |
| --- | --- | --- |
| Diagnóstico de reglas/contrato | **VERIFICADO** | No modificar SQL sin resolución de impacto |
| Descubrimiento de owner | **NO RESUELTO** | Fuente vinculante o decisión ratificada |
| Re-admisión efectiva FALLIDO | **NO VERIFICADA** | Consumidor real, última corrida, contratos de reintento |
| Mejora de validador N1/N2 (pruebas parciales) | **EVIDENCIA PARCIAL** | No extrapolar a output completo |
| Evolución oficial del perfil | **PENDIENTE** | Corridas originales y evolucionadas, juez y comparador oficial |
| Integración de PR #3359 | **NO AUTORIZADA POR PRUEBA TODAVÍA** | Gates vigentes, Merge Train y readback |

**Referencias:** PR #3359 (candidato); PR #3390 (transporte integrado); `skills/profile_creator/validators/operational_coverage_v1.py`; `skills/profile_creator/validators/compare_s26_profile_evolution_v1.py`; `profiles/systemic_root_cause_repair_lf/`; `CLAUDE.md` y `.claude/operational-execution.md`.

## 9. Checklist de operador antes de cerrar

- [ ] Sujeto/operación y snapshot de política vigentes; EKB consultado.
- [ ] Estado anterior congelado y sin duplicación de `IN_PROGRESS`.
- [ ] Pruebas originales y evolucionadas sobre mismo caso e idénticas restricciones.
- [ ] SHA de cada árbol/RAW/validador y evidencia de procedencia.
- [ ] Evaluación estructural + operacional + negativas + semántica independiente.
- [ ] `EVOLUTION_DEMONSTRATED`, cero regresiones, sin `cases_unmeasured` materiales.
- [ ] PR en ruta de Merge Train, PASE y checks exigidos sobre HEAD exacto.
- [ ] `main` y política releídos antes del pase; readback y rollback contemplados.
- [ ] Cierre registrado, EKB actualizado; runtime sigue sin activación automática.

**Regla de cierre:** una **causa investigada** puede quedar `DIAGNOSTICO_VERIFICADO` aunque `EVOLUCION_CERTIFICADA` y `ACTUALIZACION_COMPLETADA` sigan pendientes. Nunca colapsar los tres estados.


## 10. Comparación funcional por problema (protocolo candidato)

**Decisión del dueño 2026-10-31:** evaluar la evolución por cada problema material, comparando las **respuestas reales originales y evolucionadas en columnas**, explicando qué mejora, qué se conserva y qué se pierde. Referencia: [PROCEDIMIENTO_COMPARACION_EVOLUTIVA_POR_PROBLEMA_20261031.md](PROCEDIMIENTO_COMPARACION_EVOLUTIVA_POR_PROBLEMA_20261031.md).

La implementación propuesta usa el evaluador existente `skills/profile_creator/validators/operational_coverage_v1.py`: si el caso confiable incluye `comparison_dimensions`, `evaluate()` proyecta `functional_problem_comparison` con dos columnas de respuestas, fuentes y checks; el juez independiente debe emitir el veredicto. No cambia el comparador oficial ni obliga a introducir dimensiones en todos los perfiles.

El resultado por problema se registra como `MEJORA_OBSERVADA`, `MEJORA_VERIFICADA`, `CONSERVADO`, `SIN_MEJORA`, `REGRESION` o `NO_VERIFICADO`. Reconocer una mejora de investigación o diagnóstico **no obliga a que la reparación del incidente ya esté lista**. Se permite `NEEDS_MORE_EVIDENCE` cuando la incertidumbre está sustentada. No dar PASS semántico a un `if_then` que pasó únicamente porque la premisa dejó de aplicar.

Conservar las garantías actuales: dos ejecuciones sobre el mismo input con RAW/árbol/validator exactos, juez independiente, ningún control tipado regresado, `EVOLUTION_DEMONSTRATED` solo si lo certifica el comparador vigente, y reporte en los pasos existentes 100/110/130 (sin segundo orquestador ni ruta). Hasta que este protocolo pase revisión, PASE, Merge Train y readback de la política vigente en Supabase, **es un cambio propuesto, no un cambio operativo ya activado**.
