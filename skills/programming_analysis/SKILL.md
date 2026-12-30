# PROGRAMMING_ANALYSIS_LF: llenar y controlar la ficha para programar · v0.7

Estado: CANDIDATA, SOLO LECTURA, SIN HABILITAR. No escribe en la base, no programa y no publica.

## Para qué sirve
Llenar con las reglas y módulos publicados la ficha con la que se programa, separar lo que cambió de lo que sigue igual y controlarla antes de entregarla. Hay una sola ficha: la real, que es privada. El análisis A1 a A9, el paquete, la programación y las pruebas siguen con quien programa (hoy Paulo, analista del dueño).

## Cuándo se usa
Cuando hay que programar una pantalla o un cambio de LF o SALY. No sirve para una consulta suelta ni para escribir código.

## Los cinco pasos
Las consultas de cada paso están en `references/consultas.md`. Leer solo la del paso en curso.

1. **Ubicar.** Encontrar el módulo, la pantalla y los límites del módulo: qué hace, qué no hace y quiénes son sus vecinos. Parar si el módulo no existe o si el pedido mezcla dos negocios.
2. **Ver pendientes.** Pedir la lista de reglas sin programar, sin sus textos, en producción y en pruebas. Lo que está al día en pruebas ya se terminó: no se vuelve a pedir, solo falta ponerlo en uso. Si la lista está vacía, decirlo y terminar.
3. **Leer el cambio.** Usar solo reglas publicadas, nunca la lista antigua de reglas por pantalla. Según la situación de cada regla:
   - `DESACTUALIZADA`: leer solo la diferencia.
   - `NO_PROGRAMADA`: leer la regla completa.
   - `SIN_COMPROBAR`: buscarla primero en el código. `runtime/code_map.py` ayuda a ver qué depende de cada archivo. Sin acceso al código, seguir: la ficha la mostrará como sin comprobar.
   - `POR_RETIRAR`: pedir que se quite del código.

   Si dos reglas se contradicen en un mismo caso, no elegir. Anotar el choque en `sin_definir` con las reglas en `frena`; si toca solo un caso, usar `falta` y `pendiente` en la traza y no frenar la regla entera. El resto avanza.
4. **Llenar la ficha.** Responder primero las dimensiones. Usar los mismos archivos y secciones que Paulo. Partir de su ficha si ya existe y cambiar solo lo necesario. Lo que no tiene fuente se deja sin definir y se anota en `sin_definir`: nunca se inventa. Escribir las trazas al mismo tiempo y repasar `checklists/llenado.md`.
5. **Controlar y entregar.** Repetir la consulta de reglas vigentes justo antes de entregar y ejecutar:

```
python3 -B runtime/entregar.py --ficha CARPETA --trazas trazas.json --nucleo nucleo.json --validador COPIA_DEL_REPO_FIJADO --completar --salida entrega.json
```

   Sin correcciones, responde `FALTA_REVISION` y da una huella. Responder las cinco preguntas de `judges/mini_judge.md` en `juez.json` y repetir la orden con `--juez juez.json`, sin `--completar`.

| Respuesta | Qué hacer |
|---|---|
| `FICHA_LISTA` | Entregar |
| `CON_CORRECCIONES` | Corregir la ficha o las trazas y repetir solo el paso afectado |
| `FALTA_REVISION` | Responder las preguntas del juez |
| `CON_PREGUNTAS` | Solo faltan respuestas del dueño |
| `CON_VACIOS` | Programar solo lo definido; cada pendiente dice quién lo define y qué frena |
| `LISTA_PARA_PRUEBAS` | Programar en desarrollo, nunca pasar a producción: quedan puentes por trasladar |
| `ENTRADA_INVALIDA` | Falta un archivo o no coinciden el negocio, el módulo o una regla frenada |

## Las dimensiones
Antes de llenar, recorrer `contracts/dimensiones.json` y responder cada una en `dimensiones`. La lista dice cuándo aplica, hasta dónde llega el análisis y quién define el resto. Se responde por el cambio pedido, no por toda la pantalla.

- `DEFINIDA`: aplica y no falta nada. Lleva `fuente`.
- `FALTA`: aplica y falta algo. Lleva `pendientes`, con los códigos de `sin_definir` que dicen quién lo define y qué frena.
- `NO_APLICA`: lleva `motivo`. No escribir nada no equivale a esto.

Si lo visual aplica, decir además el `caso`: la lista trae qué se necesita en cada uno. Buscar primero el prototipo aprobado y las pruebas visuales de quien programa; se usan, no se rehacen. Su etapa visual solo arranca si la ficha trae `contract.visual.prototype`: si falta, anotarlo como pendiente.

En un cambio pequeño basta una línea por dimensión. Lo que falta en una frena solo la parte afectada: sin prototipo espera la pantalla, no el servidor. Lo que propone quien programa sobre servicios o tablas se anota como propuesta suya, no como regla.

## Lo que se agrega a la ficha
Lo escribe `--completar` con lo leído; no se redacta a mano.

- **Módulo y límites:** en `contract.metadata.modulo`.
- **Versión y nivel de cada regla:** en `reglas_publicadas`, dentro de `direct_rules.json`. El nivel es `PROPIA`, `HEREDADA` o `FIJA`.
- **Cambios, pendientes y dimensiones:** en `cambios_y_pendientes.json`. Cada regla está en un solo grupo: `cambia`, `sigue_igual`, `sin_comprobar`, `por_retirar` o `en_espera`. Se programa `cambia`. Lo que está en `sin_comprobar` no se afirma hecho ni faltante.

Una sección nueva dentro de `contract` rompe el análisis de Paulo: no agregarla.

## Si algo cambia o vuelve
- **Cambió una regla a mitad:** el control 1 la señala. Volver al paso 3 solo con esa regla.
- **Llegó la respuesta a un pendiente:** escribirla en la ficha con su fuente, quitar el pendiente y repetir el paso 5.
- **Quien programa devuelve una parte:** anotarla en `sin_definir` como `DEVUELTA:<código>`, con su motivo y las reglas que `frena`. Lo demás sigue.
- **Se terminó de programar:** se anota con la skill que actualiza lo programado, no con esta.

## Trazas
`trazas.json` acompaña a la ficha porque el formato de Paulo no guarda versiones ni fuentes.

| Dato | Contenido |
|---|---|
| `negocio`, `modulo` | Los mismos que en `nucleo.json` |
| `reglas` | Qué regla publicada, versión y huella hay detrás de cada código de la ficha. Si la ficha la cumple solo en parte o la contradice, `falta` dice qué corregir. Si lo que falta espera una definición, `pendiente` lleva el código de `sin_definir` y el resto de la regla avanza. Si la diferencia es a propósito, `puente` lleva qué `trasladar` y su respaldo: la `cita` literal de la ficha o `confirmado` (`quien` y `ref`) |
| `propias` | Códigos que no vienen de una regla, con la decisión que los respalda (`ref` y `texto`) |
| `sin_regla` | Códigos con respaldo en un análisis o diseño, pero sin regla publicada: `fuente` y `motivo` |
| `fuera` | Reglas del módulo que no van en esta pantalla, con su motivo |
| `valores` | Cada número del negocio: `ruta`, `cita` literal y su `regla` o `decision` |
| `sin_definir` | Lo que ninguna fuente dice: `codigo` del vacío (o el inicio común de varios), `motivo`, quién lo `define` y, si detiene reglas enteras, cuáles `frena` |
| `no_aplica` | Lo que piden los controles 5 y 6 y a esta pantalla no le toca: `codigo` y `motivo` |
| `dimensiones` | Una fila por dimensión: `codigo`, `respuesta` y su `fuente`, `pendientes` o `motivo`; en lo visual, también `caso` |
| `paginas` | Rutas que existen y no están entre las fichas de Paulo: `ruta` y `fuente` |
| `cambios` | Lo leído en el paso 3: `regla` y `campos`, con antes y después |
| `preguntas` | Lo único que va al dueño: `pregunta`, `recomendacion` y `buscado_en` |

Una regla puede estar detrás de varios códigos. Los números de diseño y los códigos técnicos no necesitan cita; la lista está en `contracts/valores_fuera_de_control.json`.

## Qué hacer con los defectos
- **No pasar la lista al dueño tal cual.** Primero buscar la fuente que falta y corregir la ficha o las trazas.
- **Relacionar un código con una regla no basta.** Leer los dos textos y comparar punto por punto. Un valor correcto puede ocultar que falta el resto. Ejemplo inventado: «3 intentos y 10 minutos» coincide con el primer bloqueo, aunque la regla pida dos.
- **Buscar en este orden antes de preguntar:** reglas del módulo, parámetros y políticas, decisiones del dueño, análisis del módulo sin publicar. Las consultas están en `references/consultas.md`.
- Antes de anotar que algo falta, mirar las fichas vecinas: puede estar cumplido en otra pantalla.
- Una decisión anotada en la ficha puede ser de quien programa. Si contradice una regla publicada o una decisión del dueño, valen estas.
- **Una diferencia puede ser a propósito.** Paulo usa soluciones provisionales de pruebas y cambia datos para no mostrar las reglas reales. Si la ficha lo dice o él lo confirma, se anota como puente y no frena. Si no, primero preguntarle a él; mientras tanto es una corrección. Todo puente se traslada antes de producción.
- Preguntar al dueño solo lo que no aparece en esa búsqueda, en simple y agrupado. Ejemplo: «La regla de bloqueo no dice cuántos intentos. ¿Cuántos son?».
- No escribir una decisión que el dueño no tomó, ni un motivo solo para que el control pase.

## Los controles
Primero corre el validador de Paulo, sin cambios y en la versión fijada en `contracts/validador_externo.json`. Si no se puede ejecutar, la ficha no queda lista. Después corren siete controles propios:

1. **Regla vigente:** la versión y la huella son las publicadas.
2. **Reglas completas:** ninguna regla del módulo falta sin motivo ni queda a medias.
3. **Valor con respaldo:** cada número aparece en la regla o decisión citada.
4. **Vacíos declarados:** lo que avisa el validador, y una pantalla sin ruta o sin servicio, se completa o se anota en `sin_definir`.
5. **Contenido mínimo:** ningún campo sin validación, ningún texto o mensaje vacío y un aviso para el error de red.
6. **Enlaces:** cada uno lleva a una página que existe o está anotada como pendiente.
7. **Dimensiones:** ninguna queda sin respuesta.

Lo que exige interpretar no lo ven los programas. Para eso están las cinco preguntas de `judges/mini_judge.md`.

## De quién es cada cosa
Esta skill lee, llena y comprueba; no decide. Interpretar el pedido, medir el impacto y repartir los pendientes es del perfil Analista. Tablas y dinero guardado son de Datos; accesos y abusos, de Seguridad; flujos, de Procesos; qué hace cada botón, de Producto; cómo se ve, de UI. El límite de cada dimensión está en `contracts/dimensiones.json`. El análisis técnico, el código y las pruebas son de quien programa. Las decisiones del negocio son del dueño.

## Privacidad
El repositorio de Paulo y este son públicos. No subir a ninguno fichas, trazas, respuestas del juez ni entregas con reglas reales: van al repositorio privado de fichas. Las pruebas de `evals/` usan datos inventados.

## Límites
- Los programas no detectan un texto de pantalla equivocado. La pregunta 2 del juez sí lo busca, pero en SALY falta la pantalla registrada con la cual compararlo.
- El control 7 comprueba que haya respuesta, no que sea cierta. Un «no aplica» equivocado lo busca la pregunta 5 del juez.
- El juez es el mismo modelo que llenó la ficha: no equivale a una revisión independiente.
- El control 6 mira pantalla y errores. Un botón que no es enlace y no lleva a ninguna parte no se avisa.
- El control 3 lee datos numéricos. Un número escrito dentro de una frase de la ficha no se revisa.
- Comprueba que la cita diga el número, no que se haya entendido bien. Eso lo revisa quien recibe la entrega.
- Que una regla esté a medias lo anota quien analiza y lo busca la pregunta 4; ningún programa lo descubre solo.
- Una decisión citada no se puede comprobar en la base. La entrega las lista para que se revisen.
- El validador de Paulo no conoce algunos elementos, como tablas y avisos de datos. La entrega los lista en `sin_revisar`: revisarlos a mano.

## Sucesor v0.8 — ensayo aislado, no habilitado

La revisión candidata `contracts/evolution_candidate_v08.json` separa la lectura oficial, la consolidación de perfiles, la validación local, D07, Quality Pack, el juez 70 y la entrega privada. `runtime/entregar_candidato.py` ensaya la preparación sin checkout de Paulo; reutiliza los siete controles LF y las funciones de checklist de la fuente fijada, con imports locales. No reemplaza el contrato v0.7, no habilita una ruta de ejecución y no emite un juicio. Las omisiones sin origen o una decisión diferida sin autoridad LF bloquean la candidatura. La cobertura se prueba sin datos privados en el repositorio.
