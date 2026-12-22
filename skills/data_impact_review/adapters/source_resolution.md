# Cómo reunir la entrada

Todas las consultas son de solo lectura y se probaron el 22 de diciembre de 2026. Reemplazar el nombre de la tabla.

## Columnas y claves
```sql
select a.attname as columna, not a.attnotnull as admite_vacio
from pg_attribute a
where a.attrelid = 'esquema.tabla'::regclass and a.attnum > 0 and not a.attisdropped
order by a.attnum;

select i.indexrelid::regclass as clave, i.indpred is not null as tiene_condicion,
       array(select a.attname from unnest(i.indkey::int2[]) k join pg_attribute a on a.attrelid = i.indrelid and a.attnum = k) as columnas
from pg_index i
where i.indrelid = 'esquema.tabla'::regclass and i.indisunique and i.indisvalid;

select conname, conrelid::regclass as origen, confrelid::regclass as destino, pg_get_constraintdef(oid)
from pg_constraint
where contype = 'f' and 'esquema.tabla'::regclass in (conrelid, confrelid);
```

Llevar a `unique_keys` solo claves con `tiene_condicion=false`.

## Consumidores dentro de la base de datos
```sql
select distinct c.oid::regclass as vista
from pg_depend d
join pg_rewrite w on w.oid = d.objid
join pg_class c on c.oid = w.ev_class
where d.classid = 'pg_rewrite'::regclass and d.refobjid = 'esquema.tabla'::regclass
  and c.oid <> d.refobjid;
```

Repetir con cada vista encontrada. PostgreSQL no registra las tablas que una función usa en su texto, así que las funciones se buscan aparte:

```sql
select p.oid::regprocedure from pg_proc p
where p.prokind in ('f','p') and p.prosrc ilike '%tabla%';
```

Esa búsqueda por texto puede traer coincidencias falsas y omitir consultas armadas en tiempo de ejecución. El inventario de LF tiene `inventory.fn_dependencies_v1` y `inventory.fn_impact_analysis_v1`. El rol de lectura no puede ejecutarlas; la ruta gobernada necesitaría ese permiso.

## Conteos
```sql
select count(*) as total, count(*) filter (where load_id is null) as sin_carga,
       count(*) filter (where (occurred_at at time zone 'UTC')::date <> (occurred_at at time zone 'America/Lima')::date) as otro_dia
from esquema.tabla;
```

## Permiso real
```sql
select r.rolname, has_schema_privilege(r.oid, n.oid, 'USAGE') as schema_usage,
       has_table_privilege(r.oid, c.oid, 'SELECT') as granted, pg_has_role(r.oid, c.relowner, 'USAGE') as is_owner,
       r.rolbypassrls or r.rolsuper as bypass_rls, c.relrowsecurity as rls, c.relforcerowsecurity as force_rls
from pg_roles r, pg_class c join pg_namespace n on n.oid = c.relnamespace
where c.oid = 'esquema.tabla'::regclass and r.rolname in ('anon','authenticated','service_role','postgres');

select polname, polpermissive, polcmd, polroles::regrole[] as roles, pg_get_expr(polqual, polrelid) as condicion
from pg_policy where polrelid = 'esquema.tabla'::regclass;
```

En `policies` va una política solo si aplica a ese rol y acción. Una condición `false` es `NONE`, `true` es `ALL` y cualquier otra es `SOME`. Una vista puede usar los permisos de su dueño: revisar `security_invoker` antes de confiar en el permiso de la tabla.

## Negocio
Las consultas sirven para LF y SALY: cambiar el esquema, `lf_ops` o `saly`. Cada relación, definición y evento lleva `business`. Una estructura propuesta se entrega como tal, nunca como leída.

## Definiciones de métricas
Entregar en `definitions` la regla completa con estado y vigencia. La skill rechaza una referencia que no se entregó y avisa si no obliga hoy. En LF leer `lf_ops.nucleo_regla_versiones`; en SALY, `saly.nucleo_regla_versiones`.

## Dinero
Si una escritura mueve dinero o consume un saldo, completar `money`: si revisa un límite, qué lo reserva, si sale a un proveedor, qué hace sin respuesta, cómo se corrige y con qué se cuadra. Dejar vacío lo que nadie definió. Un vacío es el hallazgo.

## Qué no traer
Filas, muestras, contraseñas, tokens, cadenas de conexión ni datos de personas.
