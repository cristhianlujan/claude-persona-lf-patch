# Revisión de pertinencia del juicio JUEZ_DATOS V1.5 — PR #5064

Estado: propuesta local de ajuste de aplicabilidad. No constituye nuevo juicio oficial, no modifica la rúbrica V1.5 ni el juicio original. No autoriza merge.

- Rúbrica SHA256: `bd64012f8fe63a0cb4a905ae3b83c3e0f0e5679ed77837147a0e15e8818e1a20`
- Juicio original SHA256: `d050dd41775edec9e6eb037a966d1073fb604e8445e0bf002b533cf58ecf9006`
- HEAD evaluado en el juicio original: `8b0fee9269eb0cf69ed091fbbd468f987e209a70`. No se recertifica currentness del PR en esta revisión documental.
- Fuentes consultadas: rúbrica y juicio originales; LF_resguardos_construccion.md, partes 2, 3, B6, B7, B17, B18, B19, B25, B30, B32; INPUT GOVERNANCE LF — INSTRUCCIONES OPERATIVAS V1, secciones 10, 12 y 13; EKB SEC-007, RLS-001, TEST-RESULT-STATUS-CHILD-COHERENCE-001, LF-AUTOTEST-MASKED-CONTROL-20261120-001.

## Criterio de revisión

Clasificar la obligación antes de evaluar: exigible ahora (alcance autorizado, invariantes presentes o riesgo material), exigible en etapa posterior (indicar hito y condición de activación, sin borrar obligación) o vincular evidencia con otro criterio (no duplicar prueba). N/A mantiene significado vigente: exclusión justificada permitida por contrato. POSTERIOR y VINCULAR son disposiciones de aplicabilidad y evidencia, no nuevos veredictos. No dispensar obligaciones explícitas, no usar diferimiento para aprobar una fuga, carrera o incumplimiento ya existente. Si se desconoce si una obligación indispensable aplica, conservar BLOCKED. El juez emite el juicio de calidad, no controla por sí mismo el cierre del RUN ni autoriza despliegue (B18).

## Matriz de los 27 resultados no favorables

| Criterio | Resultado original | Disposición propuesta | Alcance de acción |
|---|---|---|---|
| DAT-M01.03 — Reutilización | REVIEW | AHORA | Inventario acotado de estructuras relacionadas y comparación de responsabilidad; no búsqueda exhaustiva de toda la BD. |
| DAT-M01.07 — Evolución del modelo | REVIEW | VINCULAR | Compartir evidencia de evolución con V01.06; mantener criterio de diseño y no exigir otra prueba equivalente. |
| DAT-M01.10 — Alternativas y trade-offs | REVIEW | VINCULAR | Documentar alternativas materiales junto al inventario M01.03; no exigir comparación artificial ni nuevo gate. |
| DAT-I01.01 — Identidad y unicidad | BLOCKED | AHORA | Prueba representativa de identidad/código duplicado y control exacto. |
| DAT-I01.03 — Dominios y nulabilidad | BLOCKED | AHORA | Negativos representativos de dominio y nulabilidad, sin combinatoria artificial. |
| DAT-I01.06 — Cambios indirectos | REVIEW | AHORA | Reproducir cambio de nivel del módulo y su interacción concurrente; proteger si se confirma el riesgo. |
| DAT-S01.01 — Aislamiento de datos | BLOCKED | POSTERIOR | Conservar evidencia de denegación actual para clientes; evaluar separación de operadores por negocio al incorporar roles y puertas. No afirmar aislamiento productivo. |
| DAT-S01.03 — Efectividad de RLS | BLOCKED | AHORA | Corregir alcance del marcador read + write; demostrar ACL, RLS y operaciones relevantes por rol/tabla, con mutación específica proporcional. |
| DAT-S01.04 — Rutas indirectas | REVIEW | AHORA | Revisar privilegios efectivos y rutas indirectas que realmente alcancen los objetos nuevos; no auditar todo el sistema. |
| DAT-S01.05 — Separación de autoridad | REVIEW | AHORA | Acotar comentario sobre propietario y TRUNCATE; verificar autoridad actual. Separación del ejecutor futuro se evalúa cuando se habilite. |
| DAT-S01.06 — Protección y exposición | BLOCKED | POSTERIOR | Clasificar contenido y definir exposición antes de cargar datos reales o exponer trazas; mantener tablas cerradas en el lote actual. |
| DAT-V01.02 — Inmutabilidad histórica | BLOCKED | AHORA | Pruebas representativas de mutación de identidades, pasos y composición sellada, UPDATE/DELETE/TRUNCATE según aplique. |
| DAT-V01.05 — Linaje y auditoría | BLOCKED | POSTERIOR | Verificar linaje estructural ahora por DDL; autenticación del actor, eventos de sellado y writer se evalúan al definir contrato de escritura. |
| DAT-V01.06 — Corrección, retiro y recuperación | REVIEW | AHORA | Crear nueva versión y conservar historia. Retiro/recuperación operativa corresponde a ciclo futuro no habilitado. |
| DAT-C01.01 — Pérdida de actualización | BLOCKED | AHORA | Dos editores en competencia; verificar pérdida de actualización y protección coherente con contrato y resguardo 3. |
| DAT-C01.02 — Admisión y unicidad concurrente | BLOCKED | AHORA | Dos altas concurrentes; comprobar numeración y readback. |
| DAT-C01.03 — Invariantes y sellado concurrentes | BLOCKED | AHORA | Competencia sellado/edición en ambos órdenes, con invariantes al final. |
| DAT-C01.04 — Orden de bloqueos | BLOCKED | AHORA | Orden de locks en operaciones existentes, conflictos/deadlock relevantes, no flujos hipotéticos. |
| DAT-C01.06 — Aislamiento y progreso | BLOCKED | AHORA | Aislamiento y esperas de las pruebas actuales, diagnóstico y recuperación. No inventar SLA. |
| DAT-P01.01 — Patrones de acceso | REVIEW | VINCULAR | Evaluar consultas existentes de sellado en P01.02. Consumidores aún no construidos se evalúan en integración. |
| DAT-P01.02 — Índices y planes | BLOCKED | AHORA | EXPLAIN de consultas existentes con fixture documentado; evaluar índice inverso si corresponde. No exigir índice ni umbral arbitrario. |
| DAT-P01.03 — Crecimiento y complejidad | BLOCKED | POSTERIOR | Volumen representativo y crecimiento se verifican cuando se conozca carga; revisar ahora complejidad estructural junto a P01.02. |
| DAT-P01.04 — Costo de escritura | BLOCKED | POSTERIOR | Medición de costo de escritura con volumen y consumidores definidos; revisar costo obvio junto a P01.02. |
| DAT-A01.04 — Instalación autónoma | BLOCKED | AHORA | Autonomía por negocio ya es objetivo aprobado; probar instalación de una sola instancia desde fuente común, con dependencias locales, sin alterar el espejo conjunto. No afirmar que la migración actual acredita autonomía. |
| DAT-A01.05 — Exportación y restauración | BLOCKED | POSTERIOR | Exportar/restaurar identidad e historia antes de certificar portabilidad integral; conservar obligación abierta. |
| DAT-A01.06 — Evolución independiente | BLOCKED | POSTERIOR | Probar evolución independiente al existir una actualización real; revisar diseño actual junto a A01.04. |
| DAT-D01.06 — Operabilidad del cambio | BLOCKED | AHORA | Verificar locks y efectos de DDL sobre dependencias existentes en entorno aislado; no prometer ventana productiva sin autoridad. |

## Verificación de cobertura

- Filas del juicio original: 52.
- Distribución original leída: {'PASS': 22, 'REVIEW': 8, 'BLOCKED': 19, 'N/A': 3}.
- 27/27 REVIEW/BLOCKED incluidos una sola vez: 17 AHORA, 7 POSTERIOR, 3 VINCULAR.
- Se mantienen los 22 PASS y 3 N/A históricos como resultados del documento original, sin recertificar su suficiencia ni vigencia.

## Propuesta de ajuste general del juez

1. Identificar etapa, alcance, autoridad y obligaciones efectivamente asignadas; no inferir madurez solo por el tipo de artefacto.
2. Determinar aplicabilidad y momento de exigibilidad antes del veredicto. Registrar razón y fuente. Si falta información indispensable, conservar bloqueo.
3. Vincular hallazgos a su criterio responsable y reutilizar evidencia en los demás criterios. No contar una obligación dos veces como dos incumplimientos.
4. Conservar los veredictos existentes y su precedencia. Evaluar únicamente obligaciones exigibles; conservar pendientes posteriores con evento de activación. No agregar estados al contrato oficial sin verificar compatibilidad.
5. En el juicio final distinguir defectos demostrados, riesgos, evidencia indispensable faltante y mejoras opcionales. Separar cierre de la evaluación y autorización de uso/despliegue.

## Próximo lote técnico recomendado

Agrupar las 17 obligaciones en cinco paquetes: (1) modelado/inventario e integridad de jerarquía y restricciones; (2) seguridad/ACL/RLS y autoridad; (3) versionado e inmutabilidad; (4) concurrencia real; (5) portabilidad de instalación, planes de consulta y locks de DDL. Cada prueba negativa identifica el control específico, con mutación cuando proceda. El alcance no incluye abrir escritores, modificar núcleo de reglas, alterar Overall ni aplicar migraciones directamente.

Conclusión: el juicio histórico permanece BLOQUEADO; no se han producido nuevas pruebas PG17. La propuesta evita penalizar etapas no construidas sin disminuir el estándar de la etapa presente. No se modificaron GitHub, Supabase ni EKB.
