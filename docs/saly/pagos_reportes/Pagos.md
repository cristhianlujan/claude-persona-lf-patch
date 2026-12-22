# Empresa | Pagos y conciliación

[Home L01, HOME-D08](https://drive.google.com/open?id=1oYXtZyq3wrFxWx3w5P8Xo0YSX27SYOogWYFZ5lCSBpg) habilita conceptualmente dos tareas. La etiqueta de menú y el acceso rápido son diseño. No hay evidencia aquí de operación en producción.

## Recorrido propuesto

| Pantalla | Entrada y acción | Salida o recuperación |
|---|---|---|
| Obligaciones | Empresa efectiva, periodo y fuente identificados. Consultar por referencia | Mostrar importe y corte según fuente. Sin alcance, solicitar corrección del acceso. Sin fuente, no representar cero |
| Informar pago | Comprobar autorización de carga por separado. Capturar comprobación por colaborador y referencia según formato por decidir | Evaluar todas las causas por registro. APROBADO acredita recepción de datos. RECHAZADO devuelve todos los motivos para otro envío |
| Detalle | Cruzar referencia con la constancia interna | Mostrar aplicación solo si hay constancia única. Ante discrepancia, Cobranza reconcilia la referencia. Un segundo envío idéntico recupera su recibo |

El portal no ejecuta transferencias ni da por cancelada una obligación al recibir información. La falta de habilitación detiene el acceso antes del envío. No es un estado del registro.

## Reutilización y límites

- TES-047 alimenta el corte. TES-057 aplica cobranza por antigüedad. En su ejemplo 2118 menos 1800 deja 318 para la siguiente planilla. Su Excel interno no determina el formato de carga de la empresa.
- TES-067 conserva deuda conciliable aun tras baja. TES-056 y TES-100 quedan en Tesorería. La agrupación bancaria de un complemento no habilita edición empresarial.
- Ver casos PAY-1 a PAY-5 en Pagos.json. Para probar PAY-2 usar una sesión válida y una fila con empresa distinta, periodo inválido e importe ausente. Devolver los tres motivos sin consultar datos ajenos.

## Decisiones antes de implementar

1. Producto y Cobranza deben identificar fuente, componentes y periodo. Si el corte muestra 2118 y ya se conciliaron 1800, ¿qué total y desglose debe ver la empresa?
2. ¿Un analista con acceso a dos razones sociales puede cargar en ambas o únicamente leer en una? Separar autorizaciones hasta decidir.
3. ¿Se recibe una fila por abono o un archivo por planilla? Ejemplo pendiente de contrato, dos pagos parciales con la misma referencia. Definir clave, formato, redondeo y respuesta a rectificación antes de automatizar.
