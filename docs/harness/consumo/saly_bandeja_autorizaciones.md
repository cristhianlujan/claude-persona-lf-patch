# SALY · Bandeja de autorizaciones

Paquete funcional candidato para EMPRESAS. Responsable del contrato de cada solicitud, su proceso de origen. El frente 3 documenta el acceso transversal. R2 coteja los datos antes de proponerlos mediante #6588. Publicación reservada al dueño.

## Fuentes y límites

- [Home B2B L01, decisión final HOME-D02 opción B y HOME-D06](https://docs.google.com/document/d/1oYXtZyq3wrFxWx3w5P8Xo0YSX27SYOogWYFZ5lCSBpg/edit?usp=drivesdk). El dueño eligió un acceso central con vistas separadas. La propuesta anterior del mismo documento queda como antecedente. La decisión no define rutas ni permisos técnicos.
- [L07, documento maestro v0.2](https://docs.google.com/document/d/1TSlpvJu0UtZwCA0u45PrC_gD_50QZoTbXe02857k6Zw/edit?usp=drivesdk), CMO-018 a 023 y D-CM-07. Aplicabilidad exclusiva a carga masiva, a reconciliar con #6617. El estado de candidata no equivale a vigencia.
- [Autorizaciones de carga v0.1](https://drive.google.com/file/d/1B0-mSzV-3IqZH4LweNgBp1eTFkmdeYhs/view?usp=drivesdk). Prototipo con selector de empresa y perfiles simulados. No prueba que existan permisos en producción ni determina el comportamiento de RR. HH.

## Contrato de consulta y acción propuesto

Entrada de consulta por actor, corporación, empresa o conjunto autorizado y tipo de proceso. Salida por vista con origen, referencia, estado del proceso, fecha, plazo aplicable y acciones permitidas. No mezclar conteos entre ámbitos. La acción añade referencia de solicitud, versión leída, decisión y motivo. Devolver recibo del proceso o todos los motivos de observación sin aplicar parcialmente una decisión.

1. Resolver permisos efectivos para el ámbito elegido. Mostrar solo vistas habilitadas. Diferenciar ausencia de permiso, lista vacía y fuente no disponible.
2. Abrir la vista del proceso. En consolidado mostrar la empresa de origen en fila y detalle. Al cambiar de ámbito descartar selección y volver a consultar.
3. Contrastar estado, versión, autoridad y plazo con la fuente antes de derivar la decisión. Ante diferencias, conservar la evidencia y devolver los motivos. Una respuesta incierta se concilia por referencia antes de cualquier repetición.
4. El proceso de origen decide, registra actor, empresa, estado anterior y resultado. La bandeja vuelve a leer el recibo. Aprobación e impacto son eventos distintos.
5. Para carga, L07 propone cancelar automáticamente a las 48 horas sin autorización (CMO-023). Fuera de carga, excluir de la propuesta operativa cualquier circuito sin plazo y acción automática definidos.

## Datos para R2 y aceptación documental

| Familia propuesta | Hechos y condición | Resultado a contrastar | Caso que debe detectar un error |
|---|---|---|---|
| Acceso transversal · HOME-D02 | Proceso y permisos efectivos | Una entrada de menú, vistas y contratos separados | CHECKER de carga intenta resolver excepción de extranjeros |
| Ámbito · HOME-D06 | Empresas autorizadas y empresa de origen | Limitar listado, detalle y acción al mismo ámbito | Un actor con A y B abre un enlace de C |
| Carga · referencias CMO-018/019 | CHECKER efectivo según política | Remitir autoaprobación y auditoría a carga | La vista común intenta aprobar al abrir el detalle |
| Carga · CMO-020/021/022/023 | Sin CHECKER efectivo al registrar | Conservar pendiente hasta decisión autorizada o cancelación automática a las 48 h. Si falta perfil, empresa contacta a SALY | MAKER sin permiso intenta aprobar o reabrir una solicitud caducada |
| Excepciones RR. HH. · HOME-D02 | Tipo extranjero o excepción | Resolver solo con su propia autoridad y ciclo | Se copia el plazo o la autoaprobación de carga |

Nodo candidato Autorizaciones, con referencias a las familias de origen. Conservar vocabulario de estado por proceso. Verificar equivalencias antes del alta para evitar duplicar CMO. Casos propuestos, sin prueba operativa ni dictamen de reglas.

## Pantallas y decisiones abiertas

Menú Autorizaciones → vista por proceso → detalle con origen y motivos → resultado con referencia. Sin cambios web. Definir con el dueño quién resuelve una excepción de extranjero si el mismo actor creó la solicitud, qué vencimiento y acción automática aplican si nadie interviene y qué mostrar si una empresa de la corporación pierde conexión. Ejemplo de este último caso, A respondió y B no respondió. Mostrar cero en B falsearía el consolidado.

Medir por proceso las solicitudes sin recibo y las diferencias de estado tras decidir. Para revertir, retirar la propuesta y conservar la fuente, los contratos y el historial. Sin ejecución financiera ni escrituras en SALY.
