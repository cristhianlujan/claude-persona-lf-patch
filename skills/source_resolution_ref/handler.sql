-- Candidate source only; installed by PG17 in savepoint. No grants or runtime activation.
CREATE FUNCTION public.lf_skill_h_source_resolution_ref_v1(p_input jsonb) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO pg_catalog,public,extensions,saly AS $f$
DECLARE p text; source_binding jsonb; x jsonb; b jsonb; e public.lf_operation_execution%ROWTYPE; business text; rows jsonb; ids jsonb; scope jsonb; denied text;
BEGIN
 x:=p_input->'request';
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_input->>'execution_id' AND status='IN_PROGRESS';
 IF NOT FOUND THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','IDENTITY_CONTEXT_OR_PIN_MISMATCH'); END IF;
 business:=CASE WHEN e.operation_code='EJECUCION_PERFIL_LF' THEN e.manifest#>>'{router_profile_handoff,business}' ELSE e.manifest->>'business' END;
 b:=e.manifest->'source_resolution_context';
 SELECT cur.manifest_sha256,r.manifest->'source_contracts'->business INTO p,source_binding FROM public.lf_capability_current cur
 JOIN public.lf_capability_version_registry r USING(capability_code,version,manifest_sha256)
 JOIN public.lf_skill_selection_registry_v1 d ON d.skill_code=cur.capability_code
 JOIN public.lf_capability_current src ON src.capability_code=r.manifest->'source_contracts'->business->'source_policy'->>'capability_code'
 JOIN public.lf_capability_version_registry sr ON sr.capability_code=src.capability_code AND sr.version=src.version AND sr.manifest_sha256=src.manifest_sha256
 WHERE src.version=r.manifest->'source_contracts'->business->'source_policy'->>'version' AND src.manifest_sha256=r.manifest->'source_contracts'->business->'source_policy'->>'manifest_sha256'
 AND sr.manifest->'contract'->>'policy_sha256'=r.manifest->'source_contracts'->business->'source_policy'->>'policy_sha256'
 AND cur.capability_code='SOURCE_RESOLUTION_REF' AND d.descriptor_status='CURRENT' AND d.descriptor->>'capability_manifest_sha256'=cur.manifest_sha256;
 IF p IS NULL OR source_binding IS NULL OR jsonb_typeof(b) IS DISTINCT FROM 'object' OR x IS NULL OR x IS DISTINCT FROM b->'request' OR b->'source_contract' IS DISTINCT FROM source_binding
 OR x->>'source_ref' IS DISTINCT FROM source_binding->>'source_ref' OR x->>'business' IS DISTINCT FROM business OR x->>'business' IS DISTINCT FROM source_binding->>'business'
 OR x->>'project' IS DISTINCT FROM source_binding->>'project' OR x->>'operation_code' IS DISTINCT FROM e.operation_code OR x->>'target' IS DISTINCT FROM e.target_code THEN
  RETURN jsonb_build_object('status','BLOCKED','blocking_code','IDENTITY_CONTEXT_OR_PIN_MISMATCH'); END IF;
 SELECT coalesce(jsonb_agg(to_jsonb(r)||jsonb_build_object('version_number',iv.version_number,'metadata',jsonb_strip_nulls(jsonb_build_object('applies_to',iv.metadata->'applies_to','applies_to_proposed',iv.metadata->'applies_to_proposed','effective_use_state',iv.metadata->'effective_use_state','retired_from_selection',iv.metadata->'retired_from_selection','replaced_by_code',iv.metadata->'replaced_by_code','usage_rule',iv.metadata->'usage_rule','token_role',iv.metadata->'token_role','kind',iv.metadata->'kind','alias_target_code',iv.metadata->'alias_target_code','duplicate_of_code',iv.metadata->'duplicate_of_code'))) ORDER BY r.element_code),'[]'::jsonb),
        coalesce(jsonb_agg(r.version_id ORDER BY r.element_code),'[]'::jsonb)
 INTO rows,ids FROM saly.resolve_identity(x->>'project',x->>'channel',x->>'audience',(x->>'as_of')::timestamptz) r
 JOIN saly.identity_versions iv ON iv.id=r.version_id;
 IF ids IS DISTINCT FROM b->'version_ids' THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','IDENTITY_VERSION_SET_DRIFT'); END IF;
 IF business='LF' THEN
  -- LF has no medium-use classification authority; expose only read evidence.
  SELECT jsonb_build_object('selected_count',0,'omitted_count',jsonb_array_length(rows),'omitted',coalesce(jsonb_agg(jsonb_build_object('element_code',r->>'element_code','reason','SIN_CLASIFICAR')),'[]'::jsonb)) INTO scope FROM jsonb_array_elements(rows) r;
 ELSE
 BEGIN
  scope:=saly.creative_item_context_medium_v3((b->>'item_id')::bigint,x->>'medium');
 EXCEPTION WHEN raise_exception THEN
  IF SQLERRM<>'SALY_MEDIUM_UNKNOWN' THEN RAISE; END IF;
  denied:=SQLERRM;
 END;
 END IF;
 -- Completion is a read receipt, not permission to produce.
 RETURN jsonb_build_object('status','COMPLETED','resolved',rows,'medium_selection',scope,
   'medium_error',denied,'manifest_sha256',p,'source_contract',source_binding,'effect_authority',false,'generation_authorized',false);
END $f$;
REVOKE ALL ON FUNCTION public.lf_skill_h_source_resolution_ref_v1(jsonb) FROM PUBLIC,anon,authenticated,service_role;
