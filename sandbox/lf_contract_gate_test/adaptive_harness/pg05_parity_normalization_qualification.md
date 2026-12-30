# PG05 — Calificación contractual de normalización de paridad

**Estado:** candidato en borrador; sin ejecución de efectos.  
**Carrier:** existente PUBLIC_SOURCE_SANDBOX_NON_EFFECT; tracking #8569.
**Alcance:** implementación de la normalización post-cutover en la función
existente `public.lf_ci_migration_parity_snapshot_v1(text[],text[],text,text,text,text)`.
No se crea otro comparador, control, workflow o permiso.

## Fuente y límite

- Predecesor publicado: `supabase/migrations/20261020181452_lf_ci_migration_parity_snapshot_v1.sql`;
  el grant de reconcile está en `20261020202234_lf_ci_migration_parity_snapshot_reconcile_grant_v1.sql`.
- El consumidor de snapshots conserva el contrato
  `lf-ci-migration-parity-snapshot/v1`, sus cinco campos y sus límites.
  El candidato sólo cambia la forma de calcular el hash normalizado de las
  versiones de contexto. Preserva el preimage normalizado del SQL, el orden por versión, SHA-256, conversión
  UTF-8, ACL, SECURITY DEFINER, STABLE y search_path; no cambia acceso a datos.
- El digest histórico se continúa calculando en cada llamada, incluso en el
  recorrido FULL_CURRENT_STATE. No se propone caché ni una salida parcial.
  El trabajo por versión mantiene un presupuesto de 200 versiones por consulta;
  el consumidor full-current conserva el lote de 150. No se amplían permisos
  ni se cambian los consumidores compatibles.
- Riesgos: diferencias de semántica de regexp, whitespace, comentarios,
  entradas vacías o mutaciones materiales; regresión de coste en textos
  diferentes de la muestra. La equivalencia y medición deben ser exactas en
  el PG17 aislado; no inferir rendimiento global ni estado productivo.

## Preimage que se conserva

Las dos expresiones operan sobre `s`:

```sql
replace(replace(coalesce(array_to_string(statements,E'\n'),''),E'\r\n',E'\n'),E'\r',E'\n')
```

Predecesor:

```sql
(SELECT regexp_replace(coalesce(string_agg(line,E'\n' ORDER BY ord),''),E'\n+$','')
 FROM regexp_split_to_table(s,E'\n') WITH ORDINALITY x(line,ord)
 WHERE line !~ '^[[:space:]]*--')
```

Candidato:

```sql
regexp_replace(
  regexp_replace(s,E'^(?:(?!\\n)[[:space:]])*--[^\\n]*(\\n|$)','','gn'),
  E'\n+$',''
)
```

El anclaje por línea y el lookahead que excluye newline evitan que un comentario
consuma líneas en blanco anteriores. Se mantiene la eliminación de líneas que
empiezan por comentario después de whitespace, no de comentarios inline. La
huella es `encode(extensions.digest(convert_to(<normalization>,'UTF8'),'sha256'),'hex')`.
No se cambia la normalización de otros campos.

## Criterios de calificación y prueba fuente

| Criterio | Evidencia exigida |
|---|---|
| Misma semántica y consumidores | PG17 reaplica migración predecesora/grant y candidato real; igualdad de los cinco campos en 26 snapshots con 3.375 permutaciones más entradas vacías, NULL y carga sintética 150 filas |
| Misma frontera de autoridad | Igualdad de pg_proc excepto prosrc (incluidos firma, owner, ACL, volatilidad y configuración) |
| Mismo fail-closed | Cinco entradas inválidas emiten los mismos códigos; cambio sustantivo altera SHA; cambio únicamente de comentario no cambia snapshot |
| Rendimiento | Cinco muestras antes/después de la función completa, misma entrada sintética de 150 filas y warm-up; publicar tiempos medidos, no extrapolar a otras cargas |
| Aislamiento y gobernanza | Rollback en BD desechable del runner PG17 existente. PASE y calificación nativa del mismo head. No reutilizar evidencia de un head anterior como pase vigente. Sin Router, producción, credenciales nuevas ni Train |

Las cinco salidas son post_cutover, statement_counts, grandfathered, legacy y
owners. El código de salida del runner y los recibos exact-head constituyen
evidencia técnica; este documento no produce veredicto ni autoridad de efecto.

## Contraste sintético independiente (no es ejecución aislada)

Contraste de expresión en lectura PG17.6, sin datos de negocio, usando el producto
cartesiano de tres fragmentos de 19. Se compararon preimage y SHA256
con IS DISTINCT FROM: 6.859 casos, cero divergencias en ambos.

Fragmentos (literales SQL):

```sql
(''),(' '),(E'\t'),(E'\v'),(E'\f'),(E'\n'),('--'),('--x'),('  -- x '),
('a--x'),('α'),(E'\r'),(E'\r\n'),(E'\u00A0'),(E'\u2003'),
(E'/*\n--\n*/'),(E'\n--\n\n'),(E'\n-- α\n\t -- \nselect 1;'),
(E'--\r\n--\r--\n')
```

Benchmark sintético de etapa normalización+SHA, pre-materializando los mismos
150 textos de 100 líneas (348.414 caracteres):

```sql
select i,string_agg(
 case when j%8=0 then E'\t-- comment '||i||':'||j
      when j%11=0 then ''
      else 'select '||i||'+'||j||'; -- inline α'
 end,E'\n' order by j)||E'\n\n' as s
from generate_series(1,150)i cross join generate_series(1,100)j group by i;
```

Medición por clock_timestamp de las etapas materializadas; 150 hashes = 9.600
caracteres de salida en cada muestra, sin filas reales. Tres pares en cada orden.

| Orden | Predecesor ms | Candidato ms |
|---|---:|---:|
| antes→después | 23.846 | 9.588 |
| antes→después | 23.944 | 9.616 |
| antes→después | 23.886 | 9.539 |
| después→antes | 23.180 | 9.409 |
| después→antes | 23.551 | 9.424 |
| después→antes | 23.314 | 9.389 |
| mediana | 23.6985 | 9.4815 |

Reducción del 60,0% en esa etapa sintética. No equivale a reducción del consumo
total de la función, ni al runtime de PASE, ni a una mejora desplegada. La
regresión del candidato aislado incluye el coste de la función completa y
constituye la evidencia pendiente exigida por el criterio de rendimiento.

## Evidencia histórica de la ejecución de candidato inicial

HEAD `35ff385aa57d8b99ccb3bfc2c7bfcacdfee3a55e` (no es el head de este
documento). PASE run [52696189308](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/52696189308),
job 163084453016, terminal SUCCESS. PG17 versión 17.12, marker
`PG05_PARITY_PG17_PASS`: 3.375 combinaciones, 26 snapshots iguales, 150
filas de carga, cinco negativos, metadatos completos excepto prosrc,
mutación material detectada, comentario preservado y rollback=true.
SHA256 de la línea del recibo del log (sin LF final):
`da6f8d6765d8c7a5c6313dc2fe598dbda1a70fd56e2d3e208370f4338656ab8a`.

Tiempos de la función completa en fixture aislado, milisegundos:
- predecesor: 77.071, 75.796, 75.933, 76.880, 76.526 (mediana 76.526)
- candidato: 38.360, 38.066, 37.969, 38.369, 38.438 (mediana 38.360)

Reducción medida -49,9% en este fixture. El PASE ordinario clasifica
MIGRATION_SOURCE_PARITY observe-only bajo PASE_CONTROL_REPAIR_QUARANTINE_V1;
su job skipped no cuenta como PASS. PASE Merge Gate (pull_request_target)
run [52696189301](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/52696189301),
job migration-source-parity 163084453001 SUCCESS, marker
`PASS_MIGRATION_SOURCE_PARITY_TRUSTED_READ_ONLY` y
`EXACT_ONE_NEW_MIGRATION_PR`, source-first pendiente; no es aplicación
de la migración. Evidencia antigua del mismo candidato material, no
sustituye PASE, PG17 y juez del nuevo exact head.
