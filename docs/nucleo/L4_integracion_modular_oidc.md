# LF · Lectura modular por continuidad nativa de Creator

Adaptive Harness consulta LF desde el mismo Issue, workflow OIDC y caller Edge que ya usa para continuar Creator. La solicitud de pasos admite una variante de lectura con `component_readback`. La variante pasa por `creatorContinuityBlockCode` y termina antes de seleccionar o registrar pasos. El workflow, la acción del caller y sus permisos permanecen en la ruta existente.

## Autoridad y consultas

La operación valida al actor y a la ejecución con el grant persistido de `CREACION_PERFIL_LF`. El RPC llama a `lf_profile_continuity_qualification_read_v1`, que verifica el pin y la calificación exactos, y usa la misma sentencia para proyectar la lectura. El servidor verifica el resultado de esa calificación con `creatorContinuityBlockCode` antes de devolver datos. La apertura del sucesor y los roles de las ejecuciones conservan sus mecanismos.

El alcance `PREWRITE_EVIDENCE_ONLY` permite las referencias del Creator, sus evaluadores y pasos, y los checkpoints de la ejecución autenticada. El campo `component_readback` es excluyente con `steps`, `continuation_batches` y `phase4_checkpoint`. El servicio devuelve un cursor de lectura y referencias al ledger. El cliente conserva la lógica de planificación, construcción y recuperación.

Cada solicitud autorizada hace **tres peticiones a Supabase**. Las lecturas de ejecución y actor ya están en la continuidad existente. El tercer viaje es **un RPC** que verifica la calificación fijada y usa la única proyección modular. La rama de lectura evita la consulta auxiliar del pin desde Edge, el snapshot de pasos y las llamadas a modelos.

## Contrato compartido con Claude

El cuerpo de la Issue mantiene el esquema de continuidad de Creator y el envelope de lectura pactado.

```json
{
  "schema_version": "LF_PROFILE_NATIVE_CREATOR_STEP_BATCH_REQUEST_V1",
  "execution_id": "EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261208-005",
  "component_readback": {
    "schema_version": "LF_COMPONENT_READBACK_V1",
    "authority_execution_id": "EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261208-005",
    "query": {
      "mode": "PINNED",
      "execution_id": "EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261208-005",
      "components": [{"type": "OPERATION", "code": "CREACION_PERFIL_LF"}],
      "include": ["PINNED_REVISION", "EVIDENCE", "DEPENDENCIES", "CHECKPOINT"]
    }
  }
}
```

Para consultar `CURRENT`, usar `mode: CURRENT` con las mismas claves y omitir `PINNED_REVISION`. El ledger devuelve `checkpoint.seq`. `payload_ref` aparece cuando la secuencia tiene un payload registrado. El artifact existente `profile-native-continuation.json` conserva el run y SHA del workflow, latencia de transporte, bytes enviados, respuestas de LF y contadores de RPC, bytes de contexto y modelos.

## Verificación focalizada

```sh
node supabase/tests/lf_component_readback_transport_pg17.mjs . /ruta/a/pglite/dist
```

El ensayo aislado en PG17.5 ejecuta el handler nativo y el SQL de calificación canónico con un sucesor de prueba. Comprueba los dos modos, referencia de checkpoint, ACL del RPC, rechazo fuera del alcance y de la ejecución autenticada, actor inválido y calificación revocada. También aprobaron cuatro casos del parser y transporte Python y dos regresiones existentes de continuidad nativa, incluida la ruta del batch original. El expediente de 005 conserva su grant `GOVERNED_SUCCESSOR_SKILL`, pin y secuencia observada. La prueba OIDC real y la instalación siguen la autorización del propietario y la ruta gobernada.

## Publicación pendiente

Validar el nuevo HEAD y disponibilidad del Train. Tras autorización explícita, aplicar por Merge Train, verificar paridad y readback, desplegar el caller nativo desde el merge exacto con `lf-edge-deploy-credential-readback.yml` y ejecutar las dos consultas desde el cliente de Claude mediante la Issue gobernada. Conservar los artifacts de ambos modos y contrastar el pin, la referencia de checkpoint, la latencia real, los bytes, las consultas y las llamadas a modelos. Producción y las ejecuciones históricas permanecen intactas durante la preparación.
