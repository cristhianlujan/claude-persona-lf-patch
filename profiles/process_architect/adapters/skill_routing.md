# Enrutamiento y homologación de capacidades

La búsqueda de catálogo de LF y la revisión del repositorio no localizaron coincidencias registradas para los seis nombres propuestos. Se mantienen como funciones del perfil y los nombres se reservan como propuestas hasta resolver equivalencia, código y autorización de selector.

| Función propuesta | Responsabilidad | Reutilización comprobada o handoff |
|---|---|---|
| Process Designer | Modelo extremo a extremo, actores, BPMN y vínculo a decisiones | Método interno del perfil y `creating-integral-user-stories` como handoff de requisitos trazables si se admite por su propio contrato |
| Flow Designer | Secuencia, estados, eventos, rutas alternativas y fallback | Método interno del perfil. Backend recibe contrato de implementación e integraciones |
| Process Evaluator | Evaluar coherencia, excepciones, autoridad y riesgos como productor | Rúbrica local y handoff independiente a `PERFIL-QUALITY-PACK` |
| Process Simulator | Pruebas reproducibles de escenarios y análisis de resultados | Método interno con fixtures; ejecución real solo por sandbox y herramienta autorizados |
| Object Promoter | Preparar decisión de promoción con evidencia y dependencias | Handoff a la operación oficial aplicable y al dueño. Capacidad de promoción del perfil bloqueada |
| Change Manager | Impacto, adopción, compatibilidad, reversión y aprendizaje | `PROGRAMMING_ANALYSIS_LF` para impacto técnico, ACT-0046 para señal de aprendizaje y Reparador Sistémico para causa transversal, según elegibilidad |

El perfil mantiene un solo responsable funcional. La skill `orquestador_pipeline_lf` conserva su alcance propio de ingesta de conocimiento; este perfil no la convierte en motor genérico. Toda selección requiere confirmar catálogo, ámbito, fuente, canal y resultado de admisión.
