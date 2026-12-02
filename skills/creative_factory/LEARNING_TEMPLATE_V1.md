# Registro de aprendizaje visual — plantilla V1
Estado: candidato V4.4; no activa ni modifica EKB por sí mismo.
Aplicación: PRODUCTION y EXPLORE. GPT autorizado actúa como analista y luego como juez con rol distinto. No se atribuye independencia entre modelos.

## 1. Ficha obligatoria
| Campo | Qué registrar |
|---|---|
| Identidad y clasificación | Código candidato, dominio VISUAL_DESIGN, dimensiones, fase, alcance; versión y hash de fuentes. |
| Experiencia original | Pedido/ítem/cadena/intento, motor/versión, fecha y evento; incluir fallas antes del PNG, correcciones y decisiones del dueño si existen. |
| Evidencia | IDs de eventos y fuente recuperable; hash del PNG/recibo/región, o código literal/log para error técnico. Separar observación de interpretación. |
| Síntoma e impacto | Qué ocurrió, dónde, qué objetivo afectó, y qué no se sabe. |
| Causa y contraste | Mecanismo causal, hipótesis rivales, pruebas que las distinguen, certeza y límites. No llamar causa a una descripción del síntoma. |
| Principio reutilizable | Qué propiedad general debe controlarse y por qué; no limitarse a un logo, coordenada o pantalla. |
| Aplicabilidad y excepciones | Cuándo usarlo, cuándo no, contratos que se conservan y riesgo de sobrecorrección. |
| Prevención ejecutable | Acción o control, fase/consumidor, dato verificable y condición de rechazo. |
| Validación | Caso original RED→GREEN; negativos específicos; caso distinto sin pistas; evidencia de regresión y antes/después. Plan no ejecutado ≠ PASS. |
| Duplicidad y recurrencia | Buscar EKB/BP/preventivas activas; separar nuevo principio, recurrencia, ampliación o conflicto. Referenciar códigos existentes. |
| Juez del aprendizaje | Veracidad, causalidad, generalización, novedad, aplicabilidad, efectividad, riesgo; decisión y justificación por criterio; hash de candidato evaluado. |
| Homologación y readback | Candidato → revisión → decisión gobernada (alta, vincular recurrencia, ampliar, devolver o rechazar) → registro oficial → verificar persistencia. Sin publicación automática. |
| Efectividad posterior | Denominador de casos aplicables, recurrencias antes/después y regresiones. No inventar mejoras porcentuales. |

## 2. Ejemplo real de una ficha bien fundamentada
Fuente oficial existente: EKB-P0-012. Este ejemplo resume esa entrada, no crea otra ni certifica una nueva prueba V4.4.
- Dominio propuesto: VISUAL_DESIGN; dimensión QUALITY/REFERENCE_FIDELITY; fase QA; alcance según homologación.
- Observación: un forward-test cambió el texto “Iniciar sesión” o desplazó su región a (0,0,10,10) conservando el crop anterior; ambos cambios pasaron.
- Impacto: podía aceptarse una observación que no correspondía con la región y el texto declarados.
- Causa: el control comparaba referencias/hashes declarados sin reconciliar región, superficie, variante, tipo, texto y evidencia, ni recalcular el crop sobre la fuente.
- Principio: una prueba de procedencia debe ligar el contenido y la región a los bytes de la fuente; la coincidencia de hashes no acredita lectura semántica.
- Prevención: reconciliar los campos y recalcular el hash del crop desde los píxeles originales de la región declarada.
- Validación exigida por la EKB: mutaciones de texto, región y propuesta+observación deben fallar; positivo sin discrepancias de crops y campos. La procedencia semántica histórica permanece NOT_ATTESTED sin lector/reinventario externo.
- Duplicidad: ya existe EKB-P0-012; si reaparece, registrar recurrencia o ampliación gobernada, no clonar.
- Estado en este ejemplo: entrada existente consultada; no se ejecutó de nuevo su batería histórica. No se afirma efectividad V4.4.

## 3. Ejemplo de aprendizaje nuevo aún no homologado (auditoría V4.4)
- Evidencia: #5051, HEAD 2aa465dd74d6c96abfb2bdd80f43573f3d499b7e; scripts/test_saly_creative_cognition_v44.py, pre_fixture y review_fixture. El job óptico 143628583938 pasó usando respuestas repetidas y referencia blanca sintética.
- Observación: se probó el transporte real de PNG, no la profundidad del juicio. No atribuir defectos estéticos a los renders por este hecho.
- Causa comprobable en código: note() exige longitud y tipo, no diferencia entre respuestas por dimensión; el hash acredita integridad, no aprobación de referencia ni lectura.
- Hipótesis adicional: una respuesta formalmente distinta podría seguir siendo superficial; no se resuelve con un umbral de longitud.
- Principio candidato: separar control de forma/procedencia, calidad del razonamiento y evidencia de mejora. Exigir observación concreta, consecuencia funcional y comparación verificable; juzgar la sustancia con rol evaluador diferenciado.
- Validación: negativo de respuestas repetidas, referencia no autorizada y alternativas materialmente irrelevantes; caso real sin pistas, comparación antes/después, y prueba de que no se degrada una pantalla válida. Pendiente de ejecución integral.
- Riesgo: sobrebloquear una respuesta correcta por compartir vocabulario. El control determinista rechaza duplicación literal normalizada; el juez evalúa sinonimia, pertinencia y materialidad sin porcentajes arbitrarios.
- Duplicidad: contrastar EKB-P0-012, LF-AUTOTEST-MASKED-CONTROL-20261120-001 y SALY-CREATIVE-REFERENCE-CATALOG-PROVENANCE-20261130-001 antes de homologar.
- Estado: CANDIDATO / DEVOLVER hasta evidencia experimental y decisión gobernada.

## 4. Regla de cierre
Puede no existir aprendizaje nuevo. El analista debe explicar la disposición de cada experiencia y el juez revisar explícitamente esa conclusión. Una hipótesis puede registrarse como candidata pero no entrar como prevención oficial efectiva sin evidencia. La clasificación temática no sustituye la aplicabilidad de prevenciones obligatorias. Las pruebas sintéticas acreditan contratos, nunca calidad estética ni efectividad del aprendizaje.

## 5. Evidencia de efectividad: estructura mínima de recibos
El gate candidato exige evidencia recuperada por el verificador, no el PASS que el analista declara.
Cada recibo se vincula al hash del contenido completo del candidato (no solo al fingerprint del principio), caso, fuente y hash de fuente, rol de prueba y resultado. Registrar cinco roles:
- ORIGINAL_REPRODUCTION: reproducir el defecto real original. PASS significa que la prueba reprodujo el defecto esperado, no que el diseño original era correcto.
- CORRECTION: comprobar que el mismo caso mejora bajo el contrato vigente.
- SPECIFIC_NEGATIVE: detectar la mutación del control concreto, no cualquier error.
- HOLDOUT: caso distinto real que no guió la corrección, sin repetir la fuente original.
- REGRESSION: conservar comportamiento válido.
Los recibos sintéticos son útiles para probar el protocolo, pero no sustituyen los tres roles de evidencia real. El gate valida la cobertura y vinculación; el carrier debe comprobar procedencia y resultados antes de alimentar el ledger. Un resultado listo para homologación sigue pendiente de decisión gobernada.
