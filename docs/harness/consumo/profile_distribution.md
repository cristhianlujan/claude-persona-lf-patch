# Distribución de capacidades y métodos

## Contrato de consumo

El consumidor interno con acceso al resolutor R08 consulta la matriz en una transacción de lectura. La selección no concede autoridad de escritura ni ejecución. No se modifica el Router.

```sql
SELECT profile_code,level_code,capability_code,reference,resolved_version,
       method_id,family,coverage,bindings,last_use,resolution_report
FROM private.lf_profile_coverage_v1()
ORDER BY 1,2,3,6;
```

## Entrada y alcance

La fuente es la política habilitada de EJECUCION_PERFIL_LF con comodín y canales del perfil CURRENT. Las filas exactas de skills conservan precedencia. El criterio de skills solo acepta CAPABILITY con etiqueta UNIVERSAL y efecto READ_ONLY. La distribución de capacidades usa el objeto distribution de la misma política sin exigir que exista una skill homónima. Los nuevos perfiles requieren alta de la política por el creador.

- UNIVERSAL aporta transporte gobernado, trazabilidad causal, registro de evidencia y adquisición selectiva para reducir trabajo.
- PROFESIONAL cruza competencias CURRENT con referencias calificadas. VISUAL_DEFINITION y FRONTEND_IMPLEMENTATION consumen VISUAL_EVIDENCE_GATE. Sin correspondencia no se presume una competencia.
- CONTEXTUAL lee qualified_method_portfolio en la revisión resuelta de METHOD_PACK_REGISTRY. Cada objeto aporta method_id, family y compatible_capabilities. El frente de método publica estos datos al calificar. No hay familias precargadas. El consumidor comprueba señales, precondiciones y permisos antes de ejecutar.

## Salida y recuperación

RESUELTA identifica la versión compatible, DISPONIBLE una versión del catálogo sin asignación, SIN_VERSION una capacidad sin versión vigente. SIN_SUSCRIPCION exige reponer la política. FALTA conserva las causas y acciones de R08 en resolution_report. La siguiente lectura vuelve a resolver automáticamente tras la corrección o sucesión compatible. Una ejecución iniciada conserva su enlace mediante R08 con execution_id. Nunca se sustituye el major por el último disponible.

bindings cuenta enlaces históricos. last_use solo acredita pasos STEP_PASS_WITH_EVIDENCE con código y hash del enlace y el mismo método cuando corresponde. NULL indica falta de evidencia atribuible.

## Verificación y retiro

```sql
SELECT profile_code, count(DISTINCT reference) FILTER (WHERE level_code='UNIVERSAL')=4
 AND bool_and(coverage='RESUELTA') FILTER (WHERE level_code IS NOT NULL) AS listo
FROM private.lf_profile_coverage_v1() GROUP BY 1;
```

PG17 reproduce los perfiles y versiones del corte del 21 de diciembre. Se mide antes de insertar y después, se introduce un método ficticio y se retira una versión en la base efímera. Para revertir por Train, deshabilitar solo las filas identificadas con owner://lf/2026-12-21/0951/distribution y verificar que los enlaces históricos y políticas exactas sigan intactos.
