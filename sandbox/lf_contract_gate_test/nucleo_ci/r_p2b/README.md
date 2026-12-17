# R-P2b — CI CALLER_EVIDENCE / sombra por plazo / ZERO_COST_ONLY

Base publicada #6033 (406f80f9); sincronización de main ad18b264 preserva el frente Creator. Construcción candidata: no abrir Issues reales ni promover antes del merge autorizado y readback. No se modifica D06/D07, PASE, workflow ni migraciones Creator. Un único hook de pruebas R-P2b se añade al runner compartido, fuera de los bloques Creator; conserva su preimagen exacta.

## Resolución del revisor
- Sombra temporal: impacto REVISAR y plazo_dias 14. Publicación vigente fija publicada_desde=now() y exigible_desde futura; exigibilidad posterior automática. Extensión requiere revisión nueva. No cambia puerta de publicación; no se simula sombra con NULL ni se ejecuta publicación en esta prueba.
- Identificadores homologados: ENF_CI_PENDING, ENF_CI_STALLED, ENF_CI_REJECTED; MODULO.D06 intacto. G05 LF_NUCLEO_RULE_REQUEST_V1 no se modifica.
- CALLER_EVIDENCE: un esquema aditivo ci-run-observation/v1 en G05; casos anteriores preservados byte por byte. D06/otro PEP aporta observación, no una afirmación de PASS. Proyección privada lf_ci_run_observation_facts_v1 valida forma y sujeto esperado (repositorio, PR, HEAD, run, intento, workflow y check) y calcula edad; no consulta GitHub, no registra FACT_PRODUCER nuevo ni altera el existente. Sujeto esperado debe provenir del contexto gobernado, no copiarse de observación. G05 no autentica origen; consumidor debe verificar evidencia y conservar referencia al run/log/recibo por ruta vigente. No concede fact_authority_verified ni effect_authority.
- PASE: en rechazo terminal exacto se preserva íntegro validation_report con todos los FAIL copiados del resultado original, sin volver a juzgar el PR. Informe ausente, truncado o de otro HEAD/run/intento: UNDETERMINED → ESPERAR; fallo de job no inventa rechazo. Si FAIL no trae acción, resolver código mediante catálogo vigente; no inventar acción ni juicio.
- Datos aditivos: hechos ci_observation_state y ci_run_age_seconds, vocabulario TIMEOUT_RETRY/TESTING_OBLIGATIONS, tres códigos de resultado puerta MODULO.D06 con acción. NUCLEO.CI_STALL_AFTER_SECONDS registrado en config_global y nucleo_parametros, valor inicial 1800 (30 min), confirmado por el revisor; cambio posterior por datos; se decide por dato, no literal de regla. Pruebas relativas al parámetro. Sin cambios a versiones vigentes.

## Resolución de clase y alcance (punto 5)
Fuente exacta: `supabase/migrations/20261216232000_lf_nucleo_rules_as_data_p1b_v1.sql:340–353`, control 19: TRANSVERSAL admite GLOBAL/AMBITO, no MODULO. Se conserva la puerta. Por decisión del revisor 20:06 Lima, las tres reglas se anclan en ETAPA.ADMISION (AMBITO), con HEREDA. MODULO.D06 es hijo directo; el resolver vigente nucleo_reglas_efectivas_v1 recorre ancestros y excluye SOLO_AQUI en descendientes. No se amplía a GLOBAL. Los códigos conservan puerta MODULO.D06: el control 20 requiere código registrado y acción, no igualdad de nodo. PG17 exige PASS en ambos controles, conserva la prueba negativa en MODULO.D06, registra cada propuesta como CANDIDATA en una subtransacción, verifica aplicación HEREDA y ausencia de efectos y revierte. La herencia de reglas publicadas en sombra y la ruta OIDC real se verifican después del merge; no se simula juicio o promoción.

## Contrato / prueba
Tres JSON LF_NUCLEO_RULE_REQUEST_V1 listos para validar G05 y dry-run, pero **no enviar** antes del merge autorizado. Condiciones excluyentes por estado y edad; igualdad de plazo dispara CORREGIR. Informe original permanece íntegro; no atribuye autoridad. Cuando grupo de hechos carezca de evidencia válida, futura integración debe preservar ESPERAR y no declarar PASS; proyección no se conecta a consumidor en este PR. No presentar prueba de proyección como consumo efectivo.

PG17 exterior a migración: positivos/negativos G05, borde -1/0/+1, rechazo con los dos FAIL intactos, reporte truncado, ausencia, SHA/run/attempt obsoletos, éxito terminal, tres solicitudes reales, pruebas declarativas, admisión de alcance, regresión negativa de clase, aplicación candidata con rollback, jerarquía de nodos, contradicción usando evaluador P1b y ausencia de publicación. Hook usa ValidationReport y prueba fuente exacta, no reescribe funciones. No hay efecto de producción; D06/D07 intactos. Tras merge autorizado y readback, ejecutar propuestas por Issue/OIDC #6033; promover con versión/hash real y verificar publicada_desde y exigible_desde futura. No enviar anticipadamente.

## Procedimiento post-merge automatizable — ruta #6033 (no ejecutar desde el borrador)

Aclaración 20:30 Lima: el OIDC del dueño no es un bloqueo; el revisor opera `gh api` con su cuenta ya autorizada (actor_id=repository_owner_id), como en #5540. El dueño aprobó la publicación según el mandato. P2a (#6041) habilitará el juicio independiente; esperar su publicación antes de enviar las propuestas, incorporar `payload.origen.proponente` con identidad canónica `GPT` al material de cada propuesta y conservar el solicitante humano. El revisor `CLAUDE` remitirá su juicio real por la misma ruta, con el hash del paquete registrado. No alterar retrospectivamente una candidata, ni deducir proponente del solicitante. Ver el README de r_p2a para el cuerpo de juzgar y su readback; no sustituir el juicio por un PASS de CI.

Disparador: #6037 mergeado por Train con autorización del dueño y readback PASS de la migración `20261217004500_lf_nucleo_ci_observation_v1`, esquema `ci-run-observation/v1` activo, dos hechos, tres códigos con puerta MODULO.D06 y parámetro 1800. Verificar #6033 publicado y deploy del caller success. El agente ejecutor del readback recupera el merge SHA de #6037 (no el HEAD del borrador) y lee los tres JSON de ese commit, no de una rama mutable. No abrir Issues antes de ese disparador, no tocar D06/D07 ni usar DML/DDL directo.

### 1. Proponer — tres Issues, uno por regla

El revisor (Claude), como agente autorizado por el dueño, abre cada Issue normal (no PR) con `gh api` desde la cuenta GitHub del dueño, según mandato del revisor 20:30 Lima, con título identificable por regla y merge SHA, cuerpo exactamente el JSON del archivo, sin Markdown, anexos, autoridad añadida ni credenciales. Ejemplo de comandos para el agente con CLI autenticado; si se usa el conector GitHub, las operaciones REST equivalentes conservan el mismo contrato. El agente usa la identidad GitHub **ya autorizada del dueño**: `gh api user --jq .id` debe devolver el repository_owner_id esperado por #6033 (259964988); no usar el GITHUB_TOKEN de Actions, bot o credencial de otro actor, ni obtener/impersonar identidad ajena. Si esa autorización no está disponible, detener en NUCLEO_OIDC_OWNER_REQUIRED, sin sustitutos. No requiere que el dueño redacte o copie los payloads; la autorización del Issue exacto sigue siendo obligatoria.

```bash
# Ejecutar solo en el carrier post-merge autorizado; no se ejecuta en este PR.
set -euo pipefail
repo=cristhianlujan/claude-persona-lf-patch
merge_sha=$(gh api "repos/$repo/pulls/6037" --jq 'select(.merged == true) | .merge_commit_sha')
test -n "$merge_sha"
test "$(gh api user --jq .id)" = 259964988
dir=sandbox/lf_contract_gate_test/nucleo_ci/r_p2b
# Precondición: readback del Train y del catálogo PASS.
for file in ci_pending.json ci_stalled.json ci_rejected.json; do
  gh api --method GET "repos/$repo/contents/$dir/$file" -f ref="$merge_sha" --jq .content | base64 -d > "$file"
  jq -e '.schema_version == "LF_NUCLEO_RULE_REQUEST_V1" and .op == "proponer" and .expected_version == 0 and .expected_hash == null and .payload.codigo == .regla and .payload.alcance == "ETAPA.ADMISION" and .payload.modo == "HEREDA" and .payload.plazo_dias == 14' "$file" >/dev/null
  code=$(jq -r .regla "$file")
  title="R-P2b proponer $code @$merge_sha"
  # Reconciliar antes de crear: buscar Issue exacto (abierto o cerrado),
  # eventos y candidato existente. Reutilizar el Issue sin editar su cuerpo;
  # discrepancia, estado incierto o pin no cero => bloquear ese envío.
  # Solo cuando se ha comprobado que no existe un envío previo:
  number=$(gh api --method POST "repos/$repo/issues" -f title="$title" -f body="$(cat "$file")" --jq .number)
  # Etiquetar DESPUÉS de crear, para producir issues:labeled inequívoco.
  gh api --method POST "repos/$repo/issues/$number/labels" -f 'labels[]=lf-profile-resume-governed'
  # Recuperar el run y recibo descritos debajo antes del siguiente envío.
done
```

El bucle ilustra el envío unitario; el agente debe aplicar los controles de reconciliación/recepción de cada iteración, no ejecutar el bucle ciegamente. Para recuperar envíos, enumerar Issues con `gh api --paginate "repos/$repo/issues?state=all&per_page=100"`, filtrar título exacto y comparar cuerpo JSON; reconciliar etiqueta/eventos por `gh api "repos/$repo/issues/$number/events"`. Si ya está etiquetado no volver a etiquetar hasta resolver la corrida. Para un reintento autorizado sin efecto comprobado, conservar cuerpo y pin, retirar y reponer la etiqueta por API y recuperar el nuevo run; una propuesta ya registrada no se reemite con pin 0.

Carrier existente: `.github/workflows/lf-edge-deploy-credential-readback.yml` job `native-profile-resume`, evento `issues:labeled`, entorno `lf-edge-deploy`, audiencia `lf-profiles-governance-caller-v1`; `scripts/lf_profile_native_resume.py` valida un único objeto LF_NUCLEO_RULE_REQUEST_V1 y llama Edge con action=nucleo_rule_governed_v1; el RPC `public.lf_nucleo_rule_governed_v1` verifica OIDC, G05 y pin, invoca puerta y registra recibo de forma atómica. No añadir workflows ni dispatch alterno.

### 2. Readback de propuesta, juicio y promoción

El agente enumera las corridas con `gh api --paginate "repos/$repo/actions/workflows/lf-edge-deploy-credential-readback.yml/runs?event=issues&per_page=100"`, correlaciona evento, actor, ventana de etiqueta y request hash (preimagen canónica de nucleo_rule.ts; no inferir identidad del último run), y recupera resultado con `gh run view "$run" --repo "$repo" --json status,conclusion,jobs` y `gh run download "$run" --repo "$repo" -n "profile-native-output-$run" -D "$dest"`. Leer `profile-native-continuation.json`; si no está disponible, recuperar el JSON de la línea phase=NUCLEO_RULE de los logs con `gh run view "$run" --repo "$repo" --log`. Exigir conclusión success, verified=true, reply.outcome=OK, receipt.op=proponer, regla exacta, identity.run_id/run_attempt/workflow_sha/actor_id coincidentes, disposition=CANDIDATA, version>0 y package_sha256/version_sha256/receipt_sha256 válidos. Un HTTP 200 o job verde puede llevar disposition=RECHAZADA: **no es aceptación**. Reconciliar receipt íntegro con el único evento persistido y la versión candidata. Si falta evidencia o el pin cambió, recuperar por lectura; no duplicar Issue ni avanzar.

**Precondición real de promoción, no cubierta por #6033:** `plataforma.nucleo_regla_evaluar_v1` requiere un juicio vigente registrado sobre el hash de paquete exacto; `nucleo_regla_promover_v1` publica solo AUTO o MANUAL con decisión válida. #6033 acepta exclusivamente proponer/promover/deprecar, no `nucleo_juicio_registrar_v1`. El agente debe recuperar el juicio independiente por la autoridad/ruta de juicio vigente y constatar su persistencia antes de promover; no se ha acreditado un carrier Issue/OIDC para registrar esos juicios en plataforma (service_role no tiene EXECUTE directo). Si no existe, detener con NUCLEO_JUICIO_PENDIENTE (diagnóstico de este procedimiento, no código instalado) y solicitar habilitación gobernada de la ruta, sin crear otra migración en #6037 ni fabricar PASS. El juicio no se sustituye por PASE 36/36 ni por el recibo de propuesta. Este es un bloqueo de automatización post-merge de la promoción, no de la instalación candidata.

Por cada juicio auténtico y candidato elegible, el agente forma un segundo Issue con el mismo contrato y etiqueta, usando la versión y hash de paquete **del recibo proponer reconciliado**, no el hash de versión:
```bash
jq -n --arg regla "$code" --argjson v "$version" --arg hash "$package_sha256" \
  '{schema_version:"LF_NUCLEO_RULE_REQUEST_V1",op:"promover",regla:$regla,expected_version:$v,expected_hash:$hash,payload:{}}' > promover.json
number=$(gh api --method POST "repos/$repo/issues" -f title="R-P2b promover $code v$version @$merge_sha" -f body="$(cat promover.json)" --jq .number)
gh api --method POST "repos/$repo/issues/$number/labels" -f 'labels[]=lf-profile-resume-governed'
```
Aplicar la misma reconciliación por título/cuerpo, pin, corrida y recibo; no promover dos veces. Si devuelve PENDIENTE_DECISION, el agente solo reemite un Issue nuevo con el mismo pin vigente y payload.decision={autoridad,decision:"APROBAR",motivo} cuando ya exista autorización auténtica aplicable del dueño; no inventarla. Si devuelve BLOQUEADA/DEVUELTA/RECHAZADA, registrar motivos y mantener candidata. Éxito terminal requiere disposition=PROMOVIDA_AUTO o PROMOVIDA_MANUAL, no solo verified=true.

### 3. Readback final en Supabase (solo lectura)

El agente conserva los seis Issue/run/attempt/receipt IDs de las propuestas y promociones que lleguen a término. Ejecuta las consultas por el conector de lectura existente, compara recibos con los artefactos y verifica para cada código:

```sql
SELECT v.regla,v.version,v.hash,v.estado,v.plazo_dias,v.publicada_desde,
       v.exigible_desde,v.exigible_desde = v.publicada_desde + interval '14 days' AS plazo_ok,
       v.publicada_desde <= now() AND now() < v.exigible_desde AS en_sombra,
       a.nodo,a.modo
FROM plataforma.nucleo_regla_versiones v
JOIN plataforma.nucleo_aplicaciones a ON a.regla=v.regla
WHERE v.regla IN ('ENF_CI_PENDING','ENF_CI_STALLED','ENF_CI_REJECTED')
  AND v.estado='PUBLICADA' AND v.vigente_hasta IS NULL
ORDER BY v.regla;

SELECT id,entidad_codigo,created_by_execution_id,payload->'nucleo_receipt' AS recibo
FROM public.lf_eventos
WHERE evento_tipo='GOVERNANCE_AUDIT' AND entidad_tipo='NUCLEO_RULE'
  AND payload->>'producer'='NUCLEO_RULE_GOVERNED_OIDC_V1'
  AND entidad_codigo IN ('ENF_CI_PENDING','ENF_CI_STALLED','ENF_CI_REJECTED')
ORDER BY id;
```

Exigir tres filas publicadas, alcance ETAPA.ADMISION/HEREDA, plazo_ok=true, en_sombra=true en readback inmediato y versión/hash iguales al recibo de promoción; para cada op comprobar evento único por GITHUB-OIDC-NUCLEO-<run>-R<attempt>, receipt.evidence_schema_version=nucleo-rule-governed-receipt/v1 (G05 exigido por RPC antes de insertar evento), disposición y huellas exactas, actor y workflow. Validación G05 del recibo es atómica en #6033; la lectura RO coteja el material, no pretende invocar funciones sin permiso. Verificar herencia en el resolver vigente `plataforma.nucleo_reglas_efectivas_v1('MODULO.D06', fecha)` por ruta de lectura autorizada, sin declarar consumo operativo; si no se dispone de EXECUTE, acreditar primero el vínculo de catálogo y reservar readback efectivo a la ruta autorizada. Comparar histórico pre/post sin alteraciones ajenas. No tocar D06/D07 ni activar enforcement hasta P3; exigir readback de las tres, no declarar sombra por una mera candidatura o job verde. Si la ventana ya venció, no modificar fechas; una extensión requiere nueva versión gobernada. Los bloqueos de juicio, identidad o recibo se notifican como pendientes, nunca como publicación completada.
