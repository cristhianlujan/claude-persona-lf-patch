# G05 — Líneas base acumuladas y handoff operativo
Corte: main 1cd703f42a41ed9745596f0dcd6425d19cf71c8d; ventana 06–08/12/2026 Lima. Reconciliación focalizada efectuada, NO cierre de validación integral ni aprobación de efecto. Leer primero CHECKPOINT.md y después solo el grupo pertinente.
## AS-IS verificado por fuente
- 40 contratos ACTIVE / 40 bindings ACTIVE_ENFORCEMENT. 004 18/40 CLEAN, IN_PROGRESS, revisión histórica pin 452b657e…; no transferir aprobaciones al candidato nuevo.
- Router currentness #5414, reparación de transporte #5135/#5139/#5174, replay genérico #5494, reintento #5465. G01-C/G02/G03-A. 
- Profundidad 200/210: bloque histórico #5128 idéntico en recorder vivo (8278 caracteres normalizados), método constructivo ya en SKILL main; G01-C/G03-A. J18 modular V3_1 activo #5536; J19 criterio genérico más validación determinista existente. No confundir ejecución técnica con revisión cognitiva.
- Fase 4 #5396 y manifest #5424: 250/280/290/310 deterministas o reconciliación de recibos; 280 no sandbox independiente. #5487/#5497 controles de recepción y fallback en origen. G03-B.
- Paridad exacta de archivos principales Edge v126/v50 con main; pin en consumidor gobernado. Registro modular y ledger sombra #5537 desplegados; 0 intentos Creator al corte anterior, sin evidencia de reutilización. Judge Updater v0.4 sincronizado, piloto J18. 
## TO-BE candidato condicionado (no equivale a desplegado)
| ID | PR/issue | Impacto | Decisión y condición |
|---|---|---|---|
| L0-ROU-001 | #5438 | 10–20 | Conservar materialización de catálogo; preimagen LIVE coincide, CI verde; validar paridad exacta de escenarios y consumidor de entrada por frase. |
| L0-REP-001 | #5211 | Router/Reparador/0 | Conservar delta que alinea instrucciones con autoridad existente. Verificar descriptor/política/consumidor y QA HEAD; rama duplicada no suma. |
| L0-CST-001 | #5129/#5141 | 150/200/210/270/280 | Método SKILL ya absorbido. Solo residual contractual/rúbrica/mini-juez; validar si aporta una obligación efectiva que no existe. |
| L0-EX-001/002 | #5370/#5367 | 150/190/200 | Validator ya merged. Conservar delta productor de ejemplos; rama antigua, rebase lógico contra main y compatibilidad con example_quality y congelado. |
| L0-SUC-001 | #5530 | 0/10–170 | Propuesta de apertura genérica, no existe skill en catálogo; reutilizar replay y pin; no editar árboles a mano ni tocar 004. |
| L0-JU-001/002 | #5528 | 200 y otros jueces | Método v0.5 y suficiencia son candidatos; contrato/decision_matrix actual J18-only sin outcome terminal de suficiencia. Revisar descriptor, schema, handler, rutas modulares, W0 y anti-ceremonia. |
| L0-HAR-001/002/003/004/005 | #5538/#5539 | construcción incremental | CI fixture/Node comprobada. No validar producción hasta resolver rejuicio cognitivo, evidencia específica, clasificación determinista, composición workflow, recuperación stale y telemetría. Scope piloto, no masificar. |
| L0-BRA-004 | cf2d68f / 71227e2 | candidato Process Architect | Árbol Git comprobado; recuperar sin reconstruir. No PASS 180 ni nueva sucesora hasta apertura autorizada. |
## No reincorporar
#5128 como migración, #5133/#5134 transporte reemplazado, #5141 SKILL ya absorbido, los 8 cerrados sustituidos/retirados (G02), comparación ciega, productores extra, árboles antiguos, duplicado #5211. #5209/#5127/#5309 son dependencias externas, no capacidades directas del Creator.
## Próximos micro-lotes de diagnóstico (solo lectura; sin microaprobación)
1. G06-A: contraste contrato/consumidor por pasos 180–240 (máximo 2–3 gates por carga), iniciar 200 J18 y 210 J19. Verificar L0-HAR-003: inputs del evaluador, acceso al artefacto exacto, evidencia fresca requerida, facetas, no convertir aserciones del recorder en razonamiento. Luego 250/280/290/310 L0-HAR-005. Registrar propuesta mínima de corrección en docs sin editar fuentes.
2. G06-B: reconciliar #5528 con contrato/output schema, handler, descriptor CURRENT y consumo modular; preservar no comparación ciega y W0. Determinar outcome sin efecto válido antes de proponerlo. 
3. G06-C: contrastar #5211, #5370 y #5438 contra preimagen y pruebas exactas; verificar residual contractual #5129 sin duplicación. Evaluar #5530 según apertura genérica ya diseñada; no abrir ejecución.
4. G06-D: actualizar matriz de los 40 pasos por lotes de 5–7, reutilizando los recibos y grupos de esta rama; separar estado de enforcement, capacidad cognitiva, ejecución real y efecto. No modificar la matriz previa oficial ni fabricar % de madurez. Si se requiere censo universal de ramas, usar índice de refs/fecha por rutas; búsqueda actual focalizada no lo certifica.
## Control de cierre
14/14 abiertos y 8/8 cerrados sin merge clasificados; 44/44 ramas #5082 y 14 adicionales contrastadas, más 4 ramas de candidatos y duplicado Reparador. Reconciliación técnica focalizada hecha; evidencia de comportamiento pendiente donde consta. No se ejecutaron pruebas nuevas, no se modificaron fuentes oficiales, no se crearon PR ni se fusionó/desplegó. Main permanece igual; compare de rama debe mostrar solo nuevos archivos en docs/reconcile/profile-creator-lote0/.
