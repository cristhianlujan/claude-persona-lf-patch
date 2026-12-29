# Home B2B v4, web claro

Propuesta candidata, 29/12/2026. Once pantallas de 1440 px dibujadas en Figma. Los datos son de ejemplo.
Las medidas, textos, colores y pendientes están en [inventario.json](inventario.json).

Capturas tomadas de Figma después de aplicar las correcciones que pidieron UI, UX y Procesos (ver `corrected_after_profile_review` en el inventario). El dictamen de esos perfiles se hizo sobre la versión anterior, commit eb4cb451.

| Pantalla | Situación | Acción principal |
|---|---|---|
| [solicitudes-pendientes](pantallas/01-solicitudes-pendientes.jpg) | Autorizador con solicitudes por revisar | Revisar solicitudes |
| [esperando-autorizacion](pantallas/02-esperando-autorizacion.jpg) | Quien registró y espera a un autorizador | Ver mi solicitud |
| [al-dia](pantallas/03-al-dia.jpg) | Autorizador sin solicitudes | Ninguna |
| [empresa-sin-autorizador](pantallas/04-empresa-sin-autorizador.jpg) | Solicitud pendiente en una empresa sin autorizador | Contactar a Saly |
| [sin-operaciones](pantallas/05-sin-operaciones.jpg) | Empresa en uso, sin operaciones en 7 días | Iniciar carga masiva |
| [error](pantallas/06-error.jpg) | La consulta falló | Reintentar |
| [primer-ingreso](pantallas/07-primer-ingreso.jpg) | Primera vez en el portal | Iniciar carga masiva (segunda opción: Registrar uno) |
| [cargando](pantallas/08-cargando.jpg) | Mientras llegan los datos | Ninguna |
| [cambiar-empresa](pantallas/09-cambiar-empresa.jpg) | Persona con varias empresas; lista abierta | Elegir una empresa |
| [solicitud-vencida](pantallas/10-solicitud-vencida.jpg) | La solicitud pasó 48 h sin decisión | Iniciar nueva carga |
| [todas-mis-empresas](pantallas/11-todas-mis-empresas.jpg) | Vista conjunta, una empresa no respondió | Revisar solicitudes (en el aviso: Reintentar) |

## Pendiente

- De qué fuente salen colaboradores habilitados y próximo corte, y cuándo el fondeo operativo es Disponible
- Canal al que lleva Contactar a Saly
- Móvil, noche y tablet
- Prueba con teclado y lector de pantalla
