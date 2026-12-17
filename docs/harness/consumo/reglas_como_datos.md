# Reglas como datos — contrato de consumo

**Estado:** documentación de consumo v1 · 2026-12-16 (Lima) · base auditada `d78d9082883555c51c44317c139e03ec2ae29f91` · bloque N/D, T04.  
**Control de auditoría 9 (mandato del dueño):** cada PR posterior que cambie una pieza de este contrato debe actualizar este documento en el mismo PR, con estado publicado/candidato, firmas, esquemas, procedimiento, errores, recibos, compatibilidad y readback. Sin documentación estructurada actualizada no se aprueba la pieza. Esta guía no instala controles ni concede autoridad.

| Pieza | Estado al corte |
|---|---|
| [#6031](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6031) P1 | PUBLICADA. Migración 20261216230000: efectos ESPERAR/CORREGIR, catálogo de errores con acción, nodos PEP. |
| [#6032](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6032) P1b | PUBLICADA. Migración 20261216232000: control de código de resultado, contradicción y reporte íntegro. |
| [#6033](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6033) P2 | PUBLICADA. Migración 20261216234500: administración por Issue/OIDC, G05 y auditoría. Instalación no equivale a acreditación live de cada operación. |
| [#6037](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6037) P2b | **PENDIENTE DE PUBLICACIÓN**, candidato `f5269857d2ff4676bb68aa6682053c9fe41ee0f1`, migración 20261217004500. Observación CI, catálogo y tres payloads; instalarlos no publica las reglas. |
| [#6041](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6041) P2a | **PENDIENTE DE PUBLICACIÓN**, candidato `e0db8c70e21596f1e7c63b83e3125cf37a7780ed`, migración 20261217014500. Operación juzgar; después de #6037, sincronizar y probar preservación completa de G05. |
| P3 | DISEÑO ACEPTADO, no construido ni activo. Corte solo al drenar ejecuciones, CLAIM y leases de revisión anterior. |

## 1. Para quién es

| Consumidor | Responsabilidad y alcance |
|---|---|
| D06 — PEP admisión/enforcement | `MODULO.D06`, hijo de `ETAPA.ADMISION`: decide continuidad según paquete y evidencia; P3 pendiente. |
| D07 — PEP corrección | `MODULO.D07`, hijo de `ETAPA.CORRECCION`: atiende causas, acciones y reevaluación autorizadas; no decide publicación normativa. |
| PASE — PEP validación | `MODULO.PASE`, hijo de `ETAPA.VALIDACION`: emite validación determinista y juicio final de CI; comparte la herramienta de validación. |
| Creator — PEP construcción | `MODULO.CREATOR`, hijo de `ETAPA.CONSTRUCCION`: consume las obligaciones aplicables al alcance y contrato de construcción, sin codificar reglas de negocio en el runtime. |
| PEP futuro | Declara su nodo y contrato; recupera paquete y hechos con pines; aplica efectos solo con autoridad propia. |
| Administrador de reglas: agente, revisor, dueño | Propone, solicita juicio independiente, promueve y depreca por ruta gobernada; dueño autoriza. El revisor abre Issues por `gh api` desde la cuenta del dueño ya autorizada. |

Los nodos publicados no prueban que todos estos PEP ya consuman el paquete de manera efectiva. Cada integración necesita calificación y readback propios.

## 2. Qué resuelve

Una sola fuente normativa versionada en `plataforma.nucleo_*`, con alcance, condiciones, parámetros, efectos y acciones como datos.  
El PEP recupera y aplica obligaciones por nodo y ocurrencia, sin duplicar decisiones ni validadores por operación.  
El administrador evoluciona reglas por puertas gobernadas, con sombra, juicio independiente, pines y auditoría histórica.

## 3. Cómo se consume

### Administración: ruta pública publicada por #6033

`public.lf_nucleo_rule_governed_v1(p_request jsonb, p_request_preimage text, p_request_sha256 text, p_oidc_token text) → jsonb` es un RPC SECURITY DEFINER de acceso restringido a service_role, **no** un RPC invocable por usuarios anon/authenticated. El agente consume el carrier Issue → evento issues:labeled → job native-profile-resume del workflow [lf-edge-deploy-credential-readback.yml](../../../.github/workflows/lf-edge-deploy-credential-readback.yml) → [lf_profile_native_resume.py](../../../scripts/lf_profile_native_resume.py) → Edge lf-profiles-governance-caller-v1 → RPC. Sin nuevo workflow. El Edge forma la preimagen canónica y hash; el workflow emite OIDC RS256 con audiencia del caller, repositorio, main, workflow, entorno lf-edge-deploy, actor dueño, run/intento y vigencia verificados. No enviar secretos o JWT en el Issue.

**G05 de entrada:** `LF_NUCLEO_RULE_REQUEST_V1`, exactamente seis claves: schema_version, op, regla, expected_version, expected_hash, payload. Regla usa identificador del Núcleo admitido por el esquema (sin puntos para estas propuestas), versión entero 0 o positiva; hash null solo para versión 0, SHA-256 hexadecimal de 64 caracteres para revisión existente. Payload objeto, código coincidente; preimagen máximo 65536 bytes y cuerpo del Issue máximo 60000 caracteres. No adjuntar autoridad OIDC declarada por el cliente.

| op / disponibilidad | Entrada payload (más envelope y pin) | Salida esperada y puerta interna |
|---|---|---|
| proponer — PUBLICADA | Ficha completa: codigo, clave, tipo NUEVA/REVISION según contrato vigente, familia, naturaleza, clase, alcance, modo, titulo, descripcion, condicion, efecto, autoridad, dueno, impacto, origen, pruebas, plazo_dias y referencias aplicables. Para CONDUCTA BLOQUEAR/ESPERAR/CORREGIR, codigo_resultado registrado con acción; para juicio futuro declarar origen.proponente canónico. | `nucleo_regla_proponer_v1(payload,true)`; CANDIDATA, versión/hash; RECHAZADA con controles y validation_report. No publica. |
| juzgar — **PENDIENTE DE PUBLICACIÓN #6041** | Candidata exacta; regla, hash_evaluado (hash paquete), juez canónico, modo INDEPENDIENTE, revisor_es_productor=false, llamadas_modelo entero >=1, evidencia_ref real, veredicto PASS/DEVOLVER, puntajes por criterio. | `nucleo_juicio_registrar_v1(payload)`; JUICIO_REGISTRADO con juicio_id, versión y dimensiones; rechaza proponente ausente/no canónico, juez igual al proponente o hash distinto. Registrar DEVOLVER no equivale a aprobar. |
| promover — PUBLICADA | Versión candidata y hash del paquete; payload {} o decision null; solo para evaluación MANUAL, decision objeto {autoridad,decision:APROBAR o RECHAZAR,motivo} auténtico. | `nucleo_regla_promover_v1`; PROMOVIDA_AUTO/MANUAL, PENDIENTE_DECISION, BLOQUEADA, DEVUELTA o RECHAZADA_POR_DUENO. Requiere juicio registrado sobre el paquete vigente. |
| deprecar — PUBLICADA | Versión publicada abierta, hash paquete, payload {autoridad,motivo}; autoridad vigente y motivo >=10 caracteres. | `nucleo_regla_deprecar_v1`; DEPRECADA, versión/hash y vigente_hasta. La puerta interna exige hash de versión, distinto del paquete: verificar la traducción del wrapper antes de usar (ver límite abajo). |

**G05 de salida:** `nucleo-rule-governed-receipt/v1`, campos evidence_schema_version, identity (repository, workflow_ref, workflow_sha, run_id, run_attempt, actor_id), op, regla, version, package_sha256, version_sha256, request_sha256, disposition, receipt_sha256. Validación de hash, identidad, operación y esquema antes del registro atómico. Respuesta inicial {outcome:OK, receipt, result, replayed:false}; repetición del mismo run/intento y solicitud devuelve mismo recibo con replayed:true, sin repetir efecto; pin obsoleto, autoridad inválida o replay distinto devuelven BLOCKED con código/acción o validation_report. Un HTTP 200/CI verde puede tener disposition RECHAZADA: consumir el resultado, no solo transporte. `lf-validation-report/v1` de #6032 devuelve verdict, domains, failures (domain/code/action/detail), failure_count y domains_not_run; no se declara un esquema G05 adicional para ese reporte.

### Paquete por nodo — interfaces internas publicadas del Núcleo

No son RPC públicos para usuarios. Consumir exclusivamente por el binding gobernado del PEP; no conceder EXECUTE ni invocar desde un cliente sin permiso. El paquete y su cálculo ya existen, pero P3 y el binding específico de CI aún no.

| Función `plataforma.` | Entrada | Salida y uso |
|---|---|---|
| nucleo_reglas_efectivas_v1 | p_nodo text, p_fecha timestamptz (default now()) | Filas regla, clave, version, nodo_origen, modo, distancia, conflicto. Ancestros; HEREDA, FIJA, SOLO_AQUI; detectar MISMO_NIVEL. Es selección espacial, no juicio de exigibilidad. |
| nucleo_contexto_consumo_v1 | p_stage jsonb (LF_OPERATION_STAGE_CONTEXT_V1 PRESENT/CURRENT, contrato de paso/evento fijados), p_effect_scope text | CONTEXT_MAPPED con context, referencias y pines; UNDETERMINED si falta contexto. No atesta autoridad. |
| nucleo_consumo_paquete_v1 | p_nodo text, p_fecha timestamptz, p_contexto jsonb auténtico | COMPOSED, manifest `NUCLEO_PACKAGE_MANIFEST_V1`, digest; INVALID_REQUEST/UNDETERMINED si faltan referencias. Manifest: domain, node_ref, at_utc, context, rules[{rule_code,revision,digest,applicability,disposition,parameter_refs}]. |
| nucleo_consumo_paquete_releer_v1 | p_manifest jsonb, p_expected_digest text | REPLAYABLE_REFERENCES, digest y rule_count o UNDETERMINED. Solo recuperación histórica, no autoriza pin ni efecto. |
| nucleo_consumo_decision_calcular_v1 | p_nodo, p_fecha, p_contexto; p_ocurrencia jsonb y p_observaciones jsonb array | `NUCLEO_DECISION_CALCULATION_V1`: status VIOLATION / CALCULATED_COMPLIANT / UNDETERMINED, occurrence, package_digest, manifest, groups, contadores, observations_digest, calculation_digest. Calcula, no aplica. |

Contexto incluye operation_code, operation_revision_sha256, lifecycle_stage, event_contract_ref, effect_scope, event_contract_sha256/version, domain y acción cuando corresponda. Ocurrencia exige request_sha256, execution_id, event_id, authority_receipt_ref y coincidencia de effect_scope, operation_revision_sha256 y event_contract_ref. Cada observación vincula rule_code, revision, digest, condition_path, occurrence, facts y evidence_refs por hecho. Exige exactamente una observación por grupo aplicable, hechos tipados no nulos y referencias no vacías, sin extras. La disposición NOT_DUE se omite; si no hay grupos exigibles o falta evidencia válida no declarar PASS. Los esquemas manifest/calculation son contratos internos de salida, **no** presentarlos como esquemas G05 registrados. La forma de las evidencias que aporte el PEP se valida primero contra el registro G05 vigente. Fijar fecha, identidad, digest y parámetros; para PINNED releer el manifest exacto, no sustituirlo por el CURRENT.

### Observación CI — **PENDIENTE DE PUBLICACIÓN #6037**

G05 `ci-run-observation/v1`, requerido por CALLER_EVIDENCE: objeto sin campos adicionales, con:

| Campo | Tipo/restricción |
|---|---|
| evidence_schema_version | string exacto ci-run-observation/v1 |
| repository, pr, head_sha | owner/repo string; entero positivo; SHA 40 hex minúscula |
| run_id, run_attempt, workflow_ref, check_name | run_id string entero positivo; intento entero positivo; referencias no vacías |
| status | queued, in_progress, waiting, pending, requested, completed |
| conclusion | null para no terminal; para completed: success, failure, cancelled, timed_out, action_required, neutral, skipped, stale, startup_failure |
| created_at, observed_at | timestamps válidos, observed_at >= created_at |
| validation_report | null o informe original íntegro de completed/failure, verdict FAIL, failures array con domain/code y acción no vacía si presente, failure_count exacto, domains_not_run opcional; al menos un fallo o dominio no ejecutado |

`private.lf_ci_run_observation_facts_v1(p_observation jsonb,p_expected_subject jsonb) → jsonb` (service_role restringido) compara repositorio, PR, HEAD, run, intento, workflow y check con sujeto recuperado **independientemente** del contexto. Devuelve source_kind CALLER_EVIDENCE, reason, facts {ci_observation_state,ci_run_age_seconds}, validation_report y flags fact_authority_verified/effect_authority false. No lee GitHub. Estados NONTERMINAL, TERMINAL_PASS, PASE_REJECTED (solo PASE/failure con informe) o UNDETERMINED; evidencia obsoleta o incompleta no autoriza. Edad en segundos, null si indeterminada. G05 verifica estructura y consistencia, no autenticidad ni completitud frente a fuente. El PEP debe recuperar referencia exacta de run/log, verificar origen y conservar informe completo.

Reglas propuestas: ENF_CI_PENDING → ESPERAR si UNDETERMINED o NONTERMINAL bajo umbral; ENF_CI_STALLED → CORREGIR si NONTERMINAL >= umbral; ENF_CI_REJECTED → CORREGIR si PASE_REJECTED. `NUCLEO.CI_STALL_AFTER_SECONDS` inicial 1800, por dato versionado. Alcance ETAPA.ADMISION + HEREDA, puerta de errores MODULO.D06. No son reglas instaladas. Sus fichas actuales no contienen aplicabilidad ligada; el paquete devuelve APPLICABILITY_NOT_BOUND cuando corresponda. La edad null tampoco satisface grupos de hechos no nulos. P3 debe resolver binding y espera segura, no confundir prueba de proyección con consumo efectivo.

## 4. Procedimiento paso a paso (agente, sin copiar datos ni pasos manuales de infraestructura)

**Precondición común.** Autorización de publicación del dueño registrada. El revisor ejecuta `gh api` desde la cuenta del dueño, con actor_id=repository_owner_id (259964988); no bot ni credencial alternativa. Reconciliar Train, despliegue, contratos y pines; bloquear si falta evidencia. Para el ejemplo ENF_CI_PENDING, esperar #6037 publicado y después #6041 publicado con ambas extensiones G05 preservadas. El juicio es actividad independiente real, no un PASS autogenerado.

1. **Proponer.** Recuperar la ficha completa y pruebas desde el merge SHA inmutable. Verificar catálogo, clase/nodo, autoridad, condiciones, hechos y parámetros, código/acción, casos positivos/negativos y conflictos. Ejecutar G05 y puerta; para NUEVA expected_version=0 y expected_hash=null, para REVISION recuperar los pines actuales. Enviar un Issue por regla. Exigir disposition CANDIDATA, versión positiva y hashes reales, registrar receipt y readback. Si falla, corregir todos los FAIL antes de reemitir.
2. **Juzgar.** Con la versión/hash del paquete registrado, el revisor independiente evalúa la rúbrica activa y el material exacto; genera payload real con identidad y referencia de evidencia. Enviar Issue op=juzgar tras disponibilidad de #6041. Exigir JUICIO_REGISTRADO y juicio persistido sobre la versión/hash. Si DEVOLVER, preparar revisión y repetir ciclo; no promover. No existe todavía ruta Issue/OIDC de juzgar en #6033.
3. **Promover a sombra.** Con juicio vigente y PASS sobre el hash, enviar op=promover con payload {}. Si PENDIENTE_DECISION, recuperar decisión auténtica MANUAL del dueño y reemitir con pin actual; si BLOQUEADA/DEVUELTA/RECHAZADA, mantener candidata. No inventar una decisión. Para impacto REVISAR y plazo_dias=14, el Núcleo fija publicada_desde=now(), exigible_desde=publicada_desde + interval '14 days'. Verificar publicación, fechas y recibo persistido. Impacto NINGUNO usa plazo 0; si plazo no explícito se usa NUCLEO.PLAZO_IMPLEMENTACION_DIAS. No forzar sombra alterando fechas.
4. **Exigible.** No abrir Issue ni ejecutar UPDATE para vencer sombra: la selección por fecha cambia automáticamente en exigible_desde; nueva regla NOT_DUE antes; una sucesora puede conservar predecesora exigible por cadena exacta. Releer paquete en fecha autorizada, comprobar exigibilidad, binding y evidencia. Mantener pines de corridas en curso. P3 aplicará solo tras barrera de admisión y ausencia de ejecuciones, CLAIM y leases de la revisión anterior; plazo vencido por sí solo no habilita P3. Para extender sombra, revisión nueva.
5. **Deprecar.** Reconciliar dependientes vigentes, candidata pendiente, autorización, alcance y hashes. Enviar op=deprecar con motivo concreto solo si la ruta está acreditada para esa versión. Exigir DEPRECADA, vigente_hasta cerrado, fila en nucleo_deprecaciones y recibo G05. **Bloqueo técnico a verificar antes de automatizar:** wrapper #6033 pasa package0 como tercer argumento de nucleo_regla_deprecar_v1, cuya firma/implementación exige hash de versión; los dos hashes pueden diferir. No modificar pines ni invocar puerta directamente; corregir/acreditar traducción en PR autorizado antes del envío cuando no coincidan.
6. **Retirar.** La identidad DEPRECADA sale de selección CURRENT y conserva historial; comprobar ausencia de selección, referencias y consumidores activos, mantener recuperación PINNED. RETIRADA existe en catálogo de estados, pero no se encontró puerta de retiro de regla ni op=retirar en wrapper/G05; **pendiente de ruta gobernada**, no inventar automatización ni borrar registros. El agente detiene esta transición con diagnóstico y evidencia hasta homologación de ruta. No equivale deprecar a RETIRADA.

### Ejemplo real: ENF_CI_PENDING (payload candidato, no ejecución)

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
# juicio.json lo produce el revisor independiente sobre el paquete real,
# no este ejemplo. Debe contener la rúbrica y evidencia auténticas.
jq -e --arg hash "$package_sha256" '.regla=="ENF_CI_PENDING" and .hash_evaluado==$hash and .juez=="CLAUDE" and .modo=="INDEPENDIENTE" and .revisor_es_productor==false' juicio.json >/dev/null
jq -n --argjson v "$version" --arg h "$package_sha256" --slurpfile j juicio.json '{schema_version:"LF_NUCLEO_RULE_REQUEST_V1",op:"juzgar",regla:"ENF_CI_PENDING",expected_version:$v,expected_hash:$h,payload:$j[0]}' > juzgar.json
# Después de readback JUICIO_REGISTRADO + PASS vigente:
jq -n --argjson v "$version" --arg h "$package_sha256" '{schema_version:"LF_NUCLEO_RULE_REQUEST_V1",op:"promover",regla:"ENF_CI_PENDING",expected_version:$v,expected_hash:$h,payload:{}}' > promover.json
# Deprecación solo tras verificar traducción de hash, dependencias y autoridad.
# autoridad/motivo provienen de decisión autorizada y pin publicado actual.
jq -n --argjson v "$version" --arg h "$package_sha256" --arg a "$autoridad" --arg m "$motivo" '{schema_version:"LF_NUCLEO_RULE_REQUEST_V1",op:"deprecar",regla:"ENF_CI_PENDING",expected_version:$v,expected_hash:$h,payload:{autoridad:$a,motivo:$m}}' > deprecar.json
```

El procedimiento completo de #6037 está en su [README candidato](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/f5269857d2ff4676bb68aa6682053c9fe41ee0f1/sandbox/lf_contract_gate_test/nucleo_ci/r_p2b/README.md) y el contrato de juicio de #6041 en [r_p2a](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/e0db8c70e21596f1e7c63b83e3125cf37a7780ed/sandbox/lf_contract_gate_test/nucleo_ci/r_p2a/README.md). Esta guía manda la reconciliación actual: origen.proponente ya está en los tres payloads; no reescribirlos.

## 5. Errores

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
| NUCLEO_JUICIO_NO_INDEPENDIENTE (#6041) | Juez declarado coincide con proponente de la versión | Solicitar juicio independiente de otro revisor sobre el mismo hash de paquete; no reutilizar el juicio propio. |

**Códigos de transporte publicados por #6033, no presentarlos como filas de nucleo_errores:** NUCLEO_REQUEST_SCHEMA_INVALID/OP_INVALID/RULE_INVALID/VERSION_INVALID/PAYLOAD_INVALID/HASH_INVALID (prefijo NUCLEO_REQUEST_ para cada uno): corregir esquema y reenviar por Edge; NUCLEO_OIDC_SIGNATURE_INVALID/SCOPE_INVALID/IDENTITY_INVALID/OWNER_REQUIRED/CLOCK_INVALID (prefijo NUCLEO_OIDC_): recuperar workflow/actor/token autorizados; NUCLEO_GOVERNED_ADMISSION_FAILED: atender todos los failures; NUCLEO_REQUEST_PIN_STALE: releer versión y hash; NUCLEO_OIDC_RUN_REPLAY_MISMATCH: reconciliar y usar Issue/run nuevos si otra solicitud; NUCLEO_DOOR_REJECTED: revisar puerta y contrato; NUCLEO_RECEIPT_INVALID: operación revertida, reconciliar G05. Parser/Edge pueden rechazar antes del RPC: conservar reporte y acción que realmente devuelvan, no inventar evento de base. UNDETERMINED y razones de paquete (p. ej. APPLICABILITY_NOT_BOUND, OCCURRENCE_BINDING_INVALID, PARAMETER_REFERENCE_MISSING) son disposiciones del cálculo, no códigos de catálogo nuevos.

## 6. Ciclo de vida y auditoría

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

## 7. Límites y qué NO hace

- Núcleo es PDP, PEP aplica; los flags de cálculo no confieren autoridad de efecto, de contexto ni de hechos. No se publica por escribir documentación, obtener CI verde o registrar candidatura. D06/D07 y sus corridas actuales no se modifican por este PR.
- #6031 amplía vocabulario de CONDUCTA (mantiene BLOQUEAR, RECHAZAR, AVISAR, EXIGIR, PERMITIR, OCULTAR, MOSTRAR y agrega ESPERAR/CORREGIR); DEFINICION conserva CALCULAR, CLASIFICAR, DEFINIR, FORMATEAR. #6032 detecta incompatibilidad PERMITIR vs BLOQUEAR/ESPERAR/CORREGIR en mismo nodo, incluso distinta clave/familia. Solver determinista limitado a gramática acreditada; fuera de ella UNDETERMINED bloqueante, no prueba SAT aritmético general. TRANSVERSAL solo GLOBAL/AMBITO; HEREDA no amplía automáticamente a GLOBAL.
- #6033 no ofrece juzgar ni retirar; #6041 pendiente. OIDC acredita dueño y workflow, no identidad criptográfica del modelo. Independencia declarada y control de proponente/juez son distintos de atestación del LLM.
- G05 comprueba forma; no consulta GitHub, no autentica por sí mismo CALLER_EVIDENCE ni certifica que informe copiado sea completo. No inventar hechos, validaciones, hashes, juicios, recibos, fechas ni autorizaciones.
- No ejecutar DDL/DML de migración por SQL Editor, psql o MCP; instalación por Train. Operaciones por Issue/OIDC autorizado, lectura por permisos vigentes. No conceder EXECUTE alternativo, no borrar historial ni usar costoso fallback. No simular retiro o resolver divergencia de hash cambiando los datos originales.
- La ausencia de grupo exigible, regla UNBOUND o evidencia inválida no significa PASS. Las tres candidatas de CI aún requieren binding P3. ESPERAR preserva continuidad/checkpoint; CORREGIR llama reparación autorizada y revalida, no cierra el turno. PASE mantiene juicio final. No se presume P3 operativo.

## 8. Cómo agregar un PEP nuevo que consuma el paquete

1. Declarar nodo MODULO.* bajo AMBITO apropiado en nucleo_nodos por ruta constructiva autorizada; comprobar jerarquía, identidad estable, alcance y herencia. Si código de error nuevo, familia activa (o NUCLEO_ histórico), puerta MODULO.* registrada, significado y acción >=10 caracteres. No alterar árbol o catálogo con escritura directa.
2. Definir contrato de evento/paso, ocurrencia, effect_scope, productor/ref de cada hecho, esquema G05 y límites de autoridad. Registrar hechos/unidades, vocabulario de familia y parámetros en catálogos vigentes; seleccionar regla por alcance, no literal de operación. Proponer reglas y aplicabilidad por ruta del apartado 4.
3. Integrar por interfaz común: contexto → paquete CURRENT por nodo/fecha → pin → observaciones verificadas → cálculo → aplicación del PEP. En reanudación recuperar los pines existentes; no recalcular con revisión distinta. Guardar evidencia en registro/recibo vigente, no crear tabla paralela.
4. Validar determinísticamente G05 y todos los dominios aplicables con `validation_report` compartido (misma fuente que PASE); no saltar validadores ni repetirlos cognitivamente. Probar positivos, negativos, herencia y especialización, conflicto, sombra/exigibilidad, parámetros, evidencia ausente/obsoleta, rollback, reanudación, carga y límites, compatibilidad de consumidores antiguos.
5. Mapear efectos a transiciones autorizadas: BLOQUEAR no permite, ESPERAR conserva checkpoint y recupera evidencia, CORREGIR deriva al reparador y revalida sin cerrar; otros efectos según contrato. Persistir decisión, evidencia y siguiente acción; verificar readback y autoridad antes de cierre.
6. Calificar sucesor en sandbox y pasar PASE. Para corte, barrera de admisión compartida y condición verificable cero ejecuciones, CLAIM y leases activos de revisión anterior; revalidar bajo barrera para evitar carreras y activar automáticamente por ruta gobernada, con recibo y readback. Si hay actividad o evidencia insuficiente conservar revisión anterior. P3 implementará este patrón para D06.
7. Actualizar este contrato de consumo con PR, revisión, esquemas, errores, pasos y pruebas nuevas (checklist de auditoría punto 9). No cerrar ni marcar consumo acreditado sin evidencia efectiva.

Fuentes publicadas: [P1](../../../supabase/migrations/20261216230000_lf_nucleo_rules_as_data_p1_v1.sql), [P1b](../../../supabase/migrations/20261216232000_lf_nucleo_rules_as_data_p1b_v1.sql), [P2](../../../supabase/migrations/20261216234500_lf_nucleo_rules_as_data_oidc_v1.sql), [herramienta común](../../../sandbox/lf_contract_gate_test/transversal_assets/validation_report/README.md), [estándar constructivo](../../lf_construction_standard_v1.md). Firmas, estados, esquema G05 y catálogo contrastados por lectura de Supabase. Pendientes: [P2b](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6037), [P2a](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/6041); verificar su orden y readback antes de cambiar estado.
