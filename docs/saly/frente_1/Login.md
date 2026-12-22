# Login B2B · corrección documental para Quality Pack

**Resultado solicitado al revisor** · Revaluar las seis observaciones de [#6496](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6496) sobre este conjunto. Se conserva el retorno a corrección hasta un nuevo dictamen. Procesos 7FB689D2 y Quality Pack E0639E84 completaron 11/11. Esa finalización acredita la entrega de sus dictámenes.

## Qué cambia

| Hallazgo de Quality Pack | Resolución propuesta | Comprobación |
|---|---|---|
| Exclusividad de decisiones | Separar admisión, comparación, destino, concurrencia de sesión y confirmación del cambio | [Rutas.csv](Rutas.csv) y tabla de decisiones |
| Ciclo de contraseña de un solo uso | Vincular explícitamente S22D-C01 con A27 y A29 en ambas operaciones, separar entrega de consumo | Reenvío, expiración, cuota, concurrencia y contingencia |
| Diferencias de autoridad | D01–D08 conservadas. A18 registra entregas y A34 cubre toda la sesión y la recuperación | El usuario puede cerrar su sesión sin borrar confianza. Cambiar la contraseña sí revoca confianza |
| Trazabilidad atómica | [Hechos.csv](Hechos.csv) identifica versión, hash LF, ruta de cada átomo, ámbito, cláusulas y límites. [Casos.csv](Casos.csv) conserva los 559 ordinales | S22V-C01 → A02.V03, S7-C09 → A26.V04 y S22D-C01 → A27.V01/V03. Comprobar también el índice inverso en [Login.json](Login.json) |
| Lecturas inconsistentes | Un inventario con huellas por archivo separa la entrega original del candidato corregido | [Fuentes y versiones](README.md) y SHA256SUMS |
| Procedencia GOV-037 | Separar la huella del registro Supabase de la del archivo. No atribuir al proveedor Git la lectura del registro | Abierto hasta que el proveedor autorizado resuelva ejecución, recibo y RAW. No hay certificación técnica |

## Decisiones y pantallas

En cada punto resolver un evento y una revisión del estado del servidor. Solo una transición puede ser válida. Si faltan hechos, ninguna rama resulta aplicable o coinciden dos, detener el efecto, recargar el estado y remitir la contradicción. DENY_HOLD en las pruebas designa esta denegación sin efecto. No crea un estado intermedio de un registro de empleados.

| Superficie | Regla y productor | Resultado observable |
|---|---|---|
| Acceso · A04–A14 | ADMIT lee bloqueo y autorización de intento. CREDENTIAL compara una vez en servidor | Bloqueo previo impide comparar. Credencial incorrecta confirmada suma una vez por evento. Fallo técnico no suma. Mensaje uniforme sin revelar cuenta |
| Verificación · A15–A19, A27, A29 | Política central decide MFA para toda persona, incluidos administradores. El servicio OTP vincula sujeto, operación y desafío | Verificación correcta consume una vez. Solo MFA permite seguir a permisos. Recuperación emite exclusivamente autorización temporal |
| Permisos y empresa · A01–A03 | Identidad única, permisos por portal, empresa dentro del conjunto autorizado por servidor | Confirmar el cambio y recalcular menú, permisos y alertas. Un identificador de URL no concede alcance |
| Destino · A03 | Si la ruta pedida es permitida se usa. Solo si es improcedente y hay alternativa canónica autorizada se usa esa alternativa | Validar nuevamente el destino efectivo. Sin alternativa válida no hay navegación. Un enlace ajeno nunca hereda el permiso de Home |
| Recuperación · A20–A30 | Respuesta inicial uniforme. Servidor emite PASSWORD_UPDATE_ONLY tras OTP, ligado a sujeto y operación, opaco y de un uso | Vigencia inicial 600 segundos parametrizables. Recargar no amplía el plazo. Expiración reinicia recuperación. El permiso no abre Home |
| Cambio de clave · A25–A26 | D07 usa política común AUTH.PASSWORD_*, confirmación exacta y rechazo de secretos comprometidos | Recuperación consume el permiso exclusivo. Cambio ordinario exige autorización de sesión, sin exigir ese permiso. Tras confirmar, revocar sesiones y confianza en todos los portales y volver a Login |
| Sesión y salida · A31–A34 | D03 sustituye una sesión anterior solo al completar acceso del mismo usuario y portal financiero. D08 reserva al titular cerrar el portal actual o todos | El dispositivo anterior explica el reemplazo. Cerrar voluntariamente no elimina confianza. MFA pendiente no desplaza una sesión válida |
| Legal y presentación · A35–A41 | Rutas públicas B2B, identidad de marca, temas, contraste, foco y teclado | Validar enlaces sin sesión, orden de foco, zoom y lectores. Sin evidencia del render, mantener pendiente la validación visual |

**Concurrencia.** Una renovación sobre sesión vencida se deniega. Si logout y renovación compiten por la misma revisión, no confirmar ambos ni conceder prioridad por el orden del cliente. Releer el resultado persistido. Lo mismo rige para dos intentos de consumir el permiso. Tras un resultado incierto, conciliar cambio, consumo y revocación antes de responder éxito. Nunca repetir el cambio a ciegas.

**Entrega y consumo.** D01 y D06 fijan correo registrado mediante Brevo por defecto. Celular registrado usa WhatsApp y contingencia SMS solo cuando la política aplicable y la entrega previa lo permiten. Una aceptación API no demuestra recepción. Sin evidencia de aplicabilidad B2B o con envío incierto no activar contingencia. Reenviar conserva código, vencimiento e intentos. Reemitir exige autorización y ausencia de otro desafío activo. Cambiar de canal invalida el desafío previo sin reiniciar cuota. MFA y recuperación no se prestan códigos ni contadores. Rechazar código consumido, expirado o sin intentos. Un error de proveedor no es un código incorrecto. Registrar aceptación y eventos autenticados con correlación, identificador de mensaje, tipo, fecha y estado. Anexar sin sobrescribir. Un duplicado no causa un segundo efecto. No guardar secreto, OTP ni cuerpo crudo.

## Lectura de las pruebas

Cada contrato A01–A41 identifica ámbito, productor y hechos. Primero evaluar APPLICABLE. Fuera de alcance se omite. En alcance, cualquier infracción activa el efecto indicado. Ante información incompleta no certificar ni autorizar. Ausencia de infracción no otorga permiso. [Pruebas.csv](Pruebas.csv) contiene 375 evaluaciones abstractas sobre 41 ámbitos y 126 cláusulas. Los 45 casos heredados de Rutas se separan de los complementarios del frente. Las 22 pruebas de ejecución quedan planeadas.

Para reproducir un caso LF, buscar regla, versión y ordinal en Casos. Contrastar la huella de la entrada JSON UTF-8, claves ordenadas y separadores compactos. Buscar la condición fuente por versión y hash en Hechos y evaluar su conjunto de operadores. No evaluar cada hoja como si fuera una regla. Las columnas de destino identifican qué revisar, no equivalencia lógica con el servidor. Se preservan 411 casos de negocio a adaptar, 114 de interfaz, 19 condicionales y 15 excluidos. Los 154 átomos agrupados, 80 de ámbito y 11 parámetros requieren confirmación del productor o descomposición antes de tratarlos como hechos computables. Los otros 100 vínculos semánticos tampoco prueban ejecución.

**Vacío con ejemplo.** Un trabajador solicita SMS después de una entrega de WhatsApp sin confirmación. ¿Qué comprobante y espera autorizan declarar fallida la entrega para B2B? D06 define el canal, no acredita ese comprobante. Conservar cuota y no enviar un segundo código. La política central es la fuente para resolverlo.
