# Lo programado · referencia de consumo
<!-- indice: {"tarea": "Saber qué regla falta programar", "seccion": "cómo-se-lee-en-dos-pasos", "envio": "Consulta SQL de solo lectura"} -->
<!-- indice: {"tarea": "Anotar que una regla ya se programó", "seccion": "implementacion_registrar-issue-lf_nucleo_rule_request_v1", "envio": "Issue con lf-profile-resume-governed"} -->

- **Pieza:** registro de qué versión de cada regla está en uso, y lectura de lo que falta programar. Vive en el Núcleo de cada negocio (`lf_ops`, `saly` y `plataforma`).
- **Versión del documento:** v2 · 24/12/2026. Agrega la vía para anotar.
- **Para quién es:** el Analista, que arma el paquete para programar, y el proceso de publicación, que anota lo hecho.
- **Definición:** una regla cuenta como programada cuando ya se usa en producción, no cuando el código está terminado.

## Cómo se lee en dos pasos

1. `nucleo_cola_trabajo_v2` dice qué reglas y lugares tienen algo pendiente.
2. `nucleo_version_cambio_v1` dice qué cambió, solo para esas reglas.

```sql
-- Primera página de lo pendiente en SALY
select * from saly.nucleo_cola_trabajo_v2(p_solo_pendientes => true, p_limite => 100);
-- Página siguiente: el último nodo y la última regla recibidos
select * from saly.nucleo_cola_trabajo_v2(p_solo_pendientes => true, p_limite => 100,
  p_desde_nodo => '<nodo>', p_desde_regla => '<regla>');
-- Qué cambió entre la versión en uso y la vigente. Si no hay versión en uso, NULL devuelve la regla completa
select * from saly.nucleo_version_cambio_v1('SALY-TES-101', 1, 2);
```

## `nucleo_cola_trabajo_v2`

Devuelve una sola fila por regla y lugar. Un lugar con hijos solo responde por las reglas `SOLO_AQUI`.

| Parámetro | Por defecto | Qué hace |
|---|---|---|
| `p_nodo`, `p_regla` | Todos | Limita a un lugar o a una regla |
| `p_entorno` | `PRODUCCION` | También acepta `PRUEBAS` |
| `p_solo_pendientes` | `false` | Quita las filas `AL_DIA` |
| `p_fecha` | Ahora | Estado a esa fecha |
| `p_limite`, `p_desde_nodo`, `p_desde_regla` | Sin límite | Página. Los dos últimos van juntos |

| `situacion` | Qué significa | Qué se hace |
|---|---|---|
| `SIN_COMPROBAR` | Nadie ha anotado nada en ese lugar. Puede estar hecha | Buscarla en el código antes de programar |
| `NO_PROGRAMADA` | Se comprobó que no está, o se retiró | Programar la regla completa |
| `DESACTUALIZADA` | Está en uso una versión anterior | Programar solo la diferencia |
| `AL_DIA` | Lo que está en uso equivale a lo vigente | Nada |
| `POR_RETIRAR` | La regla ya no aplica ahí, pero sigue en uso | Quitarla del código |

`plazo` es `EN_PLAZO` o `DESFASADO` según `exigible_desde`. La versión 1 de la cola conserva sus columnas y usa el mismo cálculo.

## `nucleo_version_cambio_v1`

Compara título, descripción, condición, efecto y pruebas. Devuelve solo los campos distintos, con `antes` y `despues`. Un cambio de texto aparece aunque la fórmula sea igual.

## `nucleo_implementacion_registrar_v1`

Anota un hecho en uno o más lugares. Rechaza con todos los motivos juntos y no guarda nada.

| Dato | Contenido |
|---|---|
| `p_regla`, `p_version` | Una versión publicada |
| `nodos` | Lista de lugares |
| `evento` | `PROGRAMADA` y `VUELTA_ATRAS`: la versión que queda en uso. `RETIRADA`: la que se quitó. `NO_PROGRAMADA`: la que se comprobó que no está |
| `entorno` | `PRODUCCION` o `PRUEBAS` |
| `revision` | Commit completo |
| `evidencia_ref` | El despliegue o la comprobación. Uno por hecho: repetirlo no duplica, y no sirve para otro hecho |
| `ocurrido_en` | Cuándo ocurrió, con zona horaria. Un aviso que llega tarde no pisa a uno posterior |

**Permiso:** ningún rol la ejecuta directo. Se llega por la puerta gobernada, en la sección siguiente.

## Cómo se anota al publicar

El código no necesita citar reglas. Cada aplicación lleva en su repositorio una lista, `reglas_programadas.json`, que cambia en el mismo PR que el código:

```json
{"negocio": "saly", "reglas": [
  {"regla": "SALY-TES-101", "version": 2, "hash": "<huella del paquete>", "nodos": ["TESORERIA_COBRANZA"]}]}
```

- **Quién la escribe:** quien programa, con los datos del paquete recibido. La huella se lee con `<negocio>.nucleo_hash_paquete_v1(regla, version)` y fija el texto exacto que se programó.
- **Cuándo se anota:** cuando el despliegue a producción termina bien, no al fusionar el PR.
- **Qué se anota:** solo la diferencia entre la lista que estaba en uso y la que acaba de entrar.

| En la lista que entra | Hecho |
|---|---|
| Regla o lugar nuevo, o versión mayor | `PROGRAMADA` |
| Versión menor, porque se volvió a un código anterior | `VUELTA_ATRAS` |
| Regla o lugar que ya no está | `RETIRADA`, con la versión que se quitó |

```bash
python3 scripts/lf_programado_solicitud.py --antes en_uso.json --ahora publicada.json \
  --revision <commit completo> --evidencia <despliegue> --ocurrido-en 2026-12-24T10:00:00-05:00
```

Escribe una solicitud por línea, ya partida bajo el límite de 64 KB. No se conecta a nada.

### Cuando avisa quien programa

Si la aplicación aún no lleva la lista, quien programa prepara `lo_programado.json` con la skill `actualizar-lo-programado` y lo entrega en privado. No necesita permisos sobre el Núcleo.

```bash
python3 scripts/lf_programado_solicitud.py --aviso lo_programado.json
```

| Estado en el aviso | Qué se hace |
|---|---|
| `PROGRAMADA`, `VUELTA_ATRAS` | Se anota. Exige `donde` y `prueba` |
| `RETIRADA` | Se anota. Exige `donde` |
| `NO_PROGRAMADA` | Se anota. Exige `falta` |
| `SIN_COMPROBAR` | No se anota: sale en el resumen con su motivo |

- Rechaza con todos los motivos juntos si falta un dato. `PRODUCCION` exige el enlace al despliegue.
- `donde`, `prueba` y `falta` no se guardan en el Núcleo: conservar el archivo recibido.
- Antes de enviar, quien recibe comprueba en ese commit que las pruebas citadas existan y cubran la regla.
- Lo terminado en `PRUEBAS` se lee con `nucleo_cola_trabajo_v2(p_entorno => 'PRUEBAS')`. No cambia lo que sale en `PRODUCCION`.

### `implementacion_registrar` (Issue `LF_NUCLEO_RULE_REQUEST_V1`)

Operación de `public.lf_nucleo_rule_governed_v1`. Usa la misma identidad, recibo y auditoría que las reglas: Issue con etiqueta `lf-profile-resume-governed` de la cuenta del dueño. Un agente puede abrirlo; no pide una decisión por regla.

| Campo | Contenido |
|---|---|
| `negocio` | `saly`, `lf_ops` o `plataforma` |
| `regla`, `expected_version`, `expected_hash` | La versión que se anota y su huella. Puede no ser la última |
| `payload` | `nodos`, `evento`, `entorno`, `revision`, `evidencia_ref`, `ocurrido_en` |

| Rechazo | Acción |
|---|---|
| `NUCLEO_REQUEST_PIN_STALE` | La versión no está publicada o la huella es de otro texto. Corregir la lista |
| `NUCLEO_IMPLEMENTACION_INVALIDA` | Trae todos los motivos. Corregirlos y reenviar |
| `NUCLEO_REQUEST_SCHEMA_INVALID` | Falta un campo, sobra o tiene otro tipo |

En un lote cada fila se resuelve por separado. Reenviar el lote completo no duplica lo ya anotado.

**Condiciones de uso** (Seguridad, `EXEC-PROFILE-GATE2-62F384C548C1FBD25DE8486F`):

1. Anotar solo con el despliegue terminado bien. La evidencia es el enlace a esa corrida y la revisión, el commit que ella publicó.
2. El negocio sale de la lista guardada en el repositorio de la aplicación, no de quien envía el aviso.
3. Una anotación falsa se corrige con un hecho posterior, por ejemplo `NO_PROGRAMADA`. La primera queda en el historial.

**Límites:** la base comprueba que la versión, la huella y el lugar existan, no que el código haga lo que dice la regla; eso lo cubren la revisión y las pruebas del PR. La puerta solo acepta la identidad de este repositorio. Conectar el despliegue de otra aplicación para que avise sola requiere ampliar esa identidad con Seguridad cuando exista el despliegue.

## Crecimiento

El historial solo crece y no se modifica. La lectura toma el último hecho de cada regla y lugar con el índice `nucleo_implementaciones_ultimo`, sin recorrer el historial.

| Medición en PostgreSQL 17 local | Resultado |
|---|---|
| Lista completa de LF, 7.107 filas, sin historial | 215 ms |
| Página de 100 filas de LF | 21 ms |
| Un lugar con 200 mil hechos | 5 ms |

## Prueba

`supabase/tests/lf_nucleo_programado_pg17.sql`: 20 casos por negocio, dentro de `run_pg17.py`.

`supabase/tests/lf_nucleo_programado_via_pg17.sql`: 12 casos por negocio de la vía para anotar. `scripts/test_lf_programado_solicitud.py`: la comparación de listas.
