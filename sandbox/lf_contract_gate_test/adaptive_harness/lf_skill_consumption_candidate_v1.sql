-- Projection for the process_map deliverable. Reconstruct precisely the two
-- row sets hashed by lf_skill_h_lf_process_flow_map_v1. Never resolve a
-- historical invocation by reading a more recent version of the catalogue.
CREATE FUNCTION private.lf_process_map_use_v1(policy jsonb, screen_code text, result0 jsonb)
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SET search_path=pg_catalog AS $map$
DECLARE
 screens jsonb:=result0->'screens'; edges jsonb:=result0->'transitions';
 refs jsonb:=result0->'source_refs';
 sr text:='supabase://lf_ops.pantallas?module_code='||(policy->>'module_code');
 er text:='supabase://lf_ops.estados_transiciones?entity_type='||(policy->>'entity_type');
 snapshot jsonb; selected_code text:=screen_code; description text; ref text:=sr;
BEGIN
 IF (result0->>'status' IN ('MAP_READY','MAP_READY_WITH_FINDINGS')
     AND result0->'no_write'='true'::jsonb AND result0->'production_verified'='false'::jsonb
     AND jsonb_typeof(screens)='array' AND jsonb_typeof(edges)='array'
     AND jsonb_typeof(refs)='array' AND refs#>>'{0,ref}'=sr AND refs#>>'{1,ref}'=er
     AND policy->>'module_code' ~ '[^[:space:]]' AND policy->>'entity_type' ~ '[^[:space:]]'
     AND jsonb_typeof(policy->'maximum_rows_per_source')='number') IS NOT TRUE
 THEN RETURN NULL; END IF;
 IF jsonb_array_length(refs)<>2 OR jsonb_array_length(screens) NOT BETWEEN 1 AND 1000
    OR jsonb_array_length(edges) NOT BETWEEN 1 AND 1000
    OR greatest(jsonb_array_length(screens),jsonb_array_length(edges)) >
       (policy->>'maximum_rows_per_source')::numeric
 THEN RETURN NULL; END IF;

 SELECT jsonb_agg(jsonb_build_object('codigo',s->'screen_code','nombre',s->'name',
          'descripcion',s->'description','estado',s->'definition_status',
          'allowed_profiles',s->'allowed_profiles') ORDER BY s->>'screen_code')
 INTO snapshot FROM jsonb_array_elements(screens) s
 HAVING count(DISTINCT s->>'screen_code')=count(*)
    AND bool_and((jsonb_typeof(s->'screen_code')='string' AND s->>'screen_code' ~ '[^[:space:]]'
       AND s->>'source_ref'=sr||'#'||(s->>'screen_code')
       AND s->>'definition_status' ~ '[^[:space:]]' AND s->>'responsible_owner'='NOT_DOCUMENTED'
       AND jsonb_typeof(s->'allowed_profiles')='array'
       AND jsonb_typeof(s->'description') IN ('string','null')) IS TRUE);
 IF snapshot IS NULL OR refs#>>'{0,sha256}' IS DISTINCT FROM
      encode(sha256(convert_to(snapshot::text,'UTF8')),'hex') THEN RETURN NULL; END IF;

 SELECT jsonb_agg(t-'source_ref' ORDER BY t->>'transition_code')
 INTO snapshot FROM jsonb_array_elements(edges) t
 HAVING count(DISTINCT t->>'transition_code')=count(*)
    AND bool_and((t->'entity_type'=policy->'entity_type'
       AND t->>'source_ref'=er||'#'||(t->>'transition_code')
       AND t->>'transition_code' ~ '[^[:space:]]' AND t->>'from_state_code' ~ '[^[:space:]]'
       AND t->>'to_state_code' ~ '[^[:space:]]' AND t->>'action_code' ~ '[^[:space:]]'
       AND t->>'status' ~ '[^[:space:]]' AND t ? 'required_permission_code'
       AND jsonb_typeof(t->'audit_required')='boolean'
       AND jsonb_typeof(t->'requires_comment')='boolean'
       AND jsonb_typeof(t->'requires_idempotency_key')='boolean') IS TRUE);
 IF snapshot IS NULL OR refs#>>'{1,sha256}' IS DISTINCT FROM
      encode(sha256(convert_to(snapshot::text,'UTF8')),'hex') THEN RETURN NULL; END IF;

 -- A screen request never falls back to a neighbour. For a module the
 -- descriptions are an inventory, not a screen-to-transition mapping.
 IF selected_code IS NOT NULL OR jsonb_array_length(screens)=1 THEN
   SELECT s->>'screen_code',s->>'description',s->>'source_ref'
   INTO selected_code,description,ref FROM jsonb_array_elements(screens) s
   WHERE screen_code IS NULL OR s->>'screen_code'=screen_code;
 ELSE
   SELECT string_agg((s->>'screen_code')||': '||(s->>'description'),chr(10)
            ORDER BY (s->>'screen_code') COLLATE "C")
   INTO description FROM jsonb_array_elements(screens) s WHERE s->>'description' ~ '[^[:space:]]';
 END IF;
 IF (description ~ '[^[:space:]]') IS NOT TRUE THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('as_is',description,'source_ref',ref,'screen_code',selected_code,
   'output_sha256',encode(sha256(convert_to(result0::text,'UTF8')),'hex'));
END $map$;
REVOKE ALL ON FUNCTION private.lf_process_map_use_v1(jsonb,text,jsonb) FROM PUBLIC;

-- The same test protects the proposed step 50 and the persisted 50/70 pair.
-- The selection and its output are read from the ledger, not the proposal.
CREATE FUNCTION private.lf_process_map_bound_v1(parent_id text, run_id text, candidate jsonb)
RETURNS boolean LANGUAGE sql STABLE SET search_path=pg_catalog AS $bound$
 SELECT EXISTS (
   SELECT FROM public.lf_skill_invocation_v1 i
   JOIN public.lf_operation_execution e ON e.execution_id=i.parent_execution_id
   JOIN public.lf_profile_skill_selection_receipt_v1 c ON c.skill_run_id=i.skill_run_id
      AND c.parent_execution_id=i.parent_execution_id AND c.skill_code=i.skill_code
   JOIN public.lf_operation_execution_steps s ON s.execution_id=e.execution_id
      AND s.step_id='input_validate' AND s.step_order=40 AND s.status='STEP_PASS_WITH_EVIDENCE'
   CROSS JOIN LATERAL (SELECT c.selection_evidence->'selection_evidence' AS chosen,
                              s.evidence_payload->'resolved_scope' AS scope0,
                              e.manifest->'skill_selection_decision' AS decision,
                              e.manifest#>'{router_profile_handoff,scope}' AS admitted) v
   CROSS JOIN LATERAL (SELECT private.lf_process_map_use_v1(
      v.chosen->'map_scope',v.chosen->>'map_screen_code',i.output) AS projection OFFSET 0) u
   WHERE i.parent_execution_id=parent_id AND i.skill_run_id=run_id AND i.status='COMPLETED'
     AND i.profile_code=e.target_code AND c.profile_code=e.target_code
     AND e.operation_code='EJECUCION_PERFIL_LF' AND candidate->>'business'='LF'
     AND e.manifest#>>'{router_profile_handoff,business}'=candidate->>'business'
     AND e.manifest#>>'{router_profile_handoff,channel}'=c.channel
     AND c.selection_evidence @> jsonb_build_object('execution_id',parent_id,'skill_code',i.skill_code,
          'channel',c.channel,'selection_mode',c.selection_mode)
     AND c.selection_sha256=encode(sha256(convert_to(c.selection_evidence::text,'UTF8')),'hex')
     -- Reconstruct the published pre-40 CONTEXT_PACK input. Recomputing
     -- a receipt digest cannot change the request bound by the invocation.
     AND to_jsonb(i)->>'input_sha256'=encode(sha256(convert_to(jsonb_build_object(
       'execution_id',parent_id,'request_text',e.manifest#>>'{router_profile_handoff,literal_request}',
       'profile_code',e.target_code,'scope',v.scope0,'consumer','CONTEXT_PACK',
       'pantalla_codigo',v.scope0->>'resolved_screen_code')::text,'UTF8')),'hex')
     AND NOT EXISTS (SELECT FROM (VALUES
       (v.admitted->>'resolved_screen_code',v.chosen->>'map_screen_code'),
       (v.admitted->>'module_code',v.chosen#>>'{map_scope,module_code}'),
       (v.admitted->>'entity_type',v.chosen#>>'{map_scope,entity_type}')
     ) AS t(supplied,bound) WHERE supplied IS NOT NULL AND supplied IS DISTINCT FROM bound)
     -- Compare to the original bound decision, never to a later catalogue.
     AND CASE WHEN c.selection_mode='SEMANTIC_DESCRIPTOR' THEN
       jsonb_typeof(v.decision->'selected_skill_codes')='array'
       AND v.decision->'selected_skill_codes' ? i.skill_code
       AND v.chosen->'descriptor_revision'=v.decision->'descriptor_revisions'->i.skill_code
       AND v.chosen->>'descriptor_revision' ~ '[^[:space:]]'
       AND v.chosen->>'review_mode'='CURRENT_CONTEXT_REVIEW'
       AND v.chosen->'review_mode'=v.decision->'review_mode'
       AND v.chosen->>'reason'=btrim(v.decision->>'reason')
       AND v.chosen->'evidence_refs'=v.decision->'evidence_refs'
       AND EXISTS (SELECT FROM jsonb_array_elements(CASE
         WHEN jsonb_typeof(v.decision->'evidence_refs')='array' THEN v.decision->'evidence_refs' END) ref
         WHERE ref=v.chosen->'source_ref' OR (ref->>'skill_code'=i.skill_code
           AND ref->'source_revision'=v.chosen->'descriptor_revision'
           AND (NOT ref ? 'source_ref' OR ref->'source_ref'=v.chosen->'source_ref')))
     ELSE c.selection_mode IN ('DETERMINISTIC_INPUT_UNIQUE','DETERMINISTIC_POLICY')
       AND v.chosen->>'source_revision' ~ '[^[:space:]]'
       AND (c.selection_mode='DETERMINISTIC_POLICY' OR v.decision IS NULL)
     END
     AND v.chosen ? 'map_screen_code'
     AND (v.chosen->>'map_screen_code') IS NOT DISTINCT FROM (v.scope0->>'resolved_screen_code')
     AND private.lf_map_scope_match_v1(v.chosen->'map_scope',v.scope0,
       e.manifest#>>'{router_profile_handoff,literal_request}',c.selection_mode='SEMANTIC_DESCRIPTOR')
     AND v.chosen->'map_use'=u.projection-'as_is'
     AND i.evidence_ref='SKILLRUN:'||run_id||':'||(u.projection->>'output_sha256')
     AND candidate#>'{process,as_is}'=u.projection->'as_is'
     AND (SELECT count(*)=1 AND bool_and((r->>'skill_code'=i.skill_code
         AND (NOT r ? 'effect_authorized' OR r->'effect_authorized'='false'::jsonb)
         AND (NOT r->'result' ? 'skill_code' OR r#>>'{result,skill_code}'=i.skill_code)
         AND (NOT r->'result' ? 'profile_code' OR r#>>'{result,profile_code}'=i.profile_code)
         AND r#>>'{result,skill_run_id}'=run_id AND r#>>'{result,status}'='COMPLETED' AND r#>>'{result,parent_execution_id}'=parent_id
         AND r#>'{result,output}'=i.output AND r#>>'{result,evidence_ref}'=i.evidence_ref
         AND r#>>'{result,selection_mode}'=c.selection_mode
         AND r#>'{result,selection_receipt}'=c.selection_evidence
         AND r#>'{result,map_use}'=u.projection) IS TRUE)
       FROM jsonb_array_elements(CASE
         WHEN jsonb_typeof(s.evidence_payload->'skill_execution_receipts')='array'
         THEN s.evidence_payload->'skill_execution_receipts' END) r
       WHERE r->>'skill_code'=i.skill_code OR r#>>'{result,skill_run_id}'=run_id)
     -- Require the map receipt and reject contradictory evidence for this
     -- conclusion. Run references are checked by the common consumer.
     AND (SELECT bool_or(ref IN (i.evidence_ref,'supabase://public.lf_skill_invocation_v1/'||run_id,
                               'supabase://public/lf_skill_invocation_v1/'||run_id))
          AND bool_and((CASE
            WHEN starts_with(ref,'supabase://lf_ops.pantallas?') THEN
              ref IN (u.projection->>'source_ref',i.output#>>'{source_refs,0,ref}')
              OR (u.projection->>'screen_code' IS NULL AND EXISTS (
                SELECT FROM jsonb_array_elements(CASE WHEN jsonb_typeof(i.output->'screens')='array'
                  THEN i.output->'screens' END) s0
                WHERE s0->>'source_ref'=ref AND s0->>'description' ~ '[^[:space:]]'))
            ELSE true END) IS TRUE)
       FROM jsonb_array_elements(CASE
         WHEN jsonb_typeof(candidate->'evidence_map')='array' THEN candidate->'evidence_map' END) m
       CROSS JOIN LATERAL (SELECT m->>'source_ref' AS ref) citation
       WHERE jsonb_typeof(m->'supports')='array' AND m->'supports' ? 'process.as_is')
 )
$bound$;
REVOKE ALL ON FUNCTION private.lf_process_map_bound_v1(text,text,jsonb) FROM PUBLIC;

-- Check the whole list. An extra invocation reference cannot be hidden by
-- one valid citation. Other skills of this parent can provide context.
CREATE FUNCTION private.lf_profile_skill_refs_valid_v1(parent_id text, run_id text, refs jsonb, render_ref text)
RETURNS boolean LANGUAGE sql STABLE SET search_path=pg_catalog AS $refs$
 SELECT jsonb_typeof(refs)='array' AND NOT EXISTS (
   SELECT FROM jsonb_array_elements(CASE WHEN jsonb_typeof(refs)='array' THEN refs END) v
   CROSS JOIN LATERAL (SELECT v#>>'{}' AS ref) t
   WHERE jsonb_typeof(v)<>'string' OR ref !~ '[^[:space:]]'
      OR (render_ref IS NOT NULL AND starts_with(ref,'supabase://saly.creative_renders_v1/')
          AND ref<>render_ref)
      OR ((starts_with(ref,'SKILLRUN:') OR starts_with(ref,'supabase://public.lf_skill_invocation_v1/')
           OR starts_with(ref,'supabase://public/lf_skill_invocation_v1/')) AND NOT EXISTS (
        SELECT FROM public.lf_skill_invocation_v1 i
        JOIN public.lf_profile_skill_selection_receipt_v1 c
          USING(parent_execution_id,skill_run_id,profile_code,skill_code)
        WHERE i.parent_execution_id=parent_id AND i.status='COMPLETED'
          AND (i.skill_run_id=run_id OR i.skill_code<>(SELECT skill_code FROM public.lf_skill_invocation_v1
               WHERE parent_execution_id=parent_id AND skill_run_id=run_id))
          AND i.evidence_ref='SKILLRUN:'||i.skill_run_id||':'||encode(sha256(convert_to(i.output::text,'UTF8')),'hex')
          AND ref IN (i.evidence_ref,'supabase://public.lf_skill_invocation_v1/'||i.skill_run_id,
              'supabase://public/lf_skill_invocation_v1/'||i.skill_run_id)
      )))
$refs$;
REVOKE ALL ON FUNCTION private.lf_profile_skill_refs_valid_v1(text,text,jsonb,text) FROM PUBLIC;

-- One material-use decision for the proposed step 50 and the stored 50 used
-- at step 70. This function cannot return a final or prechecked link.
CREATE FUNCTION private.lf_profile_skill_use_v1(
 p_parent_execution_id text, p_skill_run_id text, candidate jsonb
) RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path=pg_catalog AS $$
DECLARE
 i public.lf_skill_invocation_v1%ROWTYPE;
 c public.lf_profile_skill_selection_receipt_v1%ROWTYPE;
 e public.lf_operation_execution%ROWTYPE;
 s40 public.lf_operation_execution_steps%ROWTYPE;
 findings text[]:=ARRAY[]::text[];
 supported text; receipts jsonb; sources text[]; output_digest text; render_ref text;
 clean constant text:='STEP_PASS_WITH_EVIDENCE';
BEGIN
 SELECT * INTO e FROM public.lf_operation_execution WHERE execution_id=p_parent_execution_id;
 SELECT * INTO i FROM public.lf_skill_invocation_v1
 WHERE parent_execution_id=p_parent_execution_id AND skill_run_id=p_skill_run_id;
 SELECT * INTO c FROM public.lf_profile_skill_selection_receipt_v1
 WHERE parent_execution_id=p_parent_execution_id AND skill_run_id=p_skill_run_id;
 SELECT * INTO s40 FROM public.lf_operation_execution_steps
 WHERE execution_id=p_parent_execution_id AND step_order=40 AND step_id='input_validate';
 output_digest:=encode(sha256(convert_to(i.output::text,'UTF8')),'hex');
 sources:=ARRAY[i.evidence_ref, 'supabase://public.lf_skill_invocation_v1/'||i.skill_run_id,
                'supabase://public/lf_skill_invocation_v1/'||i.skill_run_id];
 IF (e.operation_code='EJECUCION_PERFIL_LF' AND e.target_code=i.profile_code
     AND i.status='COMPLETED' AND jsonb_typeof(i.output)='object'
     AND i.output<>'{}'::jsonb AND i.evidence_ref='SKILLRUN:'||i.skill_run_id||':'||output_digest
     AND i.skill_run_id ~ '[^[:space:]]' AND i.skill_code ~ '[^[:space:]]'
     AND NOT EXISTS (SELECT FROM public.lf_skill_invocation_v1 sibling
       WHERE sibling.parent_execution_id=p_parent_execution_id
         AND sibling.evidence_ref=i.evidence_ref AND sibling.skill_run_id<>p_skill_run_id)) IS NOT TRUE
 THEN findings:=array_append(findings,'INVOCATION_NOT_BOUND'); END IF;

 IF (c.profile_code=i.profile_code AND c.skill_code=i.skill_code
     AND c.channel=e.manifest#>>'{router_profile_handoff,channel}'
     AND c.selection_evidence->'execution_id'=to_jsonb(i.parent_execution_id)
     AND c.selection_evidence->'skill_code'=to_jsonb(i.skill_code)
     AND c.selection_evidence->'channel'=to_jsonb(c.channel)
     AND c.selection_evidence->'selection_mode'=to_jsonb(c.selection_mode)
     AND c.selection_sha256=encode(sha256(convert_to(c.selection_evidence::text,'UTF8')),'hex')
     AND CASE WHEN c.selection_mode IN ('DETERMINISTIC_INPUT_UNIQUE','DETERMINISTIC_POLICY')
           THEN jsonb_typeof(c.selection_evidence#>'{selection_evidence,source_revision}')='string'
            AND c.selection_evidence#>>'{selection_evidence,source_revision}' ~ '[^[:space:]]'
          WHEN c.selection_mode='SEMANTIC_DESCRIPTOR'
           THEN jsonb_typeof(c.selection_evidence#>'{selection_evidence,descriptor_revision}')='string'
            AND c.selection_evidence#>>'{selection_evidence,descriptor_revision}' ~ '[^[:space:]]'
          ELSE false END) IS NOT TRUE
 THEN findings:=array_append(findings,'SELECTION_NOT_BOUND'); END IF;

 IF (s40.evidence_payload#>>'{scope_authority_packet,execution_id}'=p_parent_execution_id
     AND s40.evidence_payload#>'{scope_authority_packet,sha256}'=s40.evidence_payload->'scope_authority_packet_sha256'
     AND s40.evidence_payload->>'scope_authority_packet_sha256'='sha256:'||
       encode(sha256(convert_to(((s40.evidence_payload->'scope_authority_packet')-'sha256')::text,'UTF8')),'hex')) IS NOT TRUE
 THEN findings:=array_append(findings,'SCOPE_40_NOT_BOUND'); END IF;
 receipts:=s40.evidence_payload->'skill_execution_receipts';
 IF s40.status IS DISTINCT FROM clean OR
   (SELECT count(*) FROM jsonb_array_elements(CASE WHEN jsonb_typeof(receipts)='array' THEN receipts END) r
     WHERE r->'skill_code'=to_jsonb(i.skill_code) OR r#>>'{result,skill_run_id}'=i.skill_run_id)<>1 OR NOT EXISTS (
   SELECT FROM jsonb_array_elements(CASE WHEN jsonb_typeof(receipts)='array' THEN receipts END) r
   WHERE r->'skill_code'=to_jsonb(i.skill_code)
     AND coalesce(r->'effect_authorized','false'::jsonb)='false'::jsonb AND (
     (r->>'status'='DEFERRED_NATIVE_SPEC_REQUIRED' AND r->'effect_authorized'='false'::jsonb
       AND NOT r ? 'result'
       AND EXISTS (SELECT FROM public.lf_skill_selector_policy_v1 p
         WHERE p.profile_code=i.profile_code AND p.skill_code=i.skill_code AND p.enabled
           AND p.applicability_contract#>'{native_spec_preparation,generic_auto_invoke}'='false'::jsonb))
     OR (NOT r ? 'status' AND r#>>'{result,status}'='COMPLETED'
       AND coalesce(r#>'{result,effect_authorized}','false'::jsonb)='false'::jsonb
       AND (NOT r->'result' ? 'skill_code' OR r#>>'{result,skill_code}'=i.skill_code)
       AND (NOT r->'result' ? 'profile_code' OR r#>>'{result,profile_code}'=i.profile_code)
       AND r#>'{result,skill_run_id}'=to_jsonb(i.skill_run_id)
       AND r#>'{result,parent_execution_id}'=to_jsonb(i.parent_execution_id)
       AND r#>'{result,output}'=i.output AND r#>'{result,evidence_ref}'=to_jsonb(i.evidence_ref)
       AND r#>'{result,selection_mode}'=to_jsonb(c.selection_mode)
       AND r#>'{result,selection_receipt}'=c.selection_evidence)))
 THEN findings:=array_append(findings,'RECEIPT_40_NOT_BOUND'); END IF;

 -- Resolve only transfers represented by the existing typed consumers.
 -- A shared subject, nested status, snapshot URI or later render cannot stand
 -- in for material used by an actual conclusion. No free-form value search.
 IF jsonb_typeof(c.selection_evidence#>'{selection_evidence,map_scope}')='object' THEN
   IF private.lf_process_map_bound_v1(p_parent_execution_id,p_skill_run_id,candidate)
   THEN supported:='process.as_is'; END IF;
 ELSIF i.output->>'schema_version'='LF_SKILL_NATIVE_REVIEW_OUTPUT_V1'
       AND i.output->>'skill_code'=i.skill_code AND i.output#>>'{result,skill_code}'=i.skill_code
       AND candidate->>'business'=e.manifest#>>'{router_profile_handoff,business}'
       AND i.output#>'{result,business}'=candidate->'business'
       AND i.output->'business'=candidate->'business'
       AND i.output->>'status'='COMPLETED' AND i.output#>'{result,no_write}'='true'::jsonb
       AND i.output->'write_performed'='false'::jsonb AND i.output->'effect_authority'='false'::jsonb
       AND i.output#>>'{result,status}'='REVIEW_READY_WITH_FINDINGS'
       AND i.output->>'runtime_blob_sha' ~ '^[a-f0-9]{40}$'
       AND i.output#>>'{server_checks,request_sha256}' ~ '^[a-f0-9]{64}$' THEN
   -- Data/Security use the skill finding ID and the profile conclusion ID.
   -- Programming links the reviewed ficha digest in its quote and binds a
   -- finding to the same receipt and responsible party.
   SELECT 'findings.'||(f->>'id') INTO supported
   FROM jsonb_array_elements(CASE WHEN jsonb_typeof(candidate->'evidence_map')='array'
          THEN candidate->'evidence_map' END) m
   JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(candidate->'findings')='array'
          THEN candidate->'findings' END) f ON f->'source_refs' ? (m->>'source_ref')
   WHERE m->>'source_ref'=ANY(sources) AND m->>'state'='RECIBO'
     AND m->'business'=candidate->'business'
     AND jsonb_typeof(m->'supports')='array' AND jsonb_typeof(f->'source_refs')='array'
     AND f->>'statement' ~ '[^[:space:]]' AND f->>'id' ~ '[^[:space:]]'
     AND EXISTS (
       SELECT FROM jsonb_array_elements(CASE WHEN jsonb_typeof(i.output#>'{result,findings}')='array'
         THEN i.output#>'{result,findings}' END) item
       WHERE CASE WHEN i.output->'result' ? 'ficha_sha256' THEN
           i.output#>>'{result,ficha_sha256}' ~ '^[a-f0-9]{64}$'
           AND jsonb_typeof(m->'quote')='string'
           AND m->>'quote'='Ficha sha256 '||(i.output#>>'{result,ficha_sha256}')||'.'
           AND m->'supports' ? (f->>'id') AND f->>'claim'='DECISION_PENDIENTE'
           AND f->>'statement'=format('La ficha de %s deja %s pendiente a cargo de %s.',
               i.output#>>'{result,modulo}',item->>'count',item->>'owner')
           AND EXISTS (
             SELECT FROM jsonb_array_elements(CASE WHEN jsonb_typeof(candidate->'requirements')='array'
               THEN candidate->'requirements' END) req
             JOIN LATERAL jsonb_array_elements(CASE WHEN jsonb_typeof(candidate->'delivery')='array'
               THEN candidate->'delivery' END) part ON part->'requirement_refs' ? (req->>'id')
             WHERE req->'owner_module'=i.output#>'{result,modulo}' AND m->'supports' ? (req->>'id')
               AND req->'finding_refs' ? (f->>'id') AND req->'source_refs' ? (m->>'source_ref')
               AND part->>'readiness'='BLOCKED'
               AND strpos(part->>'waiting_for',f->>'statement')>0)
           AND m->'supports' ? 'FICHA' AND item->>'kind'='PENDIENTE'
           AND jsonb_typeof(item->'count')='number'
           AND item->'count'=to_jsonb((SELECT count(DISTINCT x->>'id')
             FROM jsonb_array_elements(CASE WHEN jsonb_typeof(candidate->'findings')='array'
                THEN candidate->'findings' END) x
             WHERE x->>'who_notices'=item->>'owner' AND jsonb_typeof(x->'source_refs')='array'
               AND x->'source_refs' ? (m->>'source_ref')))
           AND f->>'who_notices'=item->>'owner' AND item->>'owner' ~ '[^[:space:]]'
         ELSE
           m->'supports' ? (f->>'id') AND jsonb_typeof(f->'skill_finding_refs')='array'
           AND f->'kind'=item->'kind' AND jsonb_typeof(item->'kind')='string'
           AND (i.skill_code<>'DATA_IMPACT_REVIEW' OR (
              m->'revision'=i.output->'runtime_blob_sha' AND m->'supports' ? (item->>'id')
              AND f->'statement'=item->'statement' AND m->'quote'=item->'statement'
              AND f->'skill_finding_refs'=jsonb_build_array(item->'id')))
           AND f->'skill_finding_refs' ? (item->>'id') AND item->>'id' ~ '[^[:space:]]'
           AND EXISTS (SELECT FROM jsonb_array_elements(CASE WHEN jsonb_typeof(candidate->'skill_runs')='array'
             THEN candidate->'skill_runs' END) run
             WHERE run->>'receipt_ref'=m->>'source_ref' AND run->>'skill_code'=i.skill_code
               AND run->'result_status'=i.output#>'{result,status}' AND run->>'used_for' ~ '[^[:space:]]')
         END)
   ORDER BY f->>'id' LIMIT 1;
 ELSIF i.output->>'schema_version'='SALY_VISUAL_CONTEXT_INVENTORY_V0_1' THEN
   -- Only the evidenced negative decision, never generation or a final render.
   IF i.skill_code='SALY_VISUAL_CONTEXT_INVENTORY' AND i.output->>'status'='SOURCE_INVENTORY_ONLY'
     AND i.output->>'business_code'=e.manifest#>>'{router_profile_handoff,business}'
     AND i.output#>>'{transport_receipt,execution_id}'=p_parent_execution_id
     AND i.output#>'{transport_receipt,selected_skill_codes}' ? i.skill_code
     AND i.output->'write_performed'='false'::jsonb AND i.output->'effect_authority'='false'::jsonb
     AND i.output->'image_generation_allowed'='false'::jsonb
     AND jsonb_typeof(i.output->'blocking_codes')='array'
     AND i.output->'blocking_codes' ? 'ACTIVE_STANDARD_NOT_RESOLVED'
     AND candidate->>'self_verdict'='NEEDS_INPUT' AND candidate->'blocked'='true'::jsonb
     AND candidate->'safe_assumptions_available'='false'::jsonb
     AND candidate->>'pipeline_action'='RETURN_TO_ORCHESTRATOR'
     AND candidate#>'{candidate_review,write_performed}'='false'::jsonb
     AND candidate#>'{candidate_review,source_inventory_status}'=i.output->'status'
     AND jsonb_typeof(candidate#>'{candidate_review,source_refs}')='array'
     AND candidate#>'{candidate_review,source_refs}' ?| sources
     AND EXISTS (SELECT FROM jsonb_array_elements(CASE WHEN jsonb_typeof(candidate->'missing_inputs')='array'
       THEN candidate->'missing_inputs' END) gap
       WHERE jsonb_typeof(gap)='string' AND strpos(gap#>>'{}',i.output->>'status')>0)
   THEN supported:='candidate_review.source_inventory_status'; END IF;
 ELSIF i.output->>'schema_version'='SALY_CREATIVE_FACTORY_SKILL_RESULT_V1' THEN
   -- The read-only snapshot is an input, never evidence that this skill
   -- produced a PNG. Bind the decision to both the precise render and run.
   render_ref:='supabase://saly.creative_renders_v1/'||(i.output#>>'{last_render,render_id}');
   IF i.skill_code='SALY_CREATIVE_FACTORY' AND to_regclass('saly.creative_renders_v1') IS NOT NULL
     AND i.output->>'execution_id'=p_parent_execution_id
     AND i.output->>'effect'='READ_ONLY' AND i.output->>'status'='READY'
     AND i.output->>'evidence_rule'='EDGE_COMPUTED_FROM_BYTES'
     AND jsonb_typeof(i.output->'layout')='string' AND i.output->>'layout' ~ '[^[:space:]]'
     AND candidate->'implementation_format'=i.output->'layout'
     AND candidate->>'status'='CANDIDATE_READ_ONLY'
     AND EXISTS (
       SELECT FROM jsonb_array_elements(CASE WHEN jsonb_typeof(candidate->'dimension_answers')='array'
         THEN candidate->'dimension_answers' END) d
       WHERE d->>'dimension'='VISUAL' AND d->>'answer'='DEFINIDA'
         AND jsonb_typeof(d->'source_refs')='array' AND d->'source_refs' ?| sources
         AND d->'source_refs' ? render_ref
         AND NOT EXISTS (SELECT FROM jsonb_array_elements_text(CASE WHEN jsonb_typeof(d->'source_refs')='array'
           THEN d->'source_refs' END) x WHERE starts_with(x,'supabase://saly.creative_renders_v1/') AND x<>render_ref))
   THEN
     IF EXISTS (
       SELECT FROM saly.creative_renders_v1 r
       WHERE r.id::text=i.output#>>'{last_render,render_id}'
         AND CASE WHEN pg_input_is_valid(i.output#>>'{last_render,created_at}','timestamptz')
               THEN (i.output#>>'{last_render,created_at}')::timestamptz=r.created_at ELSE false END
         AND r.order_id::text=i.output->>'order_id' AND r.item_id::text=i.output->>'item_id'
         AND r.layout=i.output->>'layout' AND r.created_at<=i.created_at
         AND r.evidence_source=i.output->>'evidence_rule'
         AND r.png_sha256 ~ '^[a-f0-9]{64}$' AND r.render_receipt->>'sha256'=r.png_sha256
         AND r.png_sha256=i.output#>>'{last_render,png_sha256}'
         AND r.render_receipt->>'width'=r.width::text AND r.render_receipt->>'height'=r.height::text
         AND r.width::text=i.output#>>'{last_render,width}' AND r.height::text=i.output#>>'{last_render,height}'
         AND candidate->>'size_or_coverage'=r.width::text||' × '||r.height::text||' px')
     THEN supported:='size_or_coverage'; END IF;
   END IF;

 END IF;
 IF supported IS NOT NULL AND EXISTS (
   SELECT FROM (
     SELECT x AS refs FROM jsonb_path_query(candidate,'strict $.** ? (exists (@.source_refs)).source_refs','{}',true) x
     UNION ALL
     SELECT jsonb_agg(m->'source_ref') FROM jsonb_array_elements(CASE
       WHEN jsonb_typeof(candidate->'evidence_map')='array' THEN candidate->'evidence_map' END) m
     WHERE m ? 'source_ref' HAVING count(*)>0
   ) lists WHERE private.lf_profile_skill_refs_valid_v1(p_parent_execution_id,p_skill_run_id,refs,render_ref) IS NOT TRUE
 ) THEN supported:=NULL; END IF;
 IF render_ref IS NOT NULL AND supported IS NULL THEN
   findings:=array_append(findings,'RENDER_USE_NOT_ATTESTED');
 END IF;
 IF supported IS NULL THEN findings:=array_append(findings,'OUTPUT_USE_50_NOT_BOUND'); END IF;


 RETURN jsonb_build_object('valid',cardinality(findings)=0,'findings',findings,'supported_path',supported,
   'output_sha256',output_digest,'selection_sha256',c.selection_sha256,'render_ref',render_ref,
   'scope_pin',s40.evidence_payload->'scope_authority_packet_sha256');
END $$;
REVOKE ALL ON FUNCTION private.lf_profile_skill_use_v1(text,text,jsonb) FROM PUBLIC;

-- Isolated candidate for an opt-in successor of a profile contract. No writer,
-- grant, activation or amendment of stored receipts. Keep historical pins.
-- A prepared review is a structural precheck. Only rereading 70 can return
-- LINKED, which documents the transfer, not the quality of the conclusion.
CREATE FUNCTION private.lf_profile_skill_consumption_v1(
 p_parent_execution_id text, p_skill_run_id text, p_review jsonb DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path=pg_catalog AS $$
DECLARE
 i public.lf_skill_invocation_v1%ROWTYPE;
 s50 public.lf_operation_execution_steps%ROWTYPE;
 s70 public.lf_operation_execution_steps%ROWTYPE;
 findings text[]; proof jsonb;
 candidate jsonb; digest50 text; review jsonb; judge_evidence jsonb;
 accepted_at timestamptz; render_ref text;
 clean constant text:='STEP_PASS_WITH_EVIDENCE';
BEGIN
 SELECT * INTO i FROM public.lf_skill_invocation_v1
 WHERE parent_execution_id=p_parent_execution_id AND skill_run_id=p_skill_run_id;
 SELECT * INTO s50 FROM public.lf_operation_execution_steps
 WHERE execution_id=p_parent_execution_id AND step_order=50 AND step_id='execute_profile';
 candidate:=s50.evidence_payload->'profile_output';
 proof:=private.lf_profile_skill_use_v1(p_parent_execution_id,p_skill_run_id,candidate);
 render_ref:=proof->>'render_ref';
 findings:=ARRAY(SELECT jsonb_array_elements_text(proof->'findings'));
 -- observed_at can refer to a previous, blocked attempt. A later timestamp
 -- alone cannot make a post-approval invocation eligible.
 accepted_at:=s50.observed_at;
 IF s50.updated_at>s50.observed_at AND EXISTS (
   SELECT FROM jsonb_array_elements(CASE WHEN jsonb_typeof(s50.evidence_payload->'attempt_history')='array'
     THEN s50.evidence_payload->'attempt_history' END) a
   WHERE a->>'outcome'='BLOCKED' AND a->>'code'='TESTING_OBLIGATIONS_REQUIRED_SKILL_MISSING'
     AND a#>>'{details,d06_decision}'='REPAIR' AND a#>>'{details,d06_receipt}' ~ '^[0-9a-f]{64}$'
     AND CASE WHEN pg_input_is_valid(a->>'at','timestamptz')
       THEN (a->>'at')::timestamptz BETWEEN s50.observed_at AND i.created_at ELSE false END)
 THEN accepted_at:=s50.updated_at; END IF;
 IF (i.created_at<=accepted_at) IS NOT TRUE
 THEN findings:=array_append(findings,'INVOCATION_TIME_NOT_BOUND'); END IF;
 digest50:=encode(sha256(convert_to(candidate::text,'UTF8')),'hex');
 IF (s50.status=clean AND jsonb_typeof(candidate)='object'
     AND s50.evidence_payload->>'raw_output_sha256'=digest50
     AND s50.evidence_payload->>'candidate_digest'='sha256:'||digest50) IS NOT TRUE
 THEN findings:=array_append(findings,'CANDIDATE_50_NOT_BOUND'); END IF;

 IF p_review IS NULL THEN
   SELECT * INTO s70 FROM public.lf_operation_execution_steps
   WHERE execution_id=p_parent_execution_id AND step_order=70 AND step_id='semantic_judge';
   IF (s70.status=clean AND s70.observed_at>=accepted_at) IS NOT TRUE
   THEN findings:=array_append(findings,'REVIEW_70_NOT_PERSISTED'); END IF;
 END IF;
 review:=coalesce(p_review,s70.evidence_payload)->'semantic_judge_result';
 judge_evidence:=review->'judge_v3_evidence';
 IF (review->>'status'='PASS' AND review->>'validator_status'='PASS'
     AND 'sha256:'||(review->>'scope_packet_sha256')=proof->>'scope_pin'
     AND review#>'{result,scope_packet_sha256}'=review->'scope_packet_sha256'
     AND review#>'{judge_v3_evidence,scope_packet_sha256}'=review->'scope_packet_sha256'
     AND review#>'{result,verdict}'=review->'verdict'
     AND review#>'{result,blocking_codes}'='[]'::jsonb
     AND review#>'{result,unsupported_claims}'='[]'::jsonb
     AND review->>'candidate_sha256'=digest50 AND review#>>'{result,candidate_sha256}'=digest50
     AND review#>>'{judge_v3_evidence,candidate_sha256}'=digest50) IS NOT TRUE
 THEN findings:=array_append(findings,'CANDIDATE_70_NOT_BOUND'); END IF;
 -- A correct context citation cannot stand in for evidence supporting a
 -- different run. Check the four lists independently on proposal and reread.
 IF judge_evidence#>'{decision_checks,context_resolution_valid,result}' IS DISTINCT FROM 'true'::jsonb
    OR judge_evidence#>'{decision_checks,evidence_supported,result}' IS DISTINCT FROM 'true'::jsonb
    OR EXISTS (
      SELECT FROM (VALUES (judge_evidence->'source_refs'),
                          (judge_evidence->'resolved_context_refs'),
                          (judge_evidence#>'{decision_checks,context_resolution_valid,source_refs}'),
                          (judge_evidence#>'{decision_checks,evidence_supported,source_refs}')) AS v(refs)
      WHERE (jsonb_typeof(refs)='array' AND refs ? i.evidence_ref
        AND private.lf_profile_skill_refs_valid_v1(p_parent_execution_id,p_skill_run_id,refs,render_ref)
        AND (render_ref IS NULL OR refs ? render_ref)) IS NOT TRUE)
 THEN findings:=array_append(findings,'RECEIPT_70_NOT_BOUND'); END IF;
 RETURN jsonb_build_object('status',CASE WHEN cardinality(findings)>0 THEN 'BLOCKED'
   WHEN p_review IS NULL THEN 'LINKED' ELSE 'PRECHECK_LINKED' END,
   'findings',findings,'skill_run_id',i.skill_run_id,'receipt_ref',i.evidence_ref,
   'output_sha256',proof->>'output_sha256',
   'selection_sha256',proof->>'selection_sha256','candidate_sha256',digest50,
   'supported_path',proof->>'supported_path','effect_authority',false);
END $$;
REVOKE ALL ON FUNCTION private.lf_profile_skill_consumption_v1(text,text,jsonb) FROM PUBLIC;
