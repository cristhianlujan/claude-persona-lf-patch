# SALY B2B · Frente 1 · 22 de diciembre de 2026

**Expediente candidato para revisión documental.** La decisión del dueño del 22/12 a la 01:14 de Lima prevalece sobre cualquier categoría histórica de fila. El ajuste de la 01:20 limita esta entrega a Carga masiva y Login. Sin escritura en Supabase, cambios web, alta de reglas ni publicación.

| Pregunta | Evidencia |
|---|---|
| ¿Qué se conserva y qué falta? | [Carga masiva](Carga.md) · [56 reglas y dos exclusiones](CMO.csv) · [121 relaciones](Dependencias.csv) |
| ¿Qué se propondría por datos? | [44 fichas de trabajo](Altas.json) · 31 nuevas y 13 revisiones |
| ¿Qué devolvió Quality Pack? | [Resolución de Login](Login.md) · [41 contratos y 22 pruebas planeadas](Login.json) |
| ¿Qué cambia para cada fuente? | [345 átomos](Hechos.csv) · [559 casos LF](Casos.csv) · [375 pruebas abstractas](Pruebas.csv) · [60 rutas](Rutas.csv) |
| ¿Qué versión reviso? | [Huellas del conjunto](SHA256SUMS) · ejecutar `sha256sum -c SHA256SUMS` en esta carpeta |

## Fuentes y precedencia

1. [L07 de Carga masiva](https://docs.google.com/document/d/1TSlpvJu0UtZwCA0u45PrC_gD_50QZoTbXe02857k6Zw/edit). El nombre externo aún menciona v0.1. La portada interna identifica el documento maestro v0.2 del 18/12. Secciones 1–7 para revisión. Anexo v0.1 solo histórico. Conformidades 01–06 y 03A antes del texto de base.
2. Lectura del 22/12 de saly.nucleo_reglas y saly.nucleo_regla_versiones, familia CARGA_MASIVA. Las huellas por fila en CMO son de versión. [#5000](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/5000) es un borrador. [Paquetes exactos](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/e0468cc6b76d063cfb08e22d8e2c5fde5e0e8202/supabase/migrations/20261201125500_lf_saly_nucleo_cmo_cierre_v2.sql). No ejecutar la migración como parte de este expediente.
3. Procesos SALY [#6517](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6517) aporta el mapa de responsables y dependencias. [#6515](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6515) separa fila, solicitud e impacto. Login usa [#6483](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6483) y la devolución de [#6496](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6496). Se reutilizan sus resultados ya completados. No se inició otra corrida ni se atribuye al perfil el juicio de esta nueva revisión.
4. [Decisiones D01–D08 del dueño](https://drive.google.com/open?id=1Gu7F-a1I2kHTQyReaG4Ydd8Z0EDYiIztfYvdQDsdcMs), respaldo de Lote 18 en el expediente Login. Se mantienen esas ocho decisiones y se adaptan solo los alcances identificados. Los identificadores A01–A41 son internos al documento. No crear 41 clones de las 75 fuentes LF.

### Corte de evidencia

Los cuatro resultados corresponden a ejecuciones SALY COMPLETED 11/11. SHA-256 de raw_output_sha256 en execute_profile. La huella de un resultado registrado no es la de su ZIP.

| Ejecución | Huella |
|---|---|
| EXEC-PROFILE-GATE2-11999D14FC2E47DA85E235F6 | `553fd905f9e73ec97813be20701efb6dfa0eca6aa3756585fd6179fbbf4b342b` |
| EXEC-PROFILE-GATE2-5EE1EAE9044A4DCCE35E2587 | `a32976aa12a80124fa3d5d00814791ce3cd92f03b6ca19d8935dca3fca53fe98` |
| EXEC-PROFILE-GATE2-7FB689D2E5DFD83B352253B5 | `e512bc447c054c762e41b08ab19f09a24aa1c76b4de65b2bf86ee9107b878a00` |
| EXEC-PROFILE-GATE2-E0639E84694D1108C9B7167C | `e6d70f00befede9f38cda64f03a2099638574756f1fde378b5bbefea263bf8df` |

- El ZIP inicial de Login revisado por Quality Pack tiene SHA-256 `473066fd4801fafd890e97316decc3afb234a83b10519f28ef9d224efa58cc1a`.
- El ZIP documental SALY_Login_B2B_Reparacion_Candidatos_v3_Evidencia_20261221.zip tiene SHA-256 `1174f1fdd6e315f931cfe158fd08e76dce8eefbdbd3bd536d64e8bd13358d44d`. Su validación local no reemplaza el dictamen. Se utilizaron las matrices repair_v3, sin ejecutar scripts del ZIP. La entrega actual se identifica por SHA256SUMS y el commit de este PR. No mezclar sus pruebas con el RAW original.

## Preparación para la ruta de datos

Referencia candidata [#6588, revisión efc8c967](https://github.com/cristhianlujan/claude-persona-lf-patch/blob/efc8c96776f2555bcab7bd139f23ae9ce7066f85/docs/harness/consumo/reglas_como_datos.md). El JSON adjunto es inventario documental y no un Issue enviable.

1. Seleccionar por nivel y código. Validar el nodo y su ámbito, incluyendo EMPRESAS para 058, antes de asociar catálogo. Consultar de nuevo las altas faltantes. Las familias AUTORIZACIONES_EMPRESAS y VINCULO_LABORAL, la autoridad de #5000 y sus 42 hechos se citan como candidatos. No volver a crear CARGA_MASIVA. Adjuntar la autoridad una sola vez en el primer registro aplicable, si falta. Ante fallo de esa fila, revisar qué altas se revirtieron antes de seguir.
2. Cada fila se propone con negocio saly. En alta, versión esperada 0 y hash nulo. Para las 13 revisiones el identificador PENDIENTE_HASH_PAQUETE requiere el hash de paquete obtenido de la puerta autorizada. La lectura directa de la función no estuvo permitida. No copiar el hash de versión en su lugar. En 005, 011 y 013 completar AST, ficha y pruebas de origen. En todas, comprobar el proponente original, la autoridad de los ajustes posteriores y los hechos antes de sustituir el borrador.
3. Los 82 vectores de #5000 comprueban lógica de origen, no la semántica nueva. Añadir los ejemplos de Carga y verificar los datos que alimentan cada hecho. Si faltan productores, pruebas o dependencias, devolver el código, causa y acción. No presentar un hecho agregado como implementación de un validador.
4. Solo en una operación futura autorizada, preparar sobres LF_NUCLEO_RULE_REQUEST_V1 de un negocio con la lista reglas. Separar por tamaño antes de 60 000 caracteres y 65 536 bytes. Conservar posición y recibo individual, negocio, versión y hash. Una fila fallida no anula las demás. Releer la candidata y aplicar G05 antes de cualquier juicio. Este paquete termina en revisión de propuestas.

Para Login faltan enlaces de hechos a productores de SALY y correspondencia con el catálogo vigente. Mantener las referencias de Login.json sin inventar códigos de alta. Las preguntas con ejemplo de Carga y Login se dirigen al dueño únicamente si el catálogo competente no las resuelve.
