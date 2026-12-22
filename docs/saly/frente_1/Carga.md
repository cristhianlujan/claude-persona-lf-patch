# Carga masiva de empleados

**Decisión de fila del 22 de diciembre** · Se aprueba o se rechaza el registro con todos sus motivos. Una fila inválida no impide revisar las demás. La autorización de la solicitud y el procesamiento bancario o laboral tienen ciclos distintos.

## Conciliación de fuentes

[CMO.csv](CMO.csv) identifica cada código una vez. La columna de delta reproduce la comparación histórica de Procesos #6517. La disposición indica qué hacer ahora. Por ejemplo, conservar un texto de #5000 que aún no existe en el Núcleo sigue siendo un alta.

| Procedencia | Reutilizar | Revisar | Alta | Fuera del conjunto |
|---|---:|---:|---:|---:|
| 26 candidatas de Supabase, versión 1 | 12 | 10 de #5000 y 3 adicionales | 0 | 010 |
| Nuevas de #5000 | 0 | 0 | 31 | 030 nunca se creó |
| Total objetivo | 12 | 13 | 31 | 2 decisiones documentadas |

Las 26 son candidatas sin fecha exigible. Verifiqué los diez hashes de versión anterior de #5000. El borrador aporta 41 paquetes con 82 pruebas de origen. La matriz #6517 ajustó 18 textos de esos paquetes y propuso además v2 para 005, 011 y 013. El cambio de resultado de fila va después de esos 21 ajustes. El código 010 sigue en la base hasta que se decida su retiro por la ruta competente. La información bancaria pertenece a Onboarding. No crear 030 ni duplicar 058 en Carga.

## Resultado

Aplicar todos los controles pertinentes antes de producir la decisión. Por cada motivo incluir fila, campo, código, explicación y corrección. Si falta una fuente que impide evaluar un control material, identificar qué verificación falta y rechazar sin inventar el valor ni atribuir el fallo al trabajador. Conservar las demás causas demostrables.

| Resultado terminal | Acción y efecto |
|---|---|
| APROBADO | Alta, actualización de campos autorizados o sin cambios. Solo las dos primeras producen una operación para confirmar. |
| RECHAZADO | Una o más causas, sin escritura. Una reactivación ajena a la carga se deriva por separado a Onboarding. La derivación no constituye un tercer resultado. |

Recibidas = aprobadas + rechazadas. Aprobadas = altas + actualizaciones + sin cambios. Contar una vez la fila con varios motivos. Si el archivo no se puede abrir, devolver el error del archivo y no inventar totales. Si dos filas repiten documento dentro de la empresa y el tipo, rechazar ambas y seguir con los documentos independientes.

**Ejemplo de aceptación** · Se reciben seis filas. Una alta, una actualización y una sin cambios suman tres aprobadas. Dos documentos repetidos y una fila con correo inválido, DNI incompleto y sueldo faltante en modalidad porcentual suman tres rechazadas y cinco motivos. Enviar solo dos filas a confirmación. El Excel de errores conserva los cinco motivos, sin exponer otra empresa ni incluir la fila sin cambios.

## Recorrido y pantallas

| Pantalla y referencia de Procesos | Qué ve y puede hacer el usuario | Prueba de salida |
|---|---|---|
| Preparar · C_ELEGIR | Seleccionar empresa autorizada, plantilla nacional con DNI o extranjera y excepciones. Mostrar versión, instrucciones y columnas derivadas de configuración. | Sin banco, CCI ni cuenta. La empresa no reescribe datos de identidad. |
| Subir · C_RECEPCION | Mostrar nombre, tamaño e integridad. Corregir formato o retomar el mismo envío interrumpido. | Una huella y una carga por intento lógico. Un archivo corregido inicia otra carga. |
| Revisar · C_VALIDAR y C_CLASIFICAR | Mostrar dos totales, filtros, todos los motivos y descarga. Distinguir el contacto inicial del ya validado. | Un vínculo activo en otra empresa o baja temporal excluyente bloquea solo esa fila. Sin revelar la empresa. |
| Confirmar · C_CONFIRMAR | Mostrar número de cambios efectivos y permitir volver. Si todo está al día, explicarlo. Si solo hay errores, ofrecer corrección. | Cero operaciones implica cero solicitudes. Se sella empresa, huella, configuración, filas y conteos. |
| Autorizar · A_SELLAR, A_INGRESO, A_ESPERA | El preparador con permiso CHECKER confirma expresamente en ventana y se conservan dos eventos. Solo MAKER requiere un CHECKER de la empresa. Rechazo exige motivo y confirmación. | Caducidad o rechazo sin impacto. No editar una solicitud sellada. Corregir por nueva carga cuando corresponda. |
| Procesar · P_IMPACTO, P_RECUPERA, P_CIERRE | Mostrar progreso persistido y permitir volver. Revalidar exclusividad antes de aplicar. | Reintentar únicamente sublotes no confirmados con la misma identidad. Un recibo incierto requiere conciliación antes de repetir. |
| Historial · H_CONSULTA | Filtrar por empresa, rango y carga. Ver actor, decisión, cantidades y descargas autorizadas. | Separar resultado inicial de impacto posterior. Historial de consulta, sin otra ejecución. |

### Plantilla económica

Porcentaje general pide sueldo. Individual agrega porcentaje. Monto fijo general no agrega columnas y el individual pide monto asignado. Al combinar porcentaje con tope, partir de la variante porcentual y añadir monto máximo solo para tope individual. Son ocho combinaciones. No duplicar parámetros generales ni añadir columnas por la curva de liberación. RGL calcula el menor entre sueldo por porcentaje y tope antes del devengo. Con S/ 3000, 20 % y S/ 450 el límite es S/ 450.

L07 §6 propone hasta 10 000 filas, sublotes de 1000, tres reintentos adicionales, vencimiento a 48 horas y avisos a 24 y 6 horas. Son parámetros pendientes de lectura operativa. No representan SLA ni autorizan configurar el servicio.

## Relaciones y vacíos

[Dependencias.csv](Dependencias.csv) contiene 68 referencias normativas candidatas, 30 entregas entre etapas, 12 de contexto y 11 externas. Solo las primeras se evalúan como prerrequisitos de vigencia. Ocho niveles internos. Contrastar ONB-003, 004, 018, 028 y 049 antes de cambiar una dependencia. No alterar las dependencias de una revisión si la ruta solo permite conservarlas.

- **Identidad** · Si el modelo de excepción trae un documento no cubierto, ¿qué catálogo y fuente autoritativa resuelven nombre, nacimiento y formato? Hasta resolverlo se rechaza la fila con la causa y la vía de corrección.
- **Reactivación** · Una baja definitiva vuelve por otra empresa. La propuesta devuelve RECHAZADO para esa carga y permite iniciar Onboarding aparte. Confirmar quién recibe la derivación y qué evidencia necesita antes de un nuevo vínculo.
- **Concurrencia** · Dos empresas intentan activar la misma identidad. El hecho histórico de 058 solo mira ACTIVO. Debe acreditarse la baja temporal excluyente y la comprobación atómica al aplicar. No prometer exclusividad desde el archivo.
- **Configuración** · Si cambia el tope entre revisión y ejecución, no recalcular en silencio. Identificar la versión discrepante y pedir nueva validación. Pendiente la fuente de configuración RGL por empresa.
