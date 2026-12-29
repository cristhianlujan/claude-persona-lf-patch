# Pedir una skill dentro de una corrida · ficha corta
<!-- indice: {"tarea":"Pedir una skill en una corrida existente","seccion":"camino-normal","envio":"Issue con lf-profile-resume-governed"} -->
<!-- indice: {"tarea":"Corregir una invocación de skill rechazada","seccion":"errores","envio":"Issue con lf-profile-resume-governed","codigos":["PROFILE_SKILL_INVOKE_SCHEMA_INVALID","PROFILE_SKILL_INVOKE_REQUEST_INVALID","PROFILE_SKILL_INVOKE_SEMANTIC_INVALID","SKILL_PARENT_RUN_NOT_ACTIVE","SKILL_NOT_SELECTED_BY_DB_POLICY","SKILL_SEMANTIC_DECISION_PENDING","SKILL_APPLICABILITY_NOT_ATTESTED","SKILL_BUSINESS_POLICY_NOT_AUTHORIZED","SKILL_NATIVE_RESULT_REQUIRED"]} -->

Versión 1 · 29/12/2026. Consume una skill elegible del perfil activo, sin otro RUN ni permiso de escritura. Para iniciar el padre: [correr un perfil](correr_un_perfil.md#camino-normal-3-issues-y-3-lecturas).

## Camino normal

| # | Qué haces | Salida correcta |
|---|---|---|
| 1 | Lee el padre exacto y su contrato/selección de skills (paso 40) | Ejecución `IN_PROGRESS`, contexto y candidatos elegibles |
| 2 | Identifica la skill por código y contrato de entrada; resuelve aplicabilidad y selección semántica si se exige | Selección autorizada por política, descriptor vigente y evidencia de necesidad |
| 3 | Abre Issue con solo JSON y después añade `lf-profile-resume-governed` | Workflow que invoca la skill vía OIDC del padre |
| 4 | Lee el recibo de la skill y el registro de invocación | HTTP 200, `SKILL_INVOKED`; `result.status=COMPLETED` si se consumió correctamente |
| 5 | Si devuelve `child_execution_id`, continúa esa hija por su contrato y verifica su cierre | Recibo terminal de la hija, no solo de la invocación |
| 6 | Usa el resultado y su referencia en el perfil; continúa el mismo padre | Siguiente paso exigible; al final, padre `COMPLETED` y recibo terminal |

Fuentes: [parser y transporte](../../../scripts/lf_profile_native_resume.py), [política R09](../../../supabase/migrations/20261227150000_lf_r09_reference_consumption_v1.sql). Ver [selector](selector_skills_s.md#api), [skill obligatoria](carril_harness.md#195-hecho-calculado-por-el-servidor-skill-obligatoria) y [operación hija abierta](carril_harness.md#196-hecho-calculado-por-el-servidor-operación-hija-abierta).

## Ejemplo de entrada

Caso #8087: Reparador consumió `TARGETED_EVIDENCE_ACQUISITION` por referencia. Plantilla con marcadores, no lista para enviar:

```json
{"schema_version":"LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1",
 "execution_id":"<id del padre>","skill_code":"TARGETED_EVIDENCE_ACQUISITION",
 "input":{"execution_id":"<mismo id>","request":{
   "consumer_ref":"<perfil>","unresolved_reasons":["<faltante>"],
   "candidates":[{"candidate_ref":"<candidato>","source_ref":"<fuente>",
     "covers_reasons":["<faltante>"],"available":true,"material":true,
     "acquisition_cost_rank":1}]}},
 "skill_semantic_decision":{
   "selected_skill_codes":["TARGETED_EVIDENCE_ACQUISITION"],
   "reason":"<necesidad acreditada>","evidence_refs":["<fuente de selección>"],
   "review_mode":"CURRENT_CONTEXT_REVIEW",
   "descriptor_revisions":{"TARGETED_EVIDENCE_ACQUISITION":"<revisión vigente>"}}}
```

Cada skill tiene su contrato. El sobre exige `schema_version`, `execution_id`, `skill_code`, `input`; `skill_semantic_decision` es opcional según la selección requerida. Para escrituras autorizadas, la entrada de `PROFILE_UPDATE_APPLY` abre una hija: [ejemplo #8290](actualizar_un_perfil.md#ejemplo-de-entrada).

## Ejemplo de salida

Extracto del recibo #8087 (run 52128525412), con las referencias sustituidas:

```json
{"phase":"PROFILE_SKILL_INVOKE","http_status":200,
 "outcome":"SKILL_INVOKED","execution_id":"<padre>",
 "skill_code":"TARGETED_EVIDENCE_ACQUISITION",
 "result":{"status":"COMPLETED","skill_run_id":"<run>",
           "evidence_ref":"<recibo>"}}
```

Readback de solo lectura (caso #8087: invocación COMPLETED, sin hija; #8290: hija abierta y cierre por lotes):

```sql
select skill_code,status,blocking_code,skill_run_id,
       child_execution_id,evidence_ref,created_at
from public.lf_skill_invocation_v1
where parent_execution_id='<padre>' and skill_code='<código>'
order by created_at desc;
```

Vincula recibo reciente al mismo padre; no reutilices uno viejo. Lee `output` si lo necesitas. El estado del padre se verifica con [la lectura del perfil](correr_un_perfil.md#lectura-del-estado).

## Errores

| Código | Qué haces |
|---|---|
| `PROFILE_SKILL_INVOKE_SCHEMA_INVALID` | Corrige las claves del sobre, sin texto alrededor |
| `PROFILE_SKILL_INVOKE_REQUEST_INVALID` | Usa id del padre Gate2, código de skill válido y objeto input |
| `PROFILE_SKILL_INVOKE_SEMANTIC_INVALID` | Usa objeto de decisión válido y acotado |
| `SKILL_PARENT_RUN_NOT_ACTIVE` | Lee el padre; no invoques sobre una corrida cerrada |
| `SKILL_NOT_SELECTED_BY_DB_POLICY` | Revisa selección/política y aplicabilidad; no agregues código a mano para saltarla |
| `SKILL_BUSINESS_POLICY_NOT_AUTHORIZED` | La política no autoriza esa skill para el negocio del padre (#6530); revisa negocio y perfil, no reenvíes igual |
| `SKILL_NATIVE_RESULT_REQUIRED` | Falta el resultado en `input`. En las skills de revisión, corre primero la revisión y envía `request`, `result` y `runtime` como objetos (ejemplos #7090 y #7091). En la del Analista, envía el resumen en `entrega` |
| `SKILL_SEMANTIC_DECISION_PENDING` | Aporta la decisión exigida con referencias verificables |
| `SKILL_APPLICABILITY_NOT_ATTESTED` | Completa evidencia de aplicabilidad del input |
| `TESTING_OBLIGATIONS_REQUIRED_SKILL_MISSING` | [Reclama la obligación y corre la skill](carril_harness.md#195-hecho-calculado-por-el-servidor-skill-obligatoria) |
| Issue cancelado o resultado ambiguo | Lee primero la invocación y el padre; reenvía solo si no se registró y sigue elegible |

Fuentes: parser, política y [errores del perfil](correr_un_perfil.md#errores-ya-vistos).

## Límites

Input serializado hasta 50 000 caracteres, decisión hasta 12 000, según el parser. Repo e Issues públicos: no publiques datos privados ni material de negocio. Una skill de lectura no habilita una escritura; `SKILL_INVOKED` no certifica el cierre del padre ni el de una hija.
