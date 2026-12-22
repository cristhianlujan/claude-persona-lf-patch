# Reportes de empresa

[Adenda v4.2 del 24/11/2026](https://drive.google.com/open?id=1hXEEO2BoPpCdvVlrhwuVn3mLs16OBOeG) · D-03 y D-36. La evidencia documental define salidas. No demuestra su disponibilidad en la web.

## D-03 | Pack B11–B13 a solicitud

1. Solicitud del empleador. Uno o varios DNI, inicio y fin. Validar autorización y pertenencia antes de recuperar evidencia. Ante mezcla de empresas, no entregar información cruzada. Propuesta de recuperación, devolver todos los motivos por registro y permitir corregir el pedido.
2. Vista previa por persona. Contratos firmados desde afiliación aunque sean anteriores al inicio. Onboarding conserva la validación. Resumen limitado al intervalo. Por solicitud mostrar fecha y hora, número, nombres y apellidos, principal sin comisión, comisión, IGV, monto a descontar, monto abonado, fecha y hora de abono e ID del correo.
3. Descarga. Vincular cada abono con su correo adjunto. El nombre incluye ID del correo, DNI, solicitud y fecha. No incluir DNI en bitácoras de acceso. Proponer recibo de entrega por versión y destinatario. Sin revisión legal adicional ni garantía de suficiencia ante SUNAFIL.

Reutilizar TES-080 v2 para reclamo y TES-084 para contenido. No exigir un reclamo ya abierto por inferencia al preparar una eventual fiscalización. TES-085 define principal + comisión + IGV. Ejemplo sintético 100 + 5 + 0,90 = 105,90. El abono efectivo proviene de otra columna. TES-086 cubre nombre. TES-079 y TES-083 cubren conservación. No equiparar voucher con correo ni fijar eliminación.

## D-36 | Envío automático

El origen es el cierre de Tesorería por empresa. Se puede abonar durante el día de corte. A medianoche se rechaza lo pendiente por corte y la baja puede anticipar el rechazo. TES-043 y TES-047 gobiernan el insumo. TES-087 v2 preserva excepciones de reconciliación sin crear adelantos. Reportes no decide de nuevo el estado.

Vista propuesta por corte con referencias, pagados y rechazados con causal, distinción de conciliación anticipada y constancia de envío. Enviar automáticamente a la empresa antes del descuento ordinario. Si ya descontó, conciliar antes e incluir una vez. Ante reintento recuperar recibo. Si falta confirmación de destino o de totales, Operaciones reconcilia antes de distribuir. No adjuntar el pack personal a este informe.

## Decisiones pendientes con ejemplos

| Responsable propuesto | Caso | Definición pendiente |
|---|---|---|
| Producto | Solicitud el 30 y abono el 1 | Qué fecha incluye la operación y cómo tratar límites |
| Empresa y Producto | Diez DNI, un abono sin correo y otro reenviado | Unidad de descarga, completitud, selección de confirmación, permisos y registro de acceso |
| Producto | Adjunto con fecha de abono distinta del envío | Semántica, formato, separador y extensión |
| Tesorería | Abono con sello exacto de medianoche y reenvío sin acuse | Zona horaria, precedencia, canal, destinatario y prueba de entrega |

Casos REP-1 a REP-5 en Reportes.json. Probar además un corte con tres referencias, una pagada y conciliada antes, una rechazada por baja y una por corte. Esperar tres referencias únicas, cero nuevos descuentos y un recibo por versión.
