# PROGRAMMING_ANALYSIS_LF: llenar y controlar la ficha para programar · v0.5

Estado: CANDIDATA, SOLO LECTURA, SIN HABILITAR. No escribe en la base, no programa y no publica.

## Para qué sirve
Llenar con las reglas publicadas la ficha con la que se programa, decir qué cambió y controlarla antes de entregarla. El análisis A1 a A9, el paquete, la programación y las pruebas siguen con quien programa (hoy Paulo, analista del dueño).

## Cuándo se usa
Cuando hay que programar una pantalla o un cambio de LF o SALY. No sirve para una consulta suelta ni para escribir código.

## Los cinco pasos
Las consultas de cada paso están en `references/consultas.md`. Leer solo la del paso en curso.

1. **Ubicar.** Encontrar el módulo y la pantalla. Parar si el módulo no existe o si el pedido mezcla dos negocios.
2. **Ver pendientes.** Pedir la lista de reglas sin programar, sin sus textos, en producción y en pruebas. Lo que está al día en pruebas ya se terminó: no se vuelve a pedir, solo falta ponerlo en uso. Si la lista está vacía, decirlo y terminar.
3. **Leer el cambio.** Según la situación de cada regla:
   - `DESACTUALIZADA`: leer solo la diferencia.
   - `NO_PROGRAMADA`: leer la regla completa.
   - `SIN_COMPROBAR`: buscarla primero en el código. `runtime/code_map.py` ayuda a ver qué depende de cada archivo. Sin acceso al código, seguir y dejarlo dicho en la entrega.
   - `POR_RETIRAR`: pedir que se quite del código.
4. **Llenar la ficha.** Usar los mismos archivos y secciones que Paulo. Partir de su ficha si ya existe y cambiar solo lo necesario. Lo que no tiene fuente se deja sin definir y se anota en `sin_definir`: nunca se inventa. Escribir las trazas al mismo tiempo.
5. **Controlar y entregar.** Repetir la consulta de reglas vigentes y ejecutar:

```
python3 -B runtime/entregar.py --ficha CARPETA --trazas trazas.json --nucleo nucleo.json --validador COPIA_DEL_REPO_FIJADO --salida entrega.json
```

`FICHA_LISTA` permite entregar. `CON_CORRECCIONES` obliga a corregir la ficha o las trazas y repetir solo el paso afectado. `CON_PREGUNTAS` significa que solo faltan respuestas del dueño. `CON_VACIOS` significa que quedan partes sin definir, ya anotadas con quién las define: se programa solo lo definido. `LISTA_PARA_PRUEBAS` permite programar en desarrollo, nunca pasar a producción: quedan puentes por trasladar. `ENTRADA_INVALIDA` significa que falta un archivo o que no coinciden el negocio o el módulo.

## Trazas
`trazas.json` acompaña a la ficha porque el formato de Paulo no guarda versiones ni fuentes.

| Dato | Contenido |
|---|---|
| `negocio`, `modulo` | Los mismos que en `nucleo.json` |
| `reglas` | Qué regla publicada, versión y huella hay detrás de cada código de la ficha. Si la ficha la cumple solo en parte o la contradice, `falta` dice qué corregir. Si la diferencia es a propósito, `puente` lleva qué `trasladar` y su respaldo: la `cita` literal de la ficha o `confirmado` (`quien` y `ref`) |
| `propias` | Códigos que no vienen de una regla, con la decisión que los respalda (`ref` y `texto`) |
| `sin_regla` | Códigos con respaldo en un análisis o diseño, pero sin regla publicada: `fuente` y `motivo` |
| `fuera` | Reglas del módulo que no van en esta pantalla, con su motivo |
| `valores` | Cada número del negocio: `ruta`, `cita` literal y su `regla` o `decision` |
| `sin_definir` | Lo que ninguna fuente dice: `codigo` del vacío (o el inicio común de varios), `motivo` y quién lo `define` |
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
Primero corre el validador de Paulo, sin cambios y en la versión fijada en `contracts/validador_externo.json`. Si no se puede ejecutar, la ficha no queda lista. Después corren cuatro controles propios:

1. **Regla vigente:** la versión y la huella son las publicadas.
2. **Reglas completas:** ninguna regla del módulo falta sin motivo ni queda a medias.
3. **Valor con respaldo:** cada número aparece en la regla o decisión citada.
4. **Vacíos declarados:** lo que avisa el validador, y una pantalla sin ruta o sin servicio, se completa o se anota en `sin_definir`.

## La parte de redactar
Campos, botones, mensajes y servicios se redactan en el paso 4. Paulo los llena con una skill suya, `copia-ficha-supabase`, que aún no compartió. Cuando llegue, su procedimiento reemplaza solo el paso 4; las trazas y los controles no cambian.

## Privacidad
El repositorio de Paulo y este son públicos. No subir a ninguno fichas, trazas ni entregas con reglas reales. Las pruebas de `evals/` usan datos inventados.

## Límites
- No detecta un texto de pantalla equivocado: en SALY falta la ficha de pantalla con la cual compararlo.
- El control 3 lee datos numéricos. Un número escrito dentro de una frase de la ficha no se revisa.
- Comprueba que la cita diga el número, no que se haya entendido bien. Eso lo revisa quien recibe la entrega.
- Que una regla esté a medias lo anota quien analiza; el control no lo descubre solo.
- Una decisión citada no se puede comprobar en la base. La entrega las lista para que se revisen.
- El validador de Paulo no conoce algunos elementos, como tablas y avisos de datos. La entrega los lista en `sin_revisar`: revisarlos a mano.
