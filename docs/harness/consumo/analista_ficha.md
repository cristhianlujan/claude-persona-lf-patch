# Analista: ficha para programar
<!-- indice: {"tarea": "Pedir la ficha para programar una pantalla", "seccion": "llamada", "envio": "Desde el perfil Analista"} -->

- **Qué hace:** controla una ficha contra las reglas publicadas y dice si se puede programar.
- **Para quién es:** el Analista, al terminar de llenar la ficha. Skill: [`PROGRAMMING_ANALYSIS_LF`](../../../skills/programming_analysis/SKILL.md).
- **Estado:** solo lectura; no escribe en la base. La usa el perfil `PERFIL-PROGRAMMING-ANALYSIS-LF` con estado READY en el catálogo.

## Llamada
```
python3 -B skills/programming_analysis/runtime/entregar.py --ficha CARPETA --trazas trazas.json --nucleo nucleo.json --validador COPIA [--anterior ENTREGA] [--completar] [--juez juez.json] --salida entrega.json
```

| Entrada | Qué es |
|---|---|
| `--ficha` | Carpeta con `screen_contract.json`, `direct_rules.json` y `effective_rules.json`; `policies.json` si hay políticas |
| `--trazas` | De qué regla o decisión sale cada parte. Campos en `SKILL.md`, sección Trazas. Incluye `dimensiones`: las diez de `contracts/dimensiones.json`, cada una respondida |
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

## Dimensiones
La lista, cuándo aplica cada una, hasta dónde llega el Analista y quién define el resto están en [`dimensiones.json`](../../../skills/programming_analysis/contracts/dimensiones.json). Para cambiar un responsable se edita ese archivo, no el código.

| Respuesta | Lleva | Ejemplo |
|---|---|---|
| `DEFINIDA` | De dónde sale | Datos: la regla dice qué se guarda |
| `FALTA` | Los pendientes de `sin_definir` | Rapidez: nadie fijó cuánto puede esperar la persona |
| `NO_APLICA` | El motivo | Visual: el cambio solo cuenta intentos, no cambia nada en pantalla |

Si una queda sin respuesta, sale `DIMENSION_SIN_RESPUESTA` y la entrega queda en `CON_CORRECCIONES`. El control comprueba que haya respuesta; si el motivo es cierto lo revisa la pregunta 5 del juez.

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

## Usarla desde el perfil
La ficha se controla en la sesión nativa. A la base va solo un resumen con códigos, versiones, huellas y cantidades, sin textos: el envío queda en un Issue público. Desde la raíz del repositorio:

```sh
jq -c --arg f "$(jq -cS .ficha_sha256 entrega.json | tr -d '\n' | sha256sum | cut -c1-64)" '
{estado,negocio,modulo,leido_en,ficha_sha256:$f,
 reglas:(.versiones|map({regla,version,hash})|unique),fuera:[.fuera[].regla],en_espera:[.cambios.en_espera[].regla],cambia:[.cambios.cambia[].regla],
 pendientes:(.sin_definir|group_by(.define)|map({define:.[0].define,cantidad:length})),puentes:(.puentes|length),preguntas:(.preguntas|length),
 validador:(.validador_externo|{version,ejecutado}),juez:{huella:.juez.huella,completo:(.juez.falta==null)}}' entrega.json
```

`input` lleva `execution_id`, ese resultado en `entrega` y `runtime`: `{"blob_sha":"<git rev-parse HEAD:skills/programming_analysis/runtime>","executor_mode":"CLAUDE_NATIVE"}`.

| Respuesta | Qué hacer |
|---|---|
| `COMPLETED` | Seguir con el perfil; `findings` cuenta lo pendiente por responsable |
| `RULE_VERSION_DIFFERS`, `RULE_NOT_COVERED`, `RULE_NOT_CURRENT_IN_MODULE` | Las reglas cambiaron o falta ubicar una: repetir desde el paso 3 |
| `FICHA_WITHOUT_REVIEW` | Falta el validador externo o el juez |
| `RUNTIME_NOT_CURRENT` | El programa no es el registrado |
| `SKILL_RETURN_TO_WORKER` | Corregir la ficha |

## Privacidad
Este repositorio es público: las fichas, trazas y entregas reales no se suben aquí.

## Revisión incremental

`--anterior` recibe el JSON de la última entrega del mismo módulo. `incremental` indica las reglas a rehacer por versión/huella o valor cambiado, las que requieren revisar por una referencia de texto, las iguales y las no citadas. `AL_DIA` solo significa que no hay cambios frente a esa ficha; `cambios.cambia` sigue comparando con el código en uso. Conservar `valores_nucleo` para la próxima revisión. Si la entrega histórica no contiene esa clave, `incremental.valores` será `SIN_COMPARAR` y solo se comparan reglas; si existe (incluso vacía), será `COMPARADOS`. Ver consulta 5 para fuentes externas por referencia.
