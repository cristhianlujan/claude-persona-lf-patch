# Transporte D de evidencia

## Entrada y selección

El consumidor de #6297 resuelve METHOD_PACK_REGISTRY@1 y EVIDENCE_LEDGER@1 por la política * READ_ONLY. En una sesión nueva con recibos admitidos, scripts/lf_profile_native_context.py (#6279) usa el adaptador de #6278. Aplica D cuando se reconstruye cada original autorizado y disminuye el coste total. Si no hay ahorro o falla la reconstrucción vuelve a A con originales autorizados. Si falta autoridad, recuperar la fuente vigente antes de consumirla. La selección no concede permisos. Los ocho candidatos originales no cambian.

## Salida y lectura después del Train

```sql
SELECT profile_code,method_id,family,coverage,bindings,last_use
FROM private.lf_profile_coverage_v1()
WHERE method_id='EVIDENCE_TRANSPORT_D' AND capability_code='EVIDENCE_LEDGER'
ORDER BY profile_code;

WITH methods AS (
 SELECT jsonb_array_elements(v.manifest#>'{contract,qualified_method_portfolio}') m
 FROM public.lf_capability_current c JOIN public.lf_capability_version_registry v
 USING(capability_code,version,manifest_sha256)
 WHERE c.capability_code='METHOD_PACK_REGISTRY'
)
SELECT m, public.lf_profile_update_verified_receipt_v1('METHOD_QUALIFICATION',
 (m->>'method_id')||'@'||(m->>'exact_version'),m->>'receipt_id',
 m->>'subject_sha256',m->>'source_head_sha') AS verified
FROM methods WHERE m->>'method_id'='EVIDENCE_TRANSPORT_D';
```

Ejemplo esperado en Process Architect y todo consumidor compatible con ambas referencias. RESUELTA, EVIDENCE_TRANSPORT_D, familia EVIDENCE_TRANSPORT, versión 1.0.0, verified=true. El payload de selección toma method_id, exact_version, receipt_id, subject_sha256 y source_head_sha del objeto m. Conservar method_execution_permitted=false. RESUELTA indica disponibilidad. El uso efectivo se comprueba por ejecución con el binding y last_use.

## Evidencia y ciclo de vida

#6276 documenta la simulación ciega con 6 casos, 3 rondas, 2 jueces y un redactor por variante. A 96,88 y D 98,54 sin errores críticos. La reducción de 6057 a 3595 tokens corresponde al paquete repetido. No implica superioridad general. El recibo acredita el código publicado en #6279 y la decisión documentada, sin simular uso productivo.

Alta ACTIVE en 1.1.0 con recibo exacto. Una revisión nueva requiere otra versión y recibo. Para retirar por Train, promover 1.0.0 con fn_lf_capability_promote_v1 y el hash vigente de 1.1.0, verificar ausencia de D en sesiones nuevas y conservar los pines históricos. La reversión del catálogo no modifica el adaptador ya publicado.
