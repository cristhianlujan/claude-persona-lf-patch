# Selector de skills y fallos de lectura · S v1

F/T04. Selector publicado en #6419. La selección del proveedor por contrato queda pendiente de aprobación y Train.
El selector opera sobre la ejecución del perfil. El tipo del objetivo procede de resolved_scope, no del tipo PERFIL del contenedor.

## API

### Proveedor de family_reuse_catalog

En public.lf_skill_selector_policy_v1, el campo applicability_contract.context_catalog identifica el catálogo. Para vincular otra skill se configura su política existente, sin editar la admisión. Ejemplo de fragmento del contrato

```json
{"context_catalog":"family_reuse_catalog","target_types":["PANTALLA","SCREEN"]}
```

La operación toma la unión de tipos declarados por las políticas habilitadas de ese catálogo. Si el tipo acreditado queda fuera de la unión, se devuelve SKIPPED con recibo. Si falta el tipo o no hay una política aplicable con una lista, se conserva la resolución canónica. Sin pantalla resuelta, el resultado es BLOCKED. El catálogo no autoriza una ejecución de skill.

Para cambiar de proveedor, transferir la clave de catálogo y la lista de tipos en una misma operación gobernada. Desactivar o retirar la clave excluye la política. Para revertir, restaurar la definición de #6419 y retirar solo la clave incorporada. Mantener los demás campos, pines e historial. Tras Train cotejar la huella del lector, los contratos marcados y las primeras admisiones. El ensayo catalog_policy_pg17.sql cambia de proveedor, desactiva la política y conserva la prueba de SALY.

- public.lf_profile_skill_invoke_selected_v1(execution_id, channel, skill_code, input, semantic_decision). Tras comprobar la selección, contrasta scope.target_type con applicability_contract.target_types de lf_skill_selector_policy_v1. En reanudación prima la evidencia de input_validate. La lista es opcional para skills sin restricción. Gobernanza admite PANTALLA y SCREEN. Una segunda skill del ensayo admite DOC. Se conservan las restricciones anteriores por evidencia.
- public.lf_profile_execution_context_admission_v1(execution_id). Fuera del ámbito de pantalla emite family_reuse_catalog con SKIPPED, reason, target_type y family_closure_verified=false. Una pantalla sin resolver devuelve SCREEN_NOT_RESOLVED con acción. Reproducir un paso limpio conserva su evidencia.
- public.lf_profile_native_bridge_prepare_v1 y public.lf_profile_skill_reconcile_late_v1 usan private.lf_profile_skill_route_v1(id, step, actor, skill, result). Es interna y no concede autoridad de efecto. La selección tardía conserva el PASS previo y detiene el paso de contexto antes de persistir un fallo como terminal.

| Entrada | Resultado | Acción |
|---|---|---|
| Tipo fuera del contrato | SKIPPED | Conservar recibo. Sin invocación ni ticket. |
| OBSERVATION, WARNING o FINDING con blocking=false y sin código bloqueante | Observación | Continuar con evidencia. |
| Fallo técnico o resultado incierto | BLOCKED | En GATE2 OIDC bajo registrador ENFORCED, leer D06 y reclamar la orden D07 exacta. Reparar y revalidar el mismo paso con el presupuesto original. Fuera del ámbito autorizado se devuelve bloqueo sin fabricar orden. |
| BUSINESS_DECISION_REQUIRED o HUMAN_DECISION_REQUIRED | HUMAN_DECISION_REQUIRED / ESPERAR | El consumidor OIDC conserva owner_question en profile-native-continuation.json. Formular la pregunta al dueño sin volcar el contexto en los logs. Reconsultar el mismo sujeto. El plazo usa el último progreso y max_idle de la política vigente. Al vencer leer la escalada del juez de plazos. Sin política, restaurarla antes de continuar. |

## Verificación y ciclo de vida

Ejecutar skill_scope_pg17.sql desde run_pg17.py. Se prueban la migración, su reversión, la reaplicación, dos contratos, el bridge, el registrador de fallos y el juez de plazo. Se simulan los servicios externos, la respuesta D07, la escritura limpia, el barrido y el escritor EKB. El caso SALY reproduce el alcance de Producto sin ejecutar efectos. La transición completa de recuperación se cubre por separado en d07_recorded_step_pg17.py.

Tras el Train releer los contratos y los dos eventos EKB de HARNESS-SKILL-SCOPE-001 y HARNESS-SKILL-ROUTE-001. En la próxima recurrencia comprobar D06 BLOCK, D07 OFFERED, CLAIMED y STEP_REVALIDATED con la misma ejecución, paso y presupuesto. Para una espera verificar el despacho del mismo sujeto y la escalada única al vencer. Si falla, detener la promoción y reconciliar el recibo. Para revertir después de publicar usar una migración sucesora con las cuatro definiciones previas, retirar solo la lista introducida y retirar el auxiliar tras verificar consumidores. Conservar recibos, pines y EKB.

## Disposición histórica de #6432

De 72 PASS con SCREEN_NOT_RESOLVED, 15 recibos de gobernanza debieron ser omisiones (6 MODULE, 7 PERFIL y 2 SKILL). Anotar la omisión mediante evidencia adicional. Conservar los resultados de Producto y Evidence. Tres errores J18 debieron detener el paso. Los tres están deprecados. Mantener esa disposición y reevaluar únicamente si se reactiva el objetivo en una ejecución sucesora.

De los 54 restantes, 52 tienen tipo ajeno a pantalla sin fallo de skill registrado. La clasificación de esas 52 es ERROR_TECNICO_NO_DETECTADO_EN_SU_MOMENTO por catálogo sin resolver. Consultar public.lf_eventos por el prefijo PROFILE.CONTEXT.S6419. sin alterar el paso original. Para 302CF290 y 4F357C91 falta tipo. Conservar la primera deprecada y revisar la fuente de la segunda antes de reutilizar ese PASS. No inferir cierre de familias de ninguno de los 72 recibos.

| Ejecución | Perfil | Objetivo | Código del recibo de skill | Disposición actual |
|---|---|---|---|---|
| EXEC-PROFILE-GATE2-069DF12DBADB89D83C622CEB | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | DB | — | Deprecada |
| EXEC-PROFILE-GATE2-07FFAD080D384B8065B55A21 | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | SKILL | SKILL_IG_PROFILE_SCOPE_INVALID | Deprecada |
| EXEC-PROFILE-GATE2-0AFA638FB4DACB34C5798A8B | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | OPERATION | — | COMPLETED |
| EXEC-PROFILE-GATE2-0EB827DC444E60904717AC2B | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | MODULE | — | Deprecada |
| EXEC-PROFILE-GATE2-1062AE840F5CE20EC3EF92F2 | PROCESS-ARCHITECT-LF | MODULE | — | COMPLETED |
| EXEC-PROFILE-GATE2-113D3D7B92B5F68C75449D9F | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | PERFIL | — | COMPLETED |
| EXEC-PROFILE-GATE2-134788F49BDE56D7FCD45AF1 | PROCESS-ARCHITECT-LF | MODULE | — | COMPLETED |
| EXEC-PROFILE-GATE2-1359A6115F52E57808E71545 | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | PERFIL | SKILL_IG_PROFILE_SCOPE_INVALID | Deprecada |
| EXEC-PROFILE-GATE2-13895D65783E93BAD510C433 | UI-ARCHITECT | PEDIDO_GRAFICO | — | COMPLETED |
| EXEC-PROFILE-GATE2-1DADB8862287D6E472371E12 | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | JUDGE | — | Deprecada |
| EXEC-PROFILE-GATE2-1EAA3F0DBC0BB13999E8DB10 | PROCESS-ARCHITECT-LF | MODULE | — | COMPLETED |
| EXEC-PROFILE-GATE2-2A156DDA7814931A37619CB4 | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | SKILL | — | Deprecada |
| EXEC-PROFILE-GATE2-2CCB067B738A96454F4B39AA | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | JUDGE | — | Deprecada |
| EXEC-PROFILE-GATE2-302CF290743EED602ACF6AD4 | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | Sin tipo | — | Deprecada |
| EXEC-PROFILE-GATE2-368B5433F3FC51BA3BB23921 | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | JUDGE | — | Deprecada |
| EXEC-PROFILE-GATE2-38C48E48D38ED1F696DC3B19 | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | COMPONENTE | — | ABANDONED |
| EXEC-PROFILE-GATE2-39562482D78066E24870ECAA | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | JUDGE | — | Deprecada |
| EXEC-PROFILE-GATE2-449C88552C40856B40313AAC | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | SKILL | — | COMPLETED |
| EXEC-PROFILE-GATE2-482DA9F06EEB85085B63BE36 | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | PERFIL | SKILL_IG_PROFILE_SCOPE_INVALID | Deprecada |
| EXEC-PROFILE-GATE2-4A2A5714EFF7D5B870245501 | UI-ARCHITECT | PEDIDO_GRAFICO | — | COMPLETED |
| EXEC-PROFILE-GATE2-4F357C91F4C45CA308F88D88 | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | Sin tipo | — | COMPLETED |
| EXEC-PROFILE-GATE2-546EA2EAD0A0C2B61445ED7E | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | DOC | — | Deprecada |
| EXEC-PROFILE-GATE2-54FDAFED41CEA1367C8B1269 | UI-ARCHITECT | PEDIDO_GRAFICO | — | COMPLETED |
| EXEC-PROFILE-GATE2-5663F6E1832394C147A8DED3 | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | SKILL | — | COMPLETED |
| EXEC-PROFILE-GATE2-5704F098047218EF5B1DD863 | PROCESS-ARCHITECT-LF | MODULE | — | Deprecada |
| EXEC-PROFILE-GATE2-5AC46897E1094A18963DFE23 | PROCESS-ARCHITECT-LF | MODULE | — | COMPLETED |
| EXEC-PROFILE-GATE2-62614B589C67E808E68D2323 | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | JUDGE | J18_NATIVE_SCOPE_OR_SOURCE_DRIFT | Deprecada |
| EXEC-PROFILE-GATE2-65B90140C481A7B6646432FE | PROCESS-ARCHITECT-LF | MODULE | — | Deprecada |
| EXEC-PROFILE-GATE2-6942C3B7B0767872BA1F1BF3 | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | JUDGE | — | Deprecada |
| EXEC-PROFILE-GATE2-69605D0F05BE386DFD888A19 | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | FUNCTION | — | COMPLETED |
| EXEC-PROFILE-GATE2-6AE144FE87258DD89950F6C3 | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | JUDGE | J18_NATIVE_SCOPE_OR_SOURCE_DRIFT | Deprecada |
| EXEC-PROFILE-GATE2-7017AB5FD8F956B2634738A3 | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | PERFIL | SKILL_IG_PROFILE_SCOPE_INVALID | Deprecada |
| EXEC-PROFILE-GATE2-70EA06C6F9368574E4615EA9 | EVIDENCE-LINEAGE-REVIEWER-LF | MODULE | SKILL_IG_PROFILE_SCOPE_INVALID | COMPLETED |
| EXEC-PROFILE-GATE2-811D9BE599DBA4E054C7179F | PROCESS-ARCHITECT-LF | MODULE | — | COMPLETED |
| EXEC-PROFILE-GATE2-817BA69A6C09243DBED72F78 | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | SKILL | — | Deprecada |
| EXEC-PROFILE-GATE2-81A51E1861F3427FC96F2442 | UI-ARCHITECT | PEDIDO_GRAFICO | — | COMPLETED |
| EXEC-PROFILE-GATE2-823C0D7FD408B8505EABE2B9 | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | PERFIL | — | COMPLETED |
| EXEC-PROFILE-GATE2-8A67CF4D41F475E8115BED4B | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | SKILL | — | COMPLETED |
| EXEC-PROFILE-GATE2-8B178C5F1B7DF9612463449E | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | PERFIL | — | Deprecada |
| EXEC-PROFILE-GATE2-8B3F56FFBC9BF5335A14F5F0 | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | SKILL | SKILL_IG_PROFILE_SCOPE_INVALID | Deprecada |
| EXEC-PROFILE-GATE2-8B4863041DE042E405503592 | QUALITY-PACK | MODULE | SKILL_IG_PROFILE_SCOPE_INVALID | COMPLETED |
| EXEC-PROFILE-GATE2-8D0F9161E3AB3CFAF12E182D | UI-ARCHITECT | PEDIDO_GRAFICO | — | COMPLETED |
| EXEC-PROFILE-GATE2-8D7B16B05A73DB33635F183A | PROCESS-ARCHITECT-LF | MODULE | — | COMPLETED |
| EXEC-PROFILE-GATE2-90FE3872BA0750150C590CA5 | UI-ARCHITECT | PEDIDO_GRAFICO | — | COMPLETED |
| EXEC-PROFILE-GATE2-94DC6803E169F4215903978C | UI-ARCHITECT | PEDIDO_GRAFICO | — | COMPLETED |
| EXEC-PROFILE-GATE2-97CD887148855EA5EF1F3654 | UI-ARCHITECT | PEDIDO_GRAFICO | — | COMPLETED |
| EXEC-PROFILE-GATE2-99C9AD5DC35B9C2ACA5C4945 | UI-ARCHITECT | PEDIDO_GRAFICO | — | COMPLETED |
| EXEC-PROFILE-GATE2-9D0A0A53F13D0EF73A73FA88 | EVIDENCE-LINEAGE-REVIEWER-LF | PERFIL | SKILL_IG_PROFILE_SCOPE_INVALID | ABANDONED |
| EXEC-PROFILE-GATE2-9F37B805BDAC56E5E4DF1E6F | UI-ARCHITECT | PEDIDO_GRAFICO | — | COMPLETED |
| EXEC-PROFILE-GATE2-9FDE843B1FF1A05DD38A9120 | PROCESS-ARCHITECT-LF | MODULE | — | COMPLETED |
| EXEC-PROFILE-GATE2-A2655143696490D667F85D16 | PROCESS-ARCHITECT-LF | MODULE | — | COMPLETED |
| EXEC-PROFILE-GATE2-AA6351B98F48BBDECAE5414B | UI-ARCHITECT | PEDIDO_GRAFICO | — | Deprecada |
| EXEC-PROFILE-GATE2-B7A11ACAAD4C6FE7B3F72DC5 | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | PERFIL | — | Deprecada |
| EXEC-PROFILE-GATE2-BCB386226D12FF2C9C91A18C | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | SKILL | — | COMPLETED |
| EXEC-PROFILE-GATE2-BD413AFCB5283957990F1173 | UI-ARCHITECT | PEDIDO_GRAFICO | — | COMPLETED |
| EXEC-PROFILE-GATE2-BE40EEA7FB645874003AAD3D | PROCESS-ARCHITECT-LF | MODULE | — | Deprecada |
| EXEC-PROFILE-GATE2-C2B8AA1239AD26775BB0E95E | EVIDENCE-LINEAGE-REVIEWER-LF | PERFIL | SKILL_IG_PROFILE_SCOPE_INVALID | ABANDONED |
| EXEC-PROFILE-GATE2-C41ECAAE91C43CA043CA8763 | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | SKILL | — | Deprecada |
| EXEC-PROFILE-GATE2-C7AD3128C890495D3015333A | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | DB | — | Deprecada |
| EXEC-PROFILE-GATE2-C888D17A2A12EC0951179A3B | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | PERFIL | SKILL_IG_PROFILE_SCOPE_INVALID | ABANDONED |
| EXEC-PROFILE-GATE2-C9F5A3DB9A8B7ECE5F1DD68E | QUALITY-PACK | MODULE | SKILL_IG_PROFILE_SCOPE_INVALID | COMPLETED |
| EXEC-PROFILE-GATE2-D006F01C7817C245E34EECF0 | UI-ARCHITECT | PEDIDO_GRAFICO | — | COMPLETED |
| EXEC-PROFILE-GATE2-D23DD12EFF8F3EE948780EF2 | QUALITY-PACK | MODULE | SKILL_IG_PROFILE_SCOPE_INVALID | COMPLETED |
| EXEC-PROFILE-GATE2-D5354646E689A80419E58CB9 | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | Sin tipo | J18_PILOT_PARENT_REQUIRED | Deprecada |
| EXEC-PROFILE-GATE2-E034F337A0B7F533D8993026 | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | JUDGE | — | Deprecada |
| EXEC-PROFILE-GATE2-E3E56396F5087C8202E49B41 | PROCESS-ARCHITECT-LF | MODULE | — | COMPLETED |
| EXEC-PROFILE-GATE2-E6FDA4B8EA534239A1B30B41 | PRODUCT-DIRECTOR-LF | MODULE | SKILL_IG_PROFILE_SCOPE_INVALID | COMPLETED |
| EXEC-PROFILE-GATE2-F0FB88C2E69FE9A3048B694B | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | PERFIL | SKILL_IG_PROFILE_SCOPE_INVALID | Deprecada |
| EXEC-PROFILE-GATE2-F666B6EAC78FA6EFCF830EC1 | UI-ARCHITECT | PEDIDO_GRAFICO | — | COMPLETED |
| EXEC-PROFILE-GATE2-FAB5344CF997D92C81FA20B2 | SYSTEMIC-ROOT-CAUSE-REPAIR-LF | SKILL | — | Deprecada |
| EXEC-PROFILE-GATE2-FE7FADECF02420F95D2CC6C9 | UI-ARCHITECT | PEDIDO_GRAFICO | — | Deprecada |
| EXEC-PROFILE-GATE2-FFEC837840DB3A1BCD4F439C | QUALITY-PACK | MODULE | SKILL_IG_PROFILE_SCOPE_INVALID | COMPLETED |
