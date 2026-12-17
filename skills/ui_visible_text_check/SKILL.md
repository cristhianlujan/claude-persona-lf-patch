# UI_VISIBLE_TEXT_CHECK v0.1
CANDIDATO / READ_ONLY / NO_HABILITADO; TRANSVERSAL LF + SALY; consumidor PERFIL-UI-ARCHITECT.
## Purpose
Verificar texto realmente visible contra especificación vigente del negocio para pantalla y estado exactos; emitir diferencias localizadas.
## Activation
RUN oficial UI Architect PRODUCTO activo, selección persistida, referencias a especificación e imagen/OCR. No por palabra clave sola.
## Boundary
El perfil define UI, diseño, remediación y handoff; el skill solo verifica texto. No renderiza, modifica, aprueba, promueve ni inventa texto. Sin motor OCR nuevo ni fuentes cruzadas.
## Procedimiento
1. Resolver RUN y selección oficiales, identidad y negocio; R01/R07.
2. Resolver texto esperado vigente del negocio para pantalla/estado; R02.
3. Leer OCR existente ligado a bytes SHA, regiones, procedencia y cobertura integral; R03/R05. No sustituir píxeles por DOM.
4. Comparar regiones uno a uno, preservar acentos, puntuación, importes y calificadores. Solo normalización autorizada; R04/R05.
5. Aplicar decisión ordenada; incompleto BLOCKED, incierto REVIEW, diferencias FAIL, solo evidencia completa PASS; R06.
6. Handoff diagnóstico con referencias; recibo exclusivamente por invocador; R07.
7. Juez diferenciado del mismo LLM sobre candidato congelado; R08.
Contrato, schemas, fixtures, evaluaciones y juez en pack. El comparador puro no acredita integración; habilitación exige resolver real y recibos LF/SALY.
