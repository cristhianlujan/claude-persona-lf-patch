# Analista: ficha para programar

- **Qué hace:** controla una ficha contra las reglas publicadas y dice si se puede programar.
- **Para quién es:** el Analista, al terminar de llenar la ficha. Skill: [`PROGRAMMING_ANALYSIS_LF`](../../../skills/programming_analysis/SKILL.md).
- **Estado:** candidata, solo lectura, sin habilitar. No escribe en la base.

## Llamada
```
python3 -B skills/programming_analysis/runtime/entregar.py --ficha CARPETA --trazas trazas.json --nucleo nucleo.json --validador COPIA --salida entrega.json
```

| Entrada | Qué es |
|---|---|
| `--ficha` | Carpeta con `screen_contract.json`, `direct_rules.json` y `effective_rules.json`; `policies.json` si hay políticas |
| `--trazas` | De qué regla o decisión sale cada parte. Campos en `SKILL.md`, sección Trazas |
| `--nucleo` | Respuesta sin retocar de la consulta 5 de `references/consultas.md` |
| `--validador` | Copia local del repositorio y la versión que fija `contracts/validador_externo.json` |

## Respuesta
| `estado` | Código de salida | Qué hacer |
|---|---|---|
| `FICHA_LISTA` | 0 | Entregar |
| `CON_CORRECCIONES` | 1 | Corregir la ficha o las trazas |
| `CON_PREGUNTAS` | 1 | Preguntar al dueño lo que trae `preguntas` |
| `ENTRADA_INVALIDA` | 2 | Completar lo que dice `problemas` |
| `LISTA_PARA_PRUEBAS` | 3 | Programar en desarrollo; trasladar `puentes` antes de producción |
| `CON_VACIOS` | 4 | Programar solo lo definido; `sin_definir` dice quién resuelve el resto |

Si se cumplen varios estados, gana el primero de este orden: entrada inválida, correcciones, preguntas, vacíos, pruebas, lista.

## Ejemplo
Una pantalla nueva tiene sus reglas completas, pero nadie diseñó sus textos ni su ruta. Sin anotarlo, responde `CON_CORRECCIONES`. Con cada vacío anotado en `sin_definir`, responde `CON_VACIOS`.

## Consumo
Cinco consultas de solo lectura por módulo, hasta 20 reglas por tanda. El control corre en el equipo y no llama a ningún modelo.

## Privacidad
Este repositorio es público: las fichas, trazas y entregas reales no se suben aquí.
