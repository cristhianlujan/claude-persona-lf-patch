# Selector de perfiles: cómo entra un perfil nuevo
<!-- indice: {"tarea": "Habilitar un perfil nuevo en el selector", "seccion": "selector-de-perfiles-cómo-entra-un-perfil-nuevo", "envio":"PR con migración y ready-to-merge"} -->

Un perfil se elige por sus datos. Registrar uno nuevo no exige editar el selector, otro perfil ni una función.

| Dato | Dónde vive | Qué decide |
|---|---|---|
| Descripción y evidencia | `public.lf_profile_selection_registry_v1`, en `CURRENT` | Si el modelo lo compara con el pedido |
| Canales | `public.lf_profile_selector_policy_v1.channels` | En qué canales se admite |
| Entrada | `lf_profile_selector_policy_v1.entry_policy` | `DIRECT`: pedidos iniciales y retornos. `DERIVATION_ONLY`: solo retornos de otra ejecución terminada |
| Autoridad de escritura | `public.lf_profile_write_authority_v1`, en `ACTIVE` | Qué operación puede abrir. Ser elegido no da permiso |
| Perfil por defecto | `public.lf_router_architecture_config_v1`, clave `FALLBACK_PROFILE` | Quién atiende un pedido inicial de PROGRAMACION aunque sea `DERIVATION_ONLY` |

La formalización del perfil (`private.lf_profile_formalization_apply_v1`) escribe las tres primeras filas.

**Consulta.** `public.lf_profile_selector_semantic_prepare_v2(pedido, canal, derivación, stage1)`. En un pedido inicial de LF,
`candidate_profiles` trae todos los perfiles vigentes y `admission_profile_codes` los que el canal admite.
Si el elegido no está admitido, `public.lf_router_profile_after_selection_v1` devuelve
`BLOCK_PROFILE_SELECTION_ADMISSION_RECONCILIATION_REQUIRED`. Se corrige el canal o la política del perfil, nunca la función.

**Entregas.** Un perfil no nombra a quién entrega: `target_profile` en su salida se rechaza con
`PROFILE_RESULT_DIRECT_TARGET_PROFILE_FORBIDDEN`. Termina y vuelve al Router, que elige con los datos vigentes.

Si necesita nombrar un destino en su texto, nombra la responsabilidad (`DATA_ANALYSIS`,
`SECURITY_ANALYSIS`, `PROCESS_ANALYSIS`, `QUALITY_REVIEW`), no el código.
Quién responde hoy por ella está en `private.lf_profile_capability_registry_v1`:

```sql
SELECT k.profile_code FROM private.lf_profile_capability_registry_v1 k
JOIN public.lf_profile_selection_registry_v1 r USING(profile_code)
WHERE k.capability_code=:responsabilidad AND k.status='CURRENT' AND r.descriptor_status='CURRENT'
ORDER BY 1;
```

Una fila es el perfil vigente. Ninguna o varias: el caso vuelve al Router, que decide con las descripciones.
Reemplazar a un perfil es pasar su fila a `DEPRECATED` y agregar la del nuevo, en una migración.

**Prueba.** `sandbox/lf_contract_gate_test/nucleo_ci/profile_selector_admission_pg17.py` registra un perfil inventado,
lo elige y le entrega un retorno sin cambiar ninguna función ni otro perfil.
