# Decisiones de diseño

| Decisión | Motivo | Alternativa descartada |
|---|---|---|
| Perfil propio de Datos | El dueño pidió separarlo de Programación y Seguridad | Un solo arquitecto para los tres temas |
| Perfil y skill en paquetes separados | Tienen responsabilidad, contrato y ruta de creación distintos | Incluir el cálculo dentro del perfil |
| Diez lentes obligatorios | Son la habilidad crítica que faltaba, como la validación espacial en diseño | Una revisión general de la base de datos |
| Ejemplo de filas en cada riesgo | Obliga a razonar con datos y permite discutir el caso | Aceptar "podría afectar la integridad" |
| Observado separado de posible | Evita alarmar por algo que no ocurrió | Un solo nivel de certeza |
| Permisos como contribución | Seguridad decide y así hay un solo hallazgo | Que ambos perfiles abran el suyo |
| Un solo perfil para LF y SALY | El método es el mismo; cambian las tablas, reglas y métricas, que llegan con su negocio | Dos perfiles casi iguales |
| Lente de dinero aparte | Un reporte o un texto no lo necesita; un abono sí | Obligarlo siempre |
| Código `PERFIL-DATA-ARCHITECT-LF` | Propuesta para no reutilizar ensayos de Programación | Extender `prog_data_exp` |
