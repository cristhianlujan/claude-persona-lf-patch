# LF · Integración modular con Adaptive Harness

El campo opcional `component_readback` amplía la acción existente `profile_operation_next_step_v1` del caller de Creator. El caller verifica la identidad GitHub OIDC y la entrega al runtime como hasta ahora. El runtime usa el RPC de proyección en la misma rama de lectura y omite el snapshot completo cuando se solicita la proyección. La solicitud convencional conserva su respuesta anterior.

El RPC requiere el servidor que ya custodia `service_role`. Comprueba en el ledger que la ejecución corresponde a Creator, al repositorio, al método y al workflow autenticados. El identificador consultado y el identificador de autoridad deben coincidir. La proyección privada conserva su ACL. El RPC entrega únicamente la proyección compacta mediante una sentencia y una respuesta.

Adaptive Harness envía sus claves y referencias con el esquema `LF_COMPONENT_READBACK_V1`. Conserva los cursores y los estados que devuelve LF. La integración no cambia su identidad de construcción, planificación, reutilización, recuperación ni evaluadores. La identidad y revisión de los componentes siguen en LF.

## Intercambio en el caller existente

```json
{
  "action": "profile_operation_next_step_v1",
  "execution_id": "EXEC-CREATOR-AUTORIZADO",
  "component_readback": {
    "schema_version": "LF_COMPONENT_READBACK_V1",
    "authority_execution_id": "EXEC-CREATOR-AUTORIZADO",
    "query": {
      "mode": "PINNED",
      "execution_id": "EXEC-CREATOR-AUTORIZADO",
      "components": [{"type": "OPERATION", "code": "CREACION_PERFIL_LF"}],
      "include": ["PINNED_REVISION", "CHECKPOINT", "DEPENDENCIES", "EVIDENCE"]
    }
  }
}
```

La respuesta modular viaja en `result.component_readback`. El contador de RPC y los bytes de contexto van en `result.transport`. `transport.runtime_requests` cuenta la invocación interna al runtime. La duración completa se mide en el cliente por solicitud, desde el envío al caller hasta la recepción del JSON. La rama no llama al modelo.

## Verificación de integración adicional

```sh
node supabase/tests/lf_component_readback_transport_pg17.mjs . /ruta/a/pglite/dist
```

La prueba usa los dos handlers del candidato por HTTP local, un token RSA de fixture y PostgreSQL 17.5 en una transacción de solo lectura. Comprueba CURRENT, PINNED, UNDETERMINED, continuación por checkpoint, ACL, identidad incorrecta y delegación de la acción convencional. Los JWT de prueba verifican el código y sus límites de autorización en local.

| Caso, 20 muestras locales | p50 / p95 | Contexto LF | RPC | Modelos adicionales |
|---|---:|---:|---:|---:|
| CURRENT | 91,57 / 111,83 ms | 1.771 bytes | 1 | 0 |
| PINNED | 78,18 / 83,54 ms | 2.374 bytes | 1 | 0 |
| UNDETERMINED | 76,97 / 87,24 ms | 1.019 bytes | 1 | 0 |

## Verificación OIDC pendiente de publicación autorizada

El workflow existente `lf-customer-profile-creator-governance-caller.yml` incorpora un modo manual de verificación en `main`. Recibe el lote `readback_queries_json` generado por el cliente Adaptive Harness y usa la misma identidad OIDC del caller. El artefacto `lf-component-readback-probe` registra el run, ref, SHA, identidad, revisión, dependencias, checkpoint, latencia, RPC y bytes observados. El modo usa la rama de lectura del caller.

La verificación real requiere la autorización para hacer efectivo el candidato y una ejecución Creator vinculada a ese caller. La ejecución histórica 004 carece de los campos de vinculación a este workflow. Su pin sigue siendo referencia histórica y conserva su autoridad existente. La prueba de integración de esta propuesta no modifica producción.
