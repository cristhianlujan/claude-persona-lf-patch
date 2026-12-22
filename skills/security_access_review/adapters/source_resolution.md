# Cómo reunir la entrada

Todas las consultas son de solo lectura. Las dos primeras se probaron el 22 de diciembre de 2026.

## Reglas que aplican
### LF
El canal por sí solo no trae las reglas que viven en `BACKEND`. Hay que pedir los dos nodos.

```sql
select n.nodo, r.regla, r.version, v.estado, v.autoridad, v.publicada_desde, v.vigente_hasta, v.hash, v.descripcion
from unnest(array['B2B','BACKEND']) n(nodo)
cross join lateral lf_ops.nucleo_reglas_efectivas_v1(n.nodo, now()) r
join lf_ops.nucleo_regla_versiones v on v.regla = r.regla and v.version = r.version;
```

Quien invoca filtra por el tema y conserva el motivo de lo que deja fuera.

### SALY
SALY tiene su propio núcleo. No existe una función equivalente en `saly`, así que la consulta recorre los nodos superiores.

```sql
with recursive rama as (
  select p as pedido, p as nodo from unnest(array['TESORERIA_COBRANZA','MOTOR_ABONOS']) p
  union
  select r.pedido, n.padre from rama r join saly.nucleo_nodos n on n.codigo = r.nodo where n.padre is not null)
select r.pedido, v.regla, v.version, v.estado, v.autoridad, v.publicada_desde, v.vigente_hasta, v.hash, v.descripcion
from rama r
join saly.nucleo_aplicaciones a on a.nodo = r.nodo and (a.modo <> 'SOLO_AQUI' or r.nodo = r.pedido)
join saly.nucleo_regla_versiones v on v.regla = a.regla
where v.estado in ('PUBLICADA','CANDIDATA');
```

Entregar las candidatas con su estado: orientan una propuesta y no obligan.

Cada fuente lleva `business`. Usar `SHARED` solo si la fuente declara que sirve a los dos negocios. Nunca copiar una regla de LF a un pedido de SALY.

## Permisos efectivos
```sql
select r.rolname as subject, a.action, has_table_privilege(r.rolname, 'esquema.tabla', a.action) as allowed
from pg_roles r cross join unnest(array['SELECT','INSERT','UPDATE','DELETE']) a(action)
where r.rolname in ('anon','authenticated','service_role');
```

`has_table_privilege` ya incluye permisos heredados y públicos. Llevar a `grants` solo las filas con `allowed=true`, y registrar la tabla en `resources` aunque no haya ninguna.

## Políticas
Leer `lf_ops.politicas_seguridad` por `security_policy_id`, con su `status`. Una política `CANDIDATO` no obliga, aunque una regla publicada la cite.

## Qué no traer
Contraseñas, tokens, huellas de tokens, cadenas de conexión ni filas de usuarios.
