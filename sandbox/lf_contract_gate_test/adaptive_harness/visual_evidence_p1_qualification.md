# P1 · Calificación del transporte visual externo
Estado: diagnóstico y candidato de prueba, sin activación. Referencias públicas #8461/#8462, seguimiento #8473, plan maestro #6045. No material de negocio privado en este documento.

## Contrato existente y frontera
- Autoridad: POL-LF-SOURCE-RESOLUTION v1.4, SHA 5fab0c7fec2d7cc88fa13a54db8dfd15c8b7e008b381364f69c707a3675aae46. Supabase decide estado, reglas y permisos; IMAGE_ASSET es solo soporte visual con vínculo explícito. Los resolvedores activos son LF_GITHUB_SOURCE_READBACK_V1 y LF_SUPABASE_READBACK_V1; el esquema Figma no está admitido.
- #7902 permite recuperar material privado (salida o evaluación de perfil) con identidad de repositorio, dueño, commit, ruta y SHA-256, no certificar el proveedor visual. #7907/#8272 leen recibos de pasos admitidos y reglas publicadas; la proyección LF_REVIEWED_EXECUTION_STEP_V1 solo contiene huella de candidato, no huella de imagen ni revisión del proveedor.
- #6313 Transporte D deduplica contenido idéntico admitido dentro de una invocación y reconstruye bytes; no es caché de autorización entre ejecuciones. No modificar GOV-037 ni añadir un lector visual al validador de perfil.

## Procedimiento propuesto para SALY, no habilitado todavía
1. Recuperar la identidad de la versión exacta y de cada nodo por una fuente autorizada del proveedor. Obtener bytes originales de la revisión con dimensiones y huella recalculada. Una lectura del nodo actual o una captura sin versión no demuestra la revisión histórica.
2. Resolver el binding de IMAGE_ASSET y la autoridad de producción por los contratos existentes de fuente y ledger; si no existe, dejar BLOCKED y solicitar homologación del productor por su vía competente (sin crear otro router o lector). No aceptar evidencia ni hash suministrados por RAW como prueba.
3. Transportar por referencia mediante el portador privado existente y conservar la identidad del productor, revisión, hash y recibo. Validar permisos y propósito de cada consumidor al admitirlo; la identidad de GitHub solo acredita almacenamiento, no el proveedor original.
4. Usar lector común y Transporte D cuando resulte compatible y reduzca costo, conservando recibo por ejecución. Diferenciar el hash del artefacto visual de la huella del recibo y del output del paso. Nunca reemplazar la revisión por la última disponible ni heredar autorización.
5. G05 primero; posteriormente juez actual evalúa utilidad/interpretación visual. Repetir en Quality y otro perfil compatible, conservando el resultado anterior y los pendientes de producto. No ejecutar casos de negocio en este PR.

## Calificación aislada y límites
Pruebas existentes ampliadas en test_native_receipt_reader.py: ambos resolvedores rechazan URI no admitida, ausencia y contenido alterado; recuperan la huella del paso histórico sin afirmar su equivalencia con huella visual. Transporte D reconstruye dos recibos sintéticos distintos de contenido igual con una sola entrada y rechaza corrupción. La prueba no representa llamadas al proveedor, permisos reales, lectura entre ejecuciones o revisión vigente de Figma. Se requiere test positivo real con revisión y binding verificados, más negativos de revisión anterior, permiso revocado, negocio ajeno y manipulación antes de acreditar el cierre. Scope PUBLIC_SOURCE_SANDBOX_NON_EFFECT: ningún efecto ni permiso nuevo.

## Criterios del juicio actual (contrato del carrier)
- Ambos lectores rechazan fuente no admitida, ausente o alterada; GOV-037 intacto.
- Recibo de paso no acredita captura visual; falta productor/revisión/huella/binding.
- D reconstruye dos recibos con material admitido idéntico y rechaza corrupción; sin autoridad.
- P1 en plan; regresión sintética, sin Router, publicación, perfiles ni intervención #8308.

Los criterios se limitan a 100 caracteres según prepare_steps del portador actual. El juicio califica estos límites, no habilita el consumo ni sustituye la prueba autenticada del productor.


## Continuidad P1 — productor UI, candidato aislado

La salida V6 de UI Architect es una especificación, no una captura acreditada. El sobre existente NON_RENDER admite procedencia, pero no declara la obligación de producir evidencia exacta al afirmar una revisión visual externa. El dictamen histórico vincula un resultado UX anterior; no se reetiqueta como salida UI. Se añade un candidato diffs contra cuatro fuentes reales del pack, exclusivamente aplicado en copia temporal por la regresión existente `test_native_receipt_reader.py`. No se escribe `profiles/**` en esta etapa: la ruta ACTUALIZACION_PERFIL_LF exige binding previo del Reparador, y no se interviene #8308. Reusar `dimension_answers.VISUAL`, el sobre existente, los campos de POL-LF-SOURCE-RESOLUTION, los lectores existentes y el portador privado. El validador existente rechaza ubicaciones Figma/privadas como pruebas de VISUAL DEFINIDA y el filtro Composer impide la fuga de esas ubicaciones; una FALTA honesta no certifica una captura. Prueba de especificación anterior, rechazos de fuente directa aun con hash declarado, FALTA y no fuga. La proyección efectiva de SKILL.md se mide con RepositoryBindings: 11.984/12.000 caracteres; se mantiene el presupuesto actual. Sin cambio de esquema, permisos ni transporte. Esta calificación es de preparación del origen; un caso positivo visual real sigue pendiente de exportación autenticada, binding del productor, lectura efectiva y transición gobernada.

### Criterios de evaluación del candidato
- El contrato UI distingue especificación y prueba visual; reutiliza campos de la política vigente.
- Validador UI rechaza URI Figma/privada como evidencia; FALTA no acredita una imagen.
- V6 anterior pasa y Composer excluye origen privado; no se modifica el perfil operativo.
- El lector común mantiene GOV-037; no hay prueba autenticada, permiso nuevo ni publicación.

## Lote independiente · catálogo y frontera de lectura por consumidor

Readback de solo lectura de `public.v_lf_fuente_operativa_busqueda` (29/12/2026): tres registros IMAGE_ASSET en el catálogo, 3/3 con checksum SHA-256 de formato válido, referencias de almacenamiento estructuradas y source_governance; 0 registros SALY Home con esa clasificación. El checksum registrado no demuestra los bytes ni permiso de uso. No se leyó contenido privado de otros negocios. La capacidad existente VISUAL_EVIDENCE_GATE v1.0.0 está READ_ONLY, runtime NO_HABILITADO y carrier NOT_CUTOVER; no usar como ruta alternativa ni habilitarla en este frente. La regla existente SOURCE_AUTHORITY_RESOLUTION exige binding en Supabase para el apoyo visual y source_artifact_ref, source_image_sha256 y source_dimensions en EVALUATE_EXISTING/REMEDIATE_EXISTING. No convertir una URL Figma en fuente operativa.

El lector nativo `resolved_evidence` acepta solo contenido UTF-8 de readers autorizados, y deduplica referencias exactas por invocación; el resolvedor de Quality/Linaje admite proyecciones de pasos y reglas específicas y GitHub del mismo repo, no PNG privado ni IMAGE_ASSET arbitrario. Por tanto transportar una referencia de recibo tipado por el carril existente, no los bytes binarios al lector de texto. El recibo de contexto con una referencia al activo no es el recibo de la captura. La regresión independiente cuenta invocaciones reales del lector sobre dos consumidores sintéticos y prueba 1 lectura de cada referencia duplicada por invocación, reautorización al cambiar de ejecución, rechazo de un IMAGE_ASSET no proyectado y de datos binarios entregados por el reader de texto. D permanece deduplicación de contenido admitido; no caché de permisos ni garantía de una sola consulta física entre ejecuciones. El pase de estas pruebas no homologa Figma ni demuestra permisos de producción.

Para SALY Home V4.1, no sustituir las 22 comprobaciones (11 claro/11 noche) por el dictamen UX V4; conservar las observaciones de scroll y selector separadas de pruebas reales de interacción y accesibilidad. La interfaz MCP de screenshot no acepta un parámetro de revisión histórica; una nueva captura sin pin no acredita el original. Necesitamos recibo autorizado de exportación exacta de ambas secciones y sus estados, enlazado a la revisión y productor competente, más binding de la fuente oficial. El caso positivo real y la prueba de revocación de permiso siguen abiertos; no crear una ruta para saltarlos.
