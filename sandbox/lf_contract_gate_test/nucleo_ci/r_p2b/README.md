# R-P2b — construcción bloqueada / ZERO_COST_ONLY

**No ejecutar estos tres Issues.** Son candidatos de contrato, no propuestas admitidas, publicadas ni exigibles. El lote no modifica producción, D06/D07, Router, Creator ni workflows. Base exacta `406f80f990b9362bd6acf7d35d29d50d84a8704f`, PR #6033 publicado. AGENTS.md y docs/lf_construction_standard_v1.md leídos. Sin migración hasta resolver los bloqueos de autoridad y fuente; no dividir una futura instalación en migraciones simultáneas.

## Readback previo (Supabase RO y GitHub, 2026-12-16 Lima)

| Control | Evidencia | Consecuencia |
|---|---|---|
| FACT_PRODUCER | private.lf_component_revisions_v1: public.lf_execution_facts_v1(text,text), revisión 7bf901951bb0e7dd05a4012d8c20bc344587ad746168673ea9c0a13f53b304eb; sucesora 95dc6bf688412ccd2ec953477eaef70d82832f7bb7f76db9c1787e9b08146411. Contrato LF_EXECUTION_FACTS_V1. Leídas ambas definiciones. No exponen estado, antigüedad ni rechazo terminal CI. | No usar ci_executed_revision_and_channel_exact como sustituto: acredita identidad, no estado ni conclusión. Resolver genérico requiere extensión registrada, cualificación y activación separadas. |
| Fuente | private.lf_evidence_resolver_registry_v1: LF_GITHUB_SOURCE_READBACK_V1 activo, GITHUB_API_READBACK_PLUS_OFFLINE_HASH; no se encontró recibo CI/PASE equivalente verificado en private.lf_evidence_ledger_v1. Run fallido 49933899983: cero artefactos; run exitoso 49937285628: planes de aplicabilidad y despacho. .github/workflows/pase.yml:341–356 archiva planes después de los controles, no validation_report terminal incondicional. | Recuperar o habilitar fuente canónica de observaciones y recibos de rechazo, sin fabricar hechos ni re-juzgar el PR. Un fallo de job no equivale a rechazo de PASE con correcciones. |
| Nodo | MODULO.D06 → ETAPA.ADMISION (AMBITO) → GLOBAL. nucleo_regla_proponer_v1 control 19 acepta TRANSVERSAL solo GLOBAL/AMBITO, BACKEND/PANTALLA según ámbitos parametrizados; NUCLEO.AMBITOS_BACKEND y AMBITOS_PANTALLA vigentes = []. | La puerta actual no admite clase para MODULO.D06. Resolver por autoridad del Núcleo, no ampliar alcance a ETAPA/GLOBAL para pasar. |
| Sombra | pg_get_functiondef(plataforma.nucleo_version_publicar_v1(text,integer)): fija publicada_desde=now() y exigible_desde=now()+make_interval(days=>v_plazo); por defecto plazo 15. | La promoción actual no tiene una modalidad demostrada de publicación con exigible_desde NULL. No promover mediante #6033 hasta que la puerta soporte sombra. No cambiar el estado con DML directo. |
| Identificador | G05 LF_NUCLEO_RULE_REQUEST_V1, migración 20261216234500, línea 104: regla ~ ^[A-Z][A-Z0-9_-]{1,159}$. | Los nombres lógicos ENF.CI_PENDING/STALLED/REJECTED tienen punto no admitido; candidatos físicos ENF_CI_* (decisión pendiente de homologación, no renombrado oficial). |
| Parámetro y códigos | nucleo_parametros/config_global: no se encontró plazo CI equivalente. nucleo_errores: sin los tres códigos equivalentes. | Registrar parámetro NUCLEO.CI_STALL_AFTER_SECONDS y su valor gobernado (no se presume valor), códigos TIMEOUT_RETRY_CI_PENDING, TIMEOUT_RETRY_CI_STALLED, TESTING_OBLIGATIONS_CI_REJECTED, puerta MODULO.D06. |
| G05 | supabase_read_only_user: has_function_privilege para private.fn_lf_typed_evidence_payload_valid_v3(text,jsonb) y plataforma.nucleo_regla_proponer_v1(jsonb,boolean) = false. | Se comprobó estáticamente la forma de las tres envolturas respecto a la rama G05 exacta. No se declara ejecución PG17 ni PASS G05 real. |

## Contrato candidato del productor, independiente del módulo

Entrada identificada por repositorio, PR, HEAD, run, attempt, workflow/check y tiempo observado del proveedor. Selección por registro FACT_PRODUCER, nunca consulta dentro de D06. Usar carrier autenticado y comprobación de vínculo con el HEAD actual, sin tratar un merge-ref como exact-HEAD. La observación debe conservar referencia al recibo/proveedor y digest, identidad del run/attempt y antigüedad derivada de timestamps acreditados. No persistir credenciales ni crear tablas. Resolver solo fuentes actuales y verificadas; no atribuir autoridad a un JSON declarado por el llamador. La entrada, transporte, contrato del componente y calificación exacta quedan pendientes de construcción. La firma vigente del productor anterior se preserva.

Hechos propuestos, no registrados: ci_observation_state (NONTERMINAL, TERMINAL_PASS, PASE_REJECTED, UNDETERMINED) y ci_run_age_seconds (número no negativo o null). UNDETERMINED incluye ausencia, obsolescencia, ambigüedad, identidad incompatible o fallo sin recibo auténtico. PASE_REJECTED exige el recibo terminal y validation_report de PASE ligados al SHA/run/attempt; referencia y hash del informe se mantienen como evidencia del hecho. No volver a emitir juicio del PR. El parámetro NUCLEO.CI_STALL_AFTER_SECONDS se evalúa en Núcleo, no se fija dentro de la condición ni dentro de D06. Las tres envolturas se mantienen separadas porque cada Issue exige un objeto JSON único. Acreditación real después de habilitar fuentes, registro, ámbito y sombra; posteriormente promover por pin real y verificar publicada_desde no nulo, exigible_desde nulo, sin cambio de las 93 versiones previas.

## Acciones candidatas (a registrar en nucleo_errores, no instaladas)

- TIMEOUT_RETRY_CI_PENDING: consultar la misma corrida exacta o recuperar evidencia válida; preservar continuidad y no cerrar.
- TIMEOUT_RETRY_CI_STALLED: diagnosticar y recuperar la corrida por D07 autorizado; no ampliar alcance.
- TESTING_OBLIGATIONS_CI_REJECTED: aplicar todas las correcciones del validation_report de PASE y volver a empujar; no repetir el juicio ni cerrar el turno.

## Aceptación PG17 pendiente (casos de contrato en los JSON, no prueba ejecutada)

1. Productor con run no terminal vigente y edad menor al parámetro: solo ESPERAR.
2. Edad igual o mayor: solo CORREGIR (borde -1, 0, +1 relativo al parámetro, no segundos fijos).
3. Terminal PASS exacto: ninguna de estas reglas se dispara; no equivale a PASS general del Harness.
4. Rechazo terminal con informe auténtico exacto: CORREGIR y conservar referencias a todas las acciones de PASE.
5. Otro HEAD/run/attempt, informe ausente, datos no verificables o productor no activado: UNDETERMINED/ESPERAR, nunca PASS.
6. Contradicción: intentar proponer PERMITIR solapado en mismo nodo; puerta debe reportar NUCLEO_CONTRADICCION_REGLA o NUCLEO_CONTRADICCION_INDETERMINADA con acción, sin omitir otros FAIL.
7. G05 real: tres positivos, códigos/pin/estructura alterados negativos; luego puerta proponer, promover en sombra, readback, compatibilidad de productor previo y rollback aislado. Cero cambios sobre D06/D07, reglas vigentes y ejecuciones pinneadas.

Las pruebas deben conectarse a run_pg17.py una vez resuelto el productor y las puertas; este lote no toca ese archivo compartido por #6034/#6035. No se adjudica cobertura PG17 a los casos declarativos. Mantener dec:espera y DRAFT.
