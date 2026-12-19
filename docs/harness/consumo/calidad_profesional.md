# Calidad profesional · comparación experimental

## 0. Encabezado

v1 · 19/12/2026 · #6200 · pendiente. Uso local por autores de pruebas del frente 10. Sin permisos de producción, escritura, red ni llamadas a modelos. Repetible con los mismos datos y adaptador puro. Fijar el caso → resolver evidencias → comparar → revisar todas las discrepancias.

## 1. Referencia

### assess(case, output, receipts, verify_g05)

Función Python en [quality.py](../../../sandbox/lf_contract_gate_test/transversal_assets/professional_quality/quality.py). Los cuatro argumentos son obligatorios. Solo output proviene del trabajo evaluado.

| Entrada | Tipo y contenido |
|---|---|
| case | Objeto externo congelado antes de ejecutar. Ver §2. |
| output | Objeto JSON plano con decisión y hechos observables extraídos del entregable. |
| receipts | Índice por dependencia resuelto fuera del candidato. |
| verify_g05 | Función de clave y recibo que debe devolver True exacto tras comprobar autenticidad, consumo y esquema. En las pruebas se simula. |

Devuelve quality (texto), decision_correct (booleano o null), validation (informe por dominio con failures) y findings (lista). Si se verifica, incluye identidad del caso, perfil, ejecución, rúbrica, huellas locales y decisiones observada y esperada. Cada hallazgo conserva regla, id, observed, missing y result. Una decisión incorrecta agrega su propia discrepancia con acción. BLOCK prevalece sobre RETURN y PASS. PASS solo cubre los hechos configurados.

| Código | Acción |
|---|---|
| RESTORE, SUPPLY, SET o LINK | Restituir los campos indicados del caso y vincular cada criterio a su fuente. |
| REBIND o RECHECK | Resolver el recibo exacto de la ejecución y salida indicadas. |
| REVALIDATE_G05 | Revalidar el recibo con la autoridad competente antes del contraste. |

## 2. Esquemas compartidos

case requiere textos profile, execution, rubric, case, decision_key, expected_decision, decision_effect (BLOCK o RETURN) y dos objetos no vacíos. dependencies identifica por clave producer, action, revision, receipt y source_digest. El recibo añade execution, profile y output_digest. checks contiene por identificador dimension, fact, source, action, dependency, effect (BLOCK o RETURN) y expected (texto no vacío, entero o booleano). La coincidencia exige igual tipo y valor. digest(value) calcula SHA256 hexadecimal de JSON local ordenado y compacto para reproducir las pruebas. No sustituye la huella JSONB.

## 3. Procedimiento reproducible

Ejecutar `python3 -I sandbox/lf_contract_gate_test/transversal_assets/professional_quality/test_quality.py`. En [test_quality.py](../../../sandbox/lf_contract_gate_test/transversal_assets/professional_quality/test_quality.py), self.run_case() con el diseño íntegro produce quality PASS y decision_correct true. self.run_case(execution="B") devuelve UNVERIFIED, RECHECK_EXECUTION y cero hallazgos. El caso de devolución correcta conserva decision_correct true y quality RETURN por responsable faltante.

## 4. Límites y pendientes

El llamador de confianza debe fijar cobertura, procedencia y proyección fiel de hechos. No usar una nota declarada por el perfil como evidencia. No se infiere calidad del razonamiento libre ni mejora del Creator. Faltan contratos reales del Núcleo, resolución D04, G05 en vivo y casos reservados comparables. Sin efecto sobre admisión o publicación.

## 5. Historial

v1 · Primer contraste local de dos especialidades con datos sintéticos.
