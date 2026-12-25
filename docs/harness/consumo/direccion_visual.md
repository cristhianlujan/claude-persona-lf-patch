# Dirección visual

- **Qué hace:** obliga a comparar ideas de pantalla distintas, a proponer algo que el pedido no traía y a corregir el diseño antes de entregarlo.
- **Para quién es:** UI Architect, al crear o rediseñar pantallas web o app de LF o SALY. Skill: [`VISUAL_DIRECTION`](../../../skills/visual_direction/SKILL.md).
- **Estado:** candidata, solo lectura, sin habilitar. Hasta conectarla, el catálogo la rechaza.

## Llamada
```
python3 -B skills/visual_direction/runtime/revisar.py entrega.json --ejecutor CLAUDE_NATIVE --salida resultado.json
```

| Entrada | Qué es |
|---|---|
| `entrega.json` | Persona, direcciones, propuestas, estados y contrastes. Modelo: `examples/alta_individual.json` |
| `--ejecutor` | `CLAUDE_NATIVE` o `GPT_NATIVE` |
| `--salida` | Archivo listo para enviar: `request`, `result` y `runtime` |

## Respuesta
| `status` | Código de salida | Qué hacer |
|---|---|---|
| `REVIEW_READY` | 0 | Pasar el juez y enviar |
| `REVIEW_READY_WITH_FINDINGS` | 0 | Igual; `findings` trae propuestas por decidir y datos que faltan |
| `RETURN_TO_WORKER` | 1 | Corregir todo lo de `problems` y repetir |

## Errores frecuentes
| Código | Qué hacer |
|---|---|
| `SOLO_CAMBIA_LA_DISTRIBUCION` | La apuesta solo dice dónde van las cosas. Decir qué se pone por delante y por qué |
| `DIRECCIONES_PARECIDAS` | Dos apuestas o recursos casi iguales. Abrir otra |
| `SIN_IDEA_PROPIA` | Proponer algo que el pedido no traía, o decir en `sin_propuesta` qué se revisó |
| `PROPUESTA_SIN_QUIEN_DECIDE` | Una propuesta que cambia recorrido, reglas, datos o alcance nombra quién decide |
| `CONTRASTE_BAJO` | Cambiar color, tamaño o peso; el mensaje trae el valor y el mínimo |

## Límites
El programa no sabe si una idea es buena: lo revisa el juez existente y lo decide el dueño. Compara palabras, así que dos ideas iguales escritas distinto pueden pasar. No mira la imagen dibujada ni consulta la base. No sirve para corregir un defecto puntual ni para publicidad.
