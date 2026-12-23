# Cómo reunir el caso

La skill no consulta nada. El Analista entrega el caso ya leído, en modo lectura.

## Reglas
Cada negocio habilitado en `public.lf_router_business_catalog_v1` tiene su núcleo. Leer `nucleo_regla_versiones` del negocio del pedido. Leer las reglas de la pantalla y también las de `BACKEND`; las tablas anteriores al núcleo no se usan.

```sql
select regla || '@' || version as ref, estado, hash, exigible_desde::date, vigente_hasta::date, descripcion
from <esquema del negocio>.nucleo_regla_versiones
where estado = 'PUBLICADA' and regla in ('<código de regla>')
order by 1;
```

- `exigible_desde` va en `enforceable_from`. Una regla publicada que aún no se exige sirve para diseñar, y el paquete lo avisa.
- `vigente_hasta` va en `valid_until`. Una regla terminada no sostiene un requisito.
- Entregar el texto completo de la regla, no un resumen.

## Mapa
`runtime/code_map.py` recibe `{ruta: texto}` de una versión exacta del código y devuelve las relaciones. Unirlas con lo que Datos encontró dentro de la base. Marcar en `reviewed` solo los lugares leídos. Si el código está en otro repositorio y no se pudo leer, declararlo como vacío.

## Negocios y prefijos
`business_scope` lista todos los negocios habilitados y los prefijos de sus fuentes, no solo el del pedido.

**Pendiente:** el catálogo guarda el código del negocio, pero no sus prefijos. Hasta que tengan un registro, los escribe quien prepara el caso.

## Contexto del negocio
El `business_context` del paso 45 entra como una fuente con estado `CONTEXTO`. Orienta y sirve para proponer; no obliga.

## Especialistas
Indicar la responsabilidad y, en `resolved_profile`, el perfil que respondió. Copiar los hallazgos del recibo de Datos o Seguridad con su mismo identificador, bloqueo y estado. No resumirlos ni corregirlos.

## Condiciones de una regla
Para que dos reglas puedan compararse, usar el mismo tema y las mismas palabras clave: `subject="tema"`, `when=["condición=valor"]`, `value="resultado"`. Una condición que falta se toma como «cualquier caso».

## Qué no traer
Filas, contraseñas, llaves, correos ni datos de personas.
