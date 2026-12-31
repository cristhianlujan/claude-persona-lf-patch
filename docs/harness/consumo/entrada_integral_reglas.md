# Entrada para el desarrollo integral de reglas

Estado en #6045 · N/T04 · en espera. Este diagnóstico separa la revisión de fuentes públicas de la ejecución del piloto. No contiene material privado del negocio ni habilita cambios de reglas.

## Qué falta antes de implementar

1. Recuperar la operación propietaria, su revisión, padre, cursor y revisión de paso desde la admisión vigente. La evaluación PG17 de fuentes públicas solo admite esas fuentes. No transferir su execution_id al piloto. Conservar ZERO_COST_ONLY.
2. Pedir al transporte autenticado la necesidad y firma compatibles con ese consumidor. La fuente `private.lf_capability_interface_discovery_v1` deriva el ámbito de la ejecución. Pasar su respuesta intacta a [discover_from_readback](../../../sandbox/lf_contract_gate_test/transversal_assets/capability_selector/interface_catalog_v1.py). Una lista de manifiestos, una coincidencia de nombre y una activación histórica no acreditan el vínculo. Ante UNDETERMINED recuperar la fuente y el binding por la misma vía. Verificar admisión y pin antes de consumir.
3. Leer [Input Governance](../../input-governance/README.md) desde programacion.contratos (37, 39 y 42, version_id 19). Verificar revisión y huella actuales antes de usar snapshots. Usar `fn_input_readiness_run_is_current` solo con el run acreditado para el objeto. Para un módulo sin vínculo a pantalla, queda pendiente la entrada de módulo. No sustituir por una pantalla de otro alcance ni declarar vigencia por ausencia de resultados.
4. Exigir inventario normativo por instancia, nodo, fecha, versión y huella. Conservar la procedencia y el responsable de cada obligación. Un grupo UNBOUND queda pendiente de vincular con productores y hechos de la ocurrencia. Las familias observadas en las reglas no determinan qué familias son obligatorias.

## Orden de consumo una vez acreditada la entrada

Resolver primero [mapa y contratos publicados](modulos_como_datos.md) por módulo y versión del registro propietario, incluidos los que entregan otros módulos. Expandir hacia contrapartes después de fijar esas aristas. Recuperar reglas efectivas con nucleo_reglas_efectivas_v1, sin omitir las heredadas. Separar referencias vecinas de obligaciones aplicables. D06 solo puede distribuir trabajos con independencia, presupuesto y ausencia de conflicto comprobados.

| Dimensión propuesta | Fuente que contrastar | Si falta respaldo |
|---|---|---|
| Alcance y herencia | nucleo_nodos, nucleo_aplicaciones y reglas efectivas | Resolver nodo y conflictos |
| Familias obligatorias | Inventario aplicable y nucleo_familias | Recuperar obligación y autoridad |
| Jerarquía de procesos | Nodo, padre y operaciones documentadas | Identificar operaciones faltantes |
| Dependencias | nucleo_modulo_contratos y nucleo_relaciones | Conservar hipótesis por contrastar |
| Metadatos | Versión, ficha y vocabulario de familia | Reconciliar etiquetas y hechos |
| Estados y transiciones | Condiciones y efectos vigentes | Pedir fuente de transición |
| Temporalidad | Vigencia, exigibilidad y plazos | Fijar fecha y límites |
| Roles y permisos | Actores y autoridad de cada regla | Resolver permiso por operación |
| Restricciones y parámetros | nucleo_parametros y configuración referenciada | Resolver referencia y unidad |
| Integridad de datos | nucleo_hechos y objeto propio del mapa | Verificar dueño y contrato |
| Excepciones e invariantes | Condición, casuística y prueba por hecho | Derivar contrario, excepción y frontera |
| Cambios y versiones | Inventarios acreditados anterior y actual | Recuperar ambos pines |

La tabla orienta la búsqueda. Registrar para cada dimensión la decisión, fundamento y referencia del caso real. Distinguir falta de decisión, no aplicabilidad justificada y obligación diferida. No eliminar pendientes. Reutilizar incremental de skills/programming_analysis/runtime/entregar.py sobre inventarios compatibles, sin generar fichas. Contrastar además cambios de familia, nodo y modo que conservan el hash de versión.

## Límite de la acreditación

Conservar la unión de hallazgos con todas sus procedencias. La intersección muestra coincidencias y la diferencia con el inventario exigible muestra faltantes. Unificar solo duplicados exactos. Conservar versiones contradictorias como fallos y contrastar el conjunto vigente antes y después.

Reutilizar [revisión previa](proponer_una_regla.md) de #8567 y la extensión candidata de #8602 en f512c9e48975744e0775822480fbdda8ef3e9997. LISTA individual no acredita cobertura integral. Un plan no acredita ejecución. Cada prueba requiere su fuente y, si corresponde, resultado observado. [ValidationReport y run_layers](../../../sandbox/lf_contract_gate_test/transversal_assets/validation_report/README.md) deben acumular los fallos por dominio con corrección. Validar evidencia tipada con G05 contra el registro activo. Los esquemas de solicitud y recibo de regla no sustituyen evidencia del diagnóstico.

Solo tras superar esa capa, contrastar las dependencias inferidas con evidencia y análisis semántico y consumir el juez vigente del paso 70. Recuperar por [D06/D07](carril_harness.md) la misma ejecución y cursor con pines intactos. Separar tiempo, consumo y cobertura observados de mediciones ausentes. Un PASE de fuentes o la salida de un sandbox desechable no acredita la reanudación del piloto.
