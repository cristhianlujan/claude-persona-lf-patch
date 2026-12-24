---
name: actualizar-lo-programado
description: Úsala al terminar una programación, al salir a producción o para declarar lo que ya estaba programado. Prepara el aviso de qué reglas cumple el código, sin escribir en ninguna base.
---
# Actualizar lo programado

Prepara un archivo que dice qué reglas cumple el código hoy. No escribe en ninguna base ni pide credenciales. El archivo se entrega al responsable de LF y SALY, que lo revisa y lo anota.

## Cuándo se usa
- **Primera vez:** para revisar qué reglas de la ficha ya estaban programadas.
- **Al terminar una programación:** el código está fusionado y sus pruebas pasan.
- **Al salir a producción, volver a una versión anterior o quitar una regla.**

## Qué necesitas
- La ficha, con el texto completo, código, versión, huella y lugar de cada regla. Si falta alguno, pídelo. No lo inventes ni lo calcules.
- El repositorio, en un commit exacto y sin cambios pendientes.

## Pasos
1. **Fija el commit.** Usa el identificador completo de 40 caracteres.
2. **Ubica el código de cada regla en todo el repositorio.** Busca por lo que hace, porque el código puede usar nombres propios y no citar la regla. Revisa por separado pantalla, servidor y base de datos: suelen estar en carpetas distintas.
3. **Compara frase por frase** con el texto completo de la regla, no con su título. Ten en cuenta:
   - Si la regla abarca pantalla y servidor, deben cumplir los dos.
   - Una prohibición no se cumple porque la función todavía no exista. Ejemplo: "no conceder sesión al recuperar la contraseña" no está programada si aún no hay recuperación.
   - Si la regla pide leer un valor de una política central, un valor fijo en la aplicación no la cumple.
4. **Ejecuta las pruebas** que respaldan cada regla, en ese mismo commit. Lee qué comprueban: que pasen no basta si no cubren la regla.
5. **Decide un estado por regla y lugar:**

| Estado | Cuándo | Qué se completa |
|---|---|---|
| `PROGRAMADA` | El código cumple esa versión completa y una prueba que corriste lo demuestra | `donde` y `prueba` |
| `NO_PROGRAMADA` | Buscaste y no está, o está solo en parte | `falta`: qué parte falta |
| `RETIRADA` | Estaba y se quitó. Indica la versión que se quitó | `donde` estaba |
| `VUELTA_ATRAS` | Se volvió a una versión anterior. Indica la que queda en uso | `donde` y `prueba` |
| `SIN_COMPROBAR` | No pudiste confirmarlo, por ejemplo porque ninguna prueba lo cubre | `falta`: qué impide confirmarlo |

6. **Elige el entorno.** `PRUEBAS`: terminado, pero los clientes no lo usan; un sandbox siempre es esto. `PRODUCCION`: los clientes ya lo usan, con el enlace al despliegue que terminó bien.
7. **Escribe `lo_programado.json` fuera de la carpeta del repositorio**, para no subirlo por error.
8. **Muestra un resumen:** cuántas reglas hay en cada estado, qué falta en las incompletas y cuáles quedaron en duda.
9. **Entrégalo en privado** al responsable. Nunca por un repositorio, issue o PR público.

## Formato
```json
{"negocio": "saly", "entorno": "PRUEBAS", "repositorio": "<dueño/nombre>",
 "revision": "<commit de 40 caracteres>",
 "evidencia_ref": "<repositorio>@<commit> revisión 1",
 "ocurrido_en": "2026-12-24T10:00:00-05:00",
 "reglas": [
  {"regla": "<código>", "version": 4, "hash": "<huella de la ficha>", "nodos": ["<lugar de la ficha>"],
   "estado": "PROGRAMADA", "donde": "src/archivo.ts", "prueba": "nombre de la prueba", "falta": ""}]}
```

- `negocio` es `saly` o `lf_ops`. Usa un archivo por negocio y por entorno.
- Cada regla lleva siempre los ocho campos. Deja vacío (`""`) el que no corresponda.
- `evidencia_ref`: en `PRODUCCION`, el enlace al despliegue. En `PRUEBAS`, un nombre único; si corriges un archivo ya entregado, súbelo a "revisión 2".
- `ocurrido_en`: en `PRODUCCION`, la hora del despliegue. En `PRUEBAS`, la hora real de la comprobación, nunca una futura.

## Límites
- No marques en bloque: cada regla necesita su propia comprobación.
- Que una pantalla se vea bien no prueba que cumpla la regla.
- No incluyas datos de clientes, claves ni el texto de las reglas.
- El archivo es un aviso. Nada queda anotado hasta que el responsable lo confirme.
