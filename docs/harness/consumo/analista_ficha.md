# Analista: ficha para programar

- **Qué hace:** controla una ficha contra las reglas publicadas y dice si se puede programar.
- **Para quién es:** el Analista, al terminar de llenar la ficha. Skill: [`PROGRAMMING_ANALYSIS_LF`](../../../skills/programming_analysis/SKILL.md).
- **Estado:** candidata, solo lectura, sin habilitar. No escribe en la base.

## Llamada
```
python3 -B skills/programming_analysis/runtime/entregar.py --ficha CARPETA --trazas trazas.json --nucleo nucleo.json --validador COPIA [--completar] [--juez juez.json] --salida entrega.json
```

| Entrada | Qué es |
|---|---|
| `--ficha` | Carpeta con `screen_contract.json`, `direct_rules.json` y `effective_rules.json`; `policies.json` si hay políticas |
| `--trazas` | De qué regla o decisión sale cada parte. Campos en `SKILL.md`, sección Trazas |
| `--nucleo` | Respuesta sin retocar de la consulta 5 de `references/consultas.md` |
| `--validador` | Copia local del repositorio y la versión que fija `contracts/validador_externo.json` |
| `--completar` | Escribe en la ficha el módulo, las versiones, los cambios y los pendientes. Lo usa quien llena, no quien recibe |
| `--juez` | Respuestas a las cinco preguntas de `judges/mini_judge.md`, con la huella que devolvió la llamada anterior |

## Respuesta
| `estado` | Código de salida | Qué hacer |
|---|---|---|
| `FICHA_LISTA` | 0 | Entregar |
| `CON_CORRECCIONES` | 1 | Corregir la ficha o las trazas |
| `CON_PREGUNTAS` | 1 | Preguntar al dueño lo que trae `preguntas` |
| `ENTRADA_INVALIDA` | 2 | Completar lo que dice `problemas` |
| `LISTA_PARA_PRUEBAS` | 3 | Programar en desarrollo; trasladar `puentes` antes de producción |
| `CON_VACIOS` | 4 | Programar solo lo definido; `sin_definir` dice quién resuelve el resto y qué reglas frena |
| `FALTA_REVISION` | 5 | Responder el juez con la `huella` recibida y repetir |

Si se cumplen varios estados, gana el primero de este orden: entrada inválida, correcciones, falta de revisión, preguntas, vacíos, pruebas, lista.

## Ejemplo
Una pantalla nueva tiene sus reglas completas, pero nadie diseñó sus textos ni su ruta. Sin anotarlo, responde `CON_CORRECCIONES`. Con cada vacío anotado en `sin_definir`, responde `CON_VACIOS`.

## Qué programar
`cambios` y el archivo `cambios_y_pendientes.json` ponen cada regla en un solo grupo:

| Grupo | Significa |
|---|---|
| `cambia` | Se programa |
| `sigue_igual` | Ya está al día; `PONER_EN_USO` si solo está en pruebas |
| `sin_comprobar` | El registro no dice nada: no se afirma hecha ni faltante |
| `por_retirar` | Se quita del código |
| `en_espera` | Un pendiente la frena; `por` dice cuál |

## Devolver una parte
Quien recibe repite la llamada sin `--completar`. Si no entiende algo, lo devuelve con su motivo: el Analista lo anota como `DEVUELTA:<código>` y frena solo las reglas de esa parte.

## Consumo
Cinco consultas de solo lectura por módulo, hasta 20 reglas por tanda. El control corre en el equipo y no llama a ningún modelo. Las cinco preguntas las responde el mismo chat que llena la ficha: no es una revisión independiente.

## Privacidad
Este repositorio es público: las fichas, trazas y entregas reales no se suben aquí.
