# Consultas por paso

Solo lectura. En LF cambiar `saly` por `lf_ops`. Reemplazar los valores de ejemplo.

## 1. Ubicar
```sql
select n.codigo, n.padre, v.version, v.ficha->'hace' hace, v.ficha->'no_hace' no_hace, v.ficha->'vacios' vacios from saly.nucleo_nodos n
left join saly.nucleo_modulo_versiones v on v.modulo = n.codigo and v.estado = 'PUBLICADA' and v.vigente_hasta is null
order by 1;
```
Sin filas en `no_hace`, el módulo no tiene límites publicados: seguir y dejarlo como pendiente.

## 2. Ver pendientes
```sql
select u.regla, u.version_en_uso, u.version_vigente, u.situacion, u.plazo, t.situacion en_pruebas
from saly.nucleo_cola_trabajo_v2(p_nodo => 'TESORERIA_SALDOS', p_solo_pendientes => true, p_limite => 100) u
left join saly.nucleo_cola_trabajo_v2(p_nodo => 'TESORERIA_SALDOS', p_entorno => 'PRUEBAS') t using (nodo, regla);
```
Con 100 filas, pedir la página siguiente con `p_desde_nodo` y `p_desde_regla`.

## 3. Leer el cambio
Máximo 20 reglas por tanda. Con `null` en lugar de la versión en uso llega la regla completa.
```sql
select campo, antes, despues from saly.nucleo_version_cambio_v1('SALY-TES-037', 3, 4) where campo <> 'pruebas';
```

## 4. Llenar la ficha
La pantalla, solo en LF. Sirven los campos, los errores y el contexto; sus reglas y políticas son las antiguas:
```sql
select contract->'fields' campos, contract->'errors' errores, contract->'context' contexto
from lf_ops.fn_screen_contract_v1('B2B_APP_SHELL', 'B2B_AUTENTICACION', 'B2B-AUTH-001');
```
Los módulos vecinos:
```sql
select c.modulo, c.codigo, c.entrega, c.recibe, c.que, c.si_falla
from saly.nucleo_modulo_versiones v join saly.nucleo_modulo_contratos c using (modulo, version)
where v.estado = 'PUBLICADA' and v.vigente_hasta is null and 'TESORERIA_SALDOS' in (c.entrega, c.recibe);
```
Las pruebas de una regla, de 30 en 30:
```sql
select n, casuistica, entrada, esperado from saly.nucleo_regla_pruebas
where regla = 'SALY-TES-037' and version = 4 and n > 0 order by n limit 30;
```

De dónde sale un número. SALY tomó para Login los valores de LF, así que se buscan en los dos lados; el alcance lo da la decisión del dueño, no el nombre del parámetro:
```sql
select 'saly' origen, config_key, config_value, value_status from saly.config_global where scope = 'AUTH' and config_key like 'LOGIN%'
union all
select 'lf', config_key, config_value, value_status from public.lf_global_config where scope = 'AUTH' and config_key like 'LOGIN%';
```
Las políticas con nombre propio están en `lf_ops.politicas_sesion`, `politicas_timeout`, `politicas_rate_limit` y `politicas_seguridad`. Usar solo las `VIGENTE`.

El análisis sin publicar está en `docs/saly/`. Sirve como fuente de `sin_regla`, nunca como regla.

## 5. Controlar
Devuelve `nucleo.json` completo. Guardar la respuesta sin retocarla. El texto completo llega para detectar referencias de una regla modificada; se conserva localmente. Nunca se envía al Issue.
```sql
select jsonb_build_object('negocio', 'SALY', 'modulo', m.nodo, 'leido_en', now(),
  'ficha_modulo', (select jsonb_build_object('version', f.version, 'hash', f.hash, 'hace', f.ficha->'hace', 'no_hace', f.ficha->'no_hace',
      'vacios', coalesce(f.ficha->'vacios', '[]'),
      'vecinos', (select coalesce(jsonb_agg(jsonb_build_object('entrega', c.entrega, 'recibe', c.recibe, 'que', c.que, 'si_falla', c.si_falla) order by c.codigo), '[]')
        from saly.nucleo_modulo_versiones w join saly.nucleo_modulo_contratos c using (modulo, version)
        where w.estado = 'PUBLICADA' and w.vigente_hasta is null and m.nodo in (c.entrega, c.recibe)))
    from saly.nucleo_modulo_versiones f where f.modulo = m.nodo and f.estado = 'PUBLICADA' and f.vigente_hasta is null),
  'vigentes', (select jsonb_agg(jsonb_build_object('regla', e.regla, 'version', e.version, 'hash', v.hash, 'titulo', v.titulo,
      'nodo_origen', e.nodo_origen, 'modo', e.modo, 'distancia', e.distancia, 'exigible_desde', v.exigible_desde, 'conflicto', e.conflicto)
      || jsonb_build_object('descripcion',v.descripcion,'efecto',v.efecto) order by e.regla)
    from saly.nucleo_reglas_efectivas_v1(m.nodo, now()) e join saly.nucleo_regla_versiones v using (regla, version)),
  'valores', (select coalesce(jsonb_agg(jsonb_build_object(
      'clave', c.scope||'.'||c.config_key, 'valor', c.config_value, 'estado', c.value_status,
      'vigente_desde', c.valid_from,
      'hash', encode(sha256(convert_to(jsonb_build_array(c.scope,c.config_key,c.config_value,c.value_type,c.value_status,c.valid_from)::text,'UTF8')),'hex'),
      'reglas', p.reglas) order by c.scope,c.config_key), '[]')
    from (select x#>>'{}' clave, jsonb_agg(distinct e.regla order by e.regla) reglas
      from saly.nucleo_reglas_efectivas_v1(m.nodo,now()) e join saly.nucleo_regla_versiones v using(regla,version)
      cross join lateral jsonb_path_query(v.condicion,'strict $.**.param') x group by 1) p
    join (select distinct on (scope,config_key) *
          from saly.config_global where valid_from <= now()
          order by scope,config_key,valid_from desc) c on c.scope||'.'||c.config_key=p.clave),
  'pendientes', (select coalesce(jsonb_agg(jsonb_build_object('regla', regla, 'situacion', u.situacion,
      'version_en_uso', u.version_en_uso, 'version_vigente', u.version_vigente, 'en_pruebas', t.situacion) order by regla), '[]')
    from saly.nucleo_cola_trabajo_v2(p_nodo => m.nodo) u
    left join saly.nucleo_cola_trabajo_v2(p_nodo => m.nodo, p_entorno => 'PRUEBAS') t using (nodo, regla)))
from (values ('LOGIN_B2B', array['SALY-LOGIN-A13'])) m(nodo, citadas);
```
Trae también lo que está al día, para no suponerlo. Una regla que no llegue en `pendientes` queda sin comprobar.

Para LF, además de sustituir el esquema normativo por `lf_ops`, usar `public.lf_global_config` en el mismo subselect DISTINCT ON: solo la fila de mayor valid_from <= now() por (scope, config_key), igual que nucleo_param_valor_v1. Esa función devuelve solo el valor; aquí también se necesita estado, fecha y huella de la misma fila. Aportar aparte en `nucleo.json` la sección opcional `aportados` con `mapa`, `prototipo` y `pendientes`, cada uno como objeto con `ref` y `hash` SHA-256; `ficha_anterior` identifica de igual modo el JSON de la última entrega. No copiar su contenido al repositorio.

### Regresión de vigencia (datos inventados, solo lectura)

```sql
with synthetic(scope,config_key,config_value,valid_from) as (
  values ('TEST','P','3',now()-interval '2 days'),
         ('TEST','P','5',now()-interval '1 day'),
         ('TEST','P','9',now()+interval '1 day')
), current_values as (
  select distinct on (scope,config_key) * from synthetic
  where valid_from <= now() order by scope,config_key,valid_from desc
)
select count(*)=1 and min(config_value)='5' as pass from current_values;
```
El resultado exigido es true (ni la versión histórica ni la futura son vigentes).
