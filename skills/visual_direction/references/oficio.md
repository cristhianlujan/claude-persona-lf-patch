# Oficio visual

Orienta el paso 5. Si el sistema de diseño del negocio ya fija un valor, manda ese valor. Lo marcado como criterio nuestro no tiene una norma detrás.

## Luz y superficie (criterio nuestro)
- Una sola dirección de luz en toda la pantalla.
- Cuatro alturas como máximo: base, elevada, superpuesta y modal. La sombra o el borde dicen qué está encima; no adornan.
- Si dos superficies casi no se distinguen, usar borde antes que más sombra.
- No envolver todo en tarjetas. Una tarjeta se justifica cuando su contenido se mueve, se elige o se abre junto.
- **Ritmo de masas.** Fondo base, superficie de trabajo y foco principal se distinguen por contraste de valor y densidad. Una utilidad o acción secundaria nunca iguala el peso del foco.

## Espacio (criterio nuestro)
- Lo que va junto está más cerca entre sí que de lo demás. Eso agrupa mejor que una línea.
- **Respiración y no-marco.** No encerrar cada grupo en una tarjeta con borde. Agrupar con separación y alineación, salvo que el contenido sea una unidad interactiva conjunta.
- Amplio donde se decide; compacto donde se opera muchas veces. La identidad no cambia entre ambos.
- Un foco por vista. Si tres datos compiten, decidir cuál responde a la acción crítica.

## Tipografía y números (criterio nuestro)
- La jerarquía sale de tamaño, peso y espacio, no de decoración.
- Montos en columnas: cifras del mismo ancho (`tabular-nums`) y alineadas a la derecha.
- Probar el nombre más largo, el monto más grande y la fecha completa. Decir qué se corta, qué baja de línea y dónde se lee entero.

## Color y accesibilidad
- Cada color tiene una función. El color nunca es la única señal: va con texto o ícono.
- Definir cómo se distingue cada estado de los demás: color, ícono y texto. Dos estados distintos no se ven iguales, y ninguno usa el color del botón principal.
- Texto: contraste de 4,5 a 1; 3 a 1 desde 24 px, o desde 18,66 px en negrita. [WCAG 1.4.3](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html)
- Bordes de campos, íconos y foco: 3 a 1. [WCAG 1.4.11](https://www.w3.org/WAI/WCAG22/Understanding/non-text-contrast.html)
- Área que se toca: 24 por 24 px como mínimo. [WCAG 2.5.8](https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html)
- El color de marca puede no servir para un botón. Medir antes de usarlo.

## Movimiento
- Solo si confirma una acción, muestra un cambio, avisa que algo carga u orienta. [Usos del movimiento](https://www.nngroup.com/articles/animation-purpose-ux/)
- Decir qué ve quien pidió menos movimiento.

## Estados
- `carga`: qué se ve mientras tanto, sin progreso inventado.
- `vacio`: por qué no hay nada y qué se puede hacer.
- `error`: qué pasó, qué se conserva y cómo seguir. Nunca se muestra como vacío.
- `sin_conexion`: qué sigue sirviendo y qué no se debe repetir.
- `sin_permiso`: qué falta, sin revelar lo que no debe verse.
- `desborde`: muchos registros, nombres largos, montos grandes.

## Honestidad visual
- Total, comisión y condición, a la vista antes de confirmar.
- Una acción que no se deshace se distingue de las demás y dice su consecuencia.
- Sin urgencia inventada, casillas marcadas de antemano ni la opción de salir escondida. [Informe de la FTC](https://www.ftc.gov/news-events/news/press-releases/2022/09/ftc-report-shows-rise-sophisticated-dark-patterns-designed-trick-trap-consumers)

## Tokens
Tres niveles: valor base, función y componente. El diseño nombra la función, por ejemplo acción principal. Así cambiar de LF a SALY cambia valores, no pantallas.
