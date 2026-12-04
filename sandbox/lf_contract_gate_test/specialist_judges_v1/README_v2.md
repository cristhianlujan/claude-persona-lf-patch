# Aplicabilidad previa de jueces V2 — candidato local

## Mandato
Elegir etapas y criterios antes de ejecutar jueces especializados. Una, varias o todas las etapas permitidas por el alcance. No crear otro juez, LLM ni perfil. Conservar V1 y contratos oficiales. No cambiar el juez de reglas.

## Flujo
1. Adaptador gobernado entrega candidato, alcance, catálogo de etapas y obligaciones con evidencia requerida por criterio. Las etapas se identifican por contrato, no por listas rígidas dentro del selector. Las obligaciones incluyen fuente, razón, exigibilidad actual, aplicabilidad y activador.
2. Listado determinista de etapas autorizadas y requeridas (`preparar_etapas`). Selección semántica por el mismo LLM, según pedido y alcance. La salida RAW se valida con `planificar`. No se permite omitir etapas requeridas, obligaciones actuales, inventar etapas ni elegir etapas futuras no autorizadas.
3. Plan sellado por hash: activas, diferidas, excluidas e inciertas. La falta de información indispensable para el alcance actual impide sellar un plan listo; un defecto de contenido detectado en el juicio no se confunde con un fallo del flujo. Una obligación que cubre varias etapas se incluye una sola vez. Diferir exige conservar activador y fuente. Una obligación exigible ahora no puede declararse NO_APLICA.
4. Listado determinista de jueces existente (`catalogo.py`), sin cambio. `selector_v2.preparar` recibe solo obligaciones activas, candidato, catálogo elegible y hash del plan. `validar` comprueba selección múltiple y cobertura contra el plan reconstruido. El selector no emite juicios. `paquetes_jueces` proyecta únicamente criterios asignados y evidencia requerida; el ejecutor real deberá recuperar la instrucción versionada y proyectar la rúbrica correspondiente, no enviar la rúbrica completa.
5. Consolidación V2 conserva V1: exige veredictos por cada obligación activa, vincula evidencia y claims, no promedia, no oculta errores. Se sustituye la evidencia global del descriptor por la evidencia mínima por obligación activa, suministrada por el contrato gobernado. Los criterios diferentes pueden compartir la misma evidencia; no duplicar ejecución técnica. Un resultado PASSED vale únicamente para las etapas seleccionadas. Diferidos y excluidos se conservan aparte. Nunca autoriza despliegue ni certifica etapas restantes.

## Contratos y fuentes
- `LF_JUDGE_STAGE_REQUEST_V2`, `LF_JUDGE_STAGE_RESULT_V2`, `LF_JUDGE_APPLICABILITY_PLAN_V2`.
- `LF_JUDGE_SELECTION_REQUEST_V2`, `LF_JUDGE_SELECTION_RESULT_V2`, `LF_JUDGE_SELECTION_RECEIPT_V2`, `LF_JUDGE_EXECUTION_SCOPE_V2`, `LF_JUDGE_CONSOLIDATION_V2`. V1 permanece sin cambios; el resultado individual V1 se reutiliza y su registro se liga al receipt V2.
- Resguardos LF 1, 2, 11, B17, B18, B19, B25, B30; instrucciones IG secciones 10, 12, 13; EKB LF-AUTOTEST-MASKED-CONTROL-20261120-001, TEST-RESULT-STATUS-CHILD-COHERENCE-001, STORY-B1-NORMALIZED-OBSERVABILITY-GAP-001, PROFILE-TRANSITION-MINIMUM-LIFECYCLE-GAP-001.
- Fuentes locales de piloto copiadas sin edición en `fuentes/`. El plan histórico no reemplaza el juicio original ni altera el PR.

## Instrucción semántica de selección de etapas
Selecciona solo las etapas que corresponden al objetivo y alcance del candidato. Incluye todas las requeridas y las etapas necesarias para cubrir todas las obligaciones exigibles ahora. No selecciones etapas futuras no autorizadas. No selecciones todas por defecto. Si no hay autoridad o no puede determinarse alcance, reporta el impedimento al orquestador; no inventes una selección. No juzgues la calidad. Devuelve exclusivamente el contrato RAW, sin aprobación. Ejemplo de forma (hash ilustrativo):
```json
{"schema_version":"LF_JUDGE_STAGE_RESULT_V2","request_hash":"<hash exacto de la solicitud>","etapas":["DISENO","CONSTRUCCION"],"motivo":"DDL de modelo versionado; no hay consumidores ni puertas de ejecución nuevas"}
```
La ausencia de una respuesta válida se trata como preflight pendiente, no como aprobación. Un adapter gobernado deberá materializar las obligaciones desde contratos y fuente de rúbrica, con control de integridad, autorización y vigencia. La lógica local no autentica al adapter ni valida semánticamente la justificación o suficiencia de evidencia. Los hashes no son firmas. No confiar en campos de autoridad aportados por el modelo o solicitante.

## Pruebas reproducibles
`python -m unittest discover -v`: 99 tests, 71 regresiones V1 + 28 V2. Ver `resultados.txt`. Son pruebas de código con fixtures sintéticos y RAW simulados, no llamadas independientes al modelo ni pruebas PG17. `python piloto_pr5064.py`: 52/52 criterios históricos, 42 activos, 10 diferidos (7 POSTERIOR de la revisión previa + 3 N/A temporales del juicio original), 0 eliminados. Reducción de criterios a evaluar ahora 19.23%, no medición de tokens, tiempo ni falsos positivos. Las 3 vinculaciones de evidencia de la revisión anterior siguen activas; no se descuentan artificialmente. La evidencia granular del piloto es ilustrativa, no contrato final para ejecutar juicios. No se emite nuevo juicio sobre el PR ni se cambia su estado.

## Pendientes
Integrar adaptadores reales de catálogo, etapas, obligaciones y autoridad; materializar los descriptores y la proyección de rúbricas reales; calibrar selección semántica con casos reales y ejecución diferenciada del mismo LLM; verificar persistencia y readback de plan, selección y juicios, currentness transaccional y contrato de invalidación; validar PG17 si corresponde; registrar aprendizaje en EKB por ruta gobernada. No modificar fuentes oficiales, GitHub ni Supabase en este lote. Estado candidato local, no despliegue ni cierre oficial.
