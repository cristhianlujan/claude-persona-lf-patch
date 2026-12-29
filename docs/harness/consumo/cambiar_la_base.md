# Cambiar la base o cargar un valor · ficha corta
<!-- indice: {"tarea":"Cambiar la base de datos: función, tabla o datos","seccion":"camino-normal","envio":"PR con migración y ready-to-merge","piezas":["ACTUALIZACION_DB_LF"]} -->
<!-- indice: {"tarea":"Cargar o cambiar un valor de config_global","seccion":"ejemplo-cargar-un-valor","envio":"PR con migración y ready-to-merge"} -->
<!-- indice: {"tarea":"El Router respondió BLOCK_… a un pedido de cambio","seccion":"si-el-router-respondió-bloqueado","envio":"La de tu caso: PR con migración o Issue","codigos":["BLOCK_SCOPE_SEMANTICS_UNATTESTED","POSITIVE_NEGATIVE_SCOPE_NOT_BOUND","BLOCK_UNSTRUCTURED_MUTATION_INTENT_UNATTESTED","BLOCK_EXPLICIT_TARGET_INTENT_ATTESTATION_REQUIRED"]} -->

Versión 1 · 29/12/2026 · Para quien necesita escribir en Supabase desde un chat (GPT o Claude). Reúne el camino vigente de [CLAUDE.md](../../../CLAUDE.md#router-first-for-every-database-write). No cambia permisos ni controles.

## Qué ruta te toca

| Quieres | Ruta |
|---|---|
| Consultar | `SELECT` directo con el conector de solo lectura |
| Crear o cambiar una función, tabla, permiso o dato de configuración | Esta ficha: PR con una migración |
| Proponer, juzgar, publicar o deprecar una regla | [Proponer una regla](proponer_una_regla.md): Issue |
| Correr un perfil | [Correr un perfil](correr_un_perfil.md): Issue |

## Camino normal

| # | Qué haces | Cómo sabes que quedó |
|---|---|---|
| 1 | Escribes **un** archivo `supabase/migrations/<14 dígitos>_lf_<nombre>.sql` | El nombre empieza por `lf_` y los 14 dígitos siguen [Qué versión usar](#qué-versión-usar) |
| 2 | Lo pruebas en un PostgreSQL aislado, dos veces | La primera corrida carga. La segunda se detiene o no cambia nada |
| 3 | Consultas el transporte (abajo) | Responde `"route":"MIGRATION_VIA_MERGE_TRAIN"` |
| 4 | Abres el PR, sin borrador, con la [plantilla](../../pull_request_template.md) | Controles requeridos en verde sobre el HEAD exacto |
| 5 | Con el OK del dueño, pones la etiqueta `ready-to-merge`, sin otro PR en cola | El Train aplica, reasigna la versión si hace falta y fusiona |
| 6 | Lees el resultado en la base | La consulta final devuelve lo esperado |

```sh
python sandbox/lf_contract_gate_test/db_write_transport/lf_db_write_transport.py \
  --target-type MIGRATION --migration-path supabase/migrations/<archivo>.sql \
  --router-operation ACTUALIZACION_DB_LF
```

No crees la ejecución `ACTUALIZACION_DB_LF`: el Train la reserva, la registra y la cierra. Comprobación:

```sql
SELECT execution_id, status FROM public.lf_operation_execution
WHERE execution_id LIKE 'EXEC-DB-TRAIN-PR<número>-%';
```

Salida correcta: una fila con `COMPLETED`.

### Qué versión usar

Los 14 dígitos son la hora UTC de tu último commit antes de la etiqueta: `date -u +%Y%m%d%H%M%S`. No uses una hora adelantada.

El Train conserva la versión si es mayor que la última de `main` y de la base, y no está más de 15 minutos adelantada. Si no, la cambia y los controles corren otra vez.

- Al subir tu último commit o actualizar la rama desde `main`, revisa la versión. Si ya no cumple, renombra el archivo en ese mismo commit y corrige dónde lo citas, como el manifiesto de cambios o las pruebas.
- No subas un commit solo para renombrar: repite los controles igual que el Train.
- No renombres una migración ya aplicada ni una fuente de reconciliación.

El control `classify-migration-names` muestra un aviso cuando la versión no cumple. No bloquea y no consulta la base.

## Ejemplo: cargar un valor

Los valores de un negocio viven en `<negocio>.config_global`. Su dueño y su rango van en `<negocio>.nucleo_parametros`. Ejemplo publicado y completo: [PR #7335](https://github.com/cristhianlujan/claude-persona-lf-patch/pull/7335).

| Campo de `config_global` | Valores |
|---|---|
| `scope`, `config_key` | Juntos forman el nombre que usan las reglas: `SCOPE.CLAVE`. La unidad va en la clave (`_SECONDS`, `_MINUTES`) |
| `config_value` | Texto, aunque sea un número |
| `value_type` | `TEXT`, `INTEGER`, `DECIMAL`, `BOOLEAN`, `JSON` o `EMAIL` |
| `value_status` | `REAL` si está aprobado. `FICTICIO` si es de muestra |
| `description` | Regla que lo usa, qué mide y quién lo decidió y cuándo |

```sql
BEGIN;
DO $pre$ BEGIN
  IF EXISTS (SELECT 1 FROM saly.config_global WHERE (scope, config_key) = ('DEMO','ESPERA_SECONDS')) THEN
    RAISE EXCEPTION 'SALY_DEMO_ESPERA_PREEXISTS_RECONCILE';
  END IF;
END $pre$;
INSERT INTO saly.config_global (scope, config_key, config_value, value_type, value_status, description, valid_from)
VALUES ('DEMO','ESPERA_SECONDS','30','INTEGER','REAL','<regla>. Segundos de espera. Decisión del dueño <fecha>.', now());
INSERT INTO saly.nucleo_parametros (scope, config_key, hecho, minimo, maximo, dueno)
VALUES ('DEMO','ESPERA_SECONDS', NULL, 1, NULL, 'PRODUCTO');
DO $post$ BEGIN
  IF saly.nucleo_param_valor_v1('DEMO.ESPERA_SECONDS') IS DISTINCT FROM '30' THEN
    RAISE EXCEPTION 'SALY_DEMO_ESPERA_READBACK_FAILED';
  END IF;
END $post$;
COMMIT;
```

**Orden.** Primero el valor y después la regla que lo usa en su condición. Al revés, la propuesta se rechaza por el control 6, «Parámetros existen».

## Si el Router respondió bloqueado

`lf_router_resolve_v1` detiene los pedidos de cambio escritos en lenguaje natural. No es falta de permiso y no impide seguir el [camino normal](#camino-normal): el paso por el Router de una migración lo registra el Train.

| Código | Por qué salió | Qué haces |
|---|---|---|
| `BLOCK_SCOPE_SEMANTICS_UNATTESTED` con `POSITIVE_NEGATIVE_SCOPE_NOT_BOUND` | El texto lleva «sin», «no», «excepto» o similar, y el Router no interpreta negaciones | Usa la [ruta que te toca](#qué-ruta-te-toca). No reescribas la frase: sin esa palabra sale el código siguiente |
| `BLOCK_UNSTRUCTURED_MUTATION_INTENT_UNATTESTED` | Es un cambio en lenguaje natural | Igual |
| `BLOCK_EXPLICIT_TARGET_INTENT_ATTESTATION_REQUIRED` | Se indicó el objetivo de un cambio | Igual |

## Otros errores

| Código | Qué haces |
|---|---|
| `REDIRECT_TO_ROUTER` | Agrega `--router-operation ACTUALIZACION_DB_LF` a la consulta del transporte |
| `BLOCK_DB_WRITE_OUTSIDE_MERGE_TRAIN`, `42501` | Intentaste escribir directo. Vuelve al paso 1 |
| `FAIL_TRAIN_DRAFT_PR` | Quita el borrador del PR |
| `…_PREEXISTS_RECONCILE` | El valor ya existe. Léelo y decide si es un cambio de valor |

## Límites

Esta ficha no autoriza a publicar. El repositorio es público: no pongas en la migración ni en el PR datos reservados de un negocio.
