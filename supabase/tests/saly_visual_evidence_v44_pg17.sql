\set ON_ERROR_STOP on
DO $$ BEGIN IF current_database()<>'visual_evidence_ci' OR current_setting('server_version_num')::int/10000<>17
 THEN RAISE EXCEPTION 'VISUAL_EVIDENCE_DISPOSABLE_REQUIRED'; END IF; END $$;
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN;
CREATE SCHEMA saly; CREATE SCHEMA transversal; CREATE SCHEMA storage;
-- Match the schema-resolution privileges used by the RPC-only consumer; no table grants.
GRANT USAGE ON SCHEMA saly TO service_role;
CREATE TABLE saly.creative_orders(id bigint PRIMARY KEY);
CREATE TABLE saly.creative_order_items(id bigint PRIMARY KEY,order_id bigint REFERENCES saly.creative_orders(id));
CREATE TABLE saly.creative_renders_v1(id bigint PRIMARY KEY,order_id bigint,item_id bigint,layout text,spec_sha256 text,png_sha256 text,width int,height int,evidence_source text,workflow_run_id text,created_at timestamptz,render_receipt jsonb);
CREATE TABLE saly.creative_owner_decisions_v1(item_id bigint,decision text,comment text,decided_at timestamptz);
CREATE TABLE saly.creative_runs(id bigint,order_id bigint,item_id bigint,attempt_number int,state text,error_code text,finished_at timestamptz);
CREATE TABLE storage.objects(bucket_id text,name text,metadata jsonb);
INSERT INTO saly.creative_orders VALUES(90001),(90002);
INSERT INTO saly.creative_order_items VALUES(91001,90001),(91002,90002);
CREATE FUNCTION public.lf_saly_creative_dispatch_spec_v4(p_order_id bigint) RETURNS jsonb LANGUAGE sql STABLE AS $$
 SELECT jsonb_build_object('order_id',p_order_id,'item_id',91001,'dispatch_version',4,'business','SALY-001','mode','PRODUCTION','width',1206,'height',2622,'spec_sha256',repeat('a',64)) WHERE p_order_id=90001
$$;
CREATE FUNCTION transversal.visual_knowledge_lookup_v1(p_business text,p_phase text,p_dimensions text[]) RETURNS jsonb LANGUAGE sql STABLE AS $$
 SELECT jsonb_build_object('domain','VISUAL_DESIGN','business',p_business,'phase',p_phase,'dimensions',p_dimensions)
$$;
\i :migration_path
BEGIN;
DO $test$
DECLARE ctx jsonb; pr jsonb; rc jsonb; ca jsonb; req jsonb; rv jsonb; reqr jsonb; r jsonb; h text; ph text; ch text; rh text;
BEGIN
 ctx:=jsonb_build_object('schema','SALY_COGNITIVE_GATE_V1','order_id',90001,'spec_sha256',repeat('a',64),'mode','PRODUCTION','engine','DETERMINISTIC_RECIPE','engine_version','4.2','device',jsonb_build_object('width',1206,'height',2622));
 pr:=jsonb_build_object('context',ctx,'assessment',jsonb_build_object('attempt',1,'previous_review_sha256',NULL));
 rc:=jsonb_build_object('sha256',repeat('b',64),'mode','PRODUCTION','engine','DETERMINISTIC_RECIPE','engine_version','4.2','final_ocr','PASS','literals_missing',0,'design_qa',jsonb_build_object('score',4));
 ph:=saly.visual_evidence_text_sha_v1(pr::text); ch:=saly.visual_evidence_text_sha_v1(ctx::text); rh:=saly.visual_evidence_text_sha_v1(rc::text);
 ca:=jsonb_build_object('prepared_sha256',ph,'context_sha256',ch,'receipt_sha256',rh,'candidate_sha256',repeat('b',64),'attempt',1);
 req:=jsonb_build_object('order_id',90001,'attempt',1,'workflow_run_id','123','prepared_text',pr::text,'candidate_text',ca::text,'context_text',ctx::text,'receipt_text',rc::text,'png_bytes',64);
 BEGIN
  PERFORM public.lf_saly_visual_candidate_record_v1(req);
  RAISE EXCEPTION 'NEGATIVE_MISSING_OBJECT_NOT_REJECTED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'VISUAL_CANDIDATE_OBJECT_MISSING' THEN RAISE; END IF; END;
 INSERT INTO storage.objects VALUES('saly-creative-renders','v44-candidates/order-90001/'||repeat('b',64)||'.png','{"size":64,"mimetype":"image/png"}');
 r:=public.lf_saly_visual_candidate_record_v1(req);
 IF r->>'state'<>'RECORDED_CANDIDATE' THEN RAISE EXCEPTION 'CANDIDATE_WRITE_FAILED'; END IF;
 h:=r->>'candidate_envelope_sha256';
 IF public.lf_saly_visual_candidate_record_v1(req)->>'state'<>'IDEMPOTENT' THEN RAISE EXCEPTION 'CANDIDATE_REPLAY_FAILED'; END IF;
 BEGIN
  DELETE FROM storage.objects WHERE bucket_id='saly-creative-renders';
  PERFORM public.lf_saly_visual_candidate_record_v1(req);
  RAISE EXCEPTION 'REPLAY_MISSING_OBJECT_NOT_REJECTED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'VISUAL_CANDIDATE_OBJECT_MISSING' THEN RAISE; END IF; END;
 rv:=jsonb_build_object('schema','SALY_COGNITIVE_GATE_V1','order_id',90001,'spec_sha256',repeat('a',64),'attempt',1,'mode','PRODUCTION','candidate_sha256',repeat('b',64),'receipt_sha256',rh,'context_sha256',ch,'state','REVISE','technical_qa',rc->'design_qa','technical_block',true,
 'review',jsonb_build_object('candidate_envelope_sha256',h,'comparison',NULL,
 'criteria',(SELECT jsonb_object_agg(d,jsonb_build_object('status','DEFECT','observation','Synthetic fixture')) FROM unnest(ARRAY['PROPORTIONALITY','HIERARCHY','COMPOSITION','HARMONY','QUALITY','LEGIBILITY','IDENTITY','USABILITY','REFERENCE_FIDELITY','SELF_CRITIQUE','DIAGNOSIS','OPTIMIZATION']) d)));
 reqr:=jsonb_build_object('order_id',90001,'attempt',1,'workflow_run_id','124','review_text',rv::text);
 BEGIN
  PERFORM public.lf_saly_visual_review_record_v1(reqr||jsonb_build_object('review_text',(rv||jsonb_build_object('state','REVIEW_ACCEPTED_CANDIDATE'))::text));
  RAISE EXCEPTION 'FALSE_PASS_NOT_REJECTED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'VISUAL_REVIEW_ACCEPTANCE_CONFLICT' THEN RAISE; END IF; END;
 r:=public.lf_saly_visual_review_record_v1(reqr);
 IF r->>'review_state'<>'REVISE' OR public.lf_saly_visual_review_record_v1(reqr)->>'state'<>'IDEMPOTENT' THEN RAISE EXCEPTION 'REVIEW_WRITE_FAILED'; END IF;
 IF jsonb_array_length(public.lf_saly_visual_learning_sources_v1(90001)->'reviews')<>1 THEN RAISE EXCEPTION 'REVIEW_READBACK_FAILED'; END IF;
 IF public.lf_saly_visual_knowledge_context_v1(90001,'DESIGN',NULL)#>>'{knowledge,domain}'<>'VISUAL_DESIGN' THEN RAISE EXCEPTION 'KNOWLEDGE_ROUTE_FAILED'; END IF;
 IF public.lf_saly_visual_candidate_read_v1(90001,1)#>>'{review,payload,state}'<>'REVISE' THEN RAISE EXCEPTION 'CANDIDATE_REVIEW_READBACK'; END IF;
 IF EXISTS(SELECT 1 FROM saly.creative_renders_v1) THEN RAISE EXCEPTION 'UNEXPECTED_DELIVERY'; END IF;
END $test$;
DO $test$
DECLARE src jsonb; pack jsonb; ctx jsonb; prop jsonb; req jsonb; r jsonb; ph text; ch text;
BEGIN
 src:=public.lf_saly_visual_learning_sources_v1(90001);
 pack:=jsonb_build_object('schema','VISUAL_LEARNING_EVIDENCE_V1','order_id',90001,'item_id',91001,'events',
 (SELECT jsonb_agg(e||jsonb_build_object('event_id',saly.visual_evidence_text_sha_v1(e::text)) ORDER BY e->>'source_key') FROM saly.visual_learning_expected_events_v1(src) e));
 IF jsonb_array_length(pack->'events')<>13 THEN RAISE EXCEPTION 'EXTRACTED_EVENT_COUNT'; END IF;
 ph:=saly.visual_evidence_text_sha_v1(pack::text);
 ctx:=jsonb_build_object('schema','VISUAL_LEARNING_ANALYSIS_V1','order_id',90001,'item_id',91001,'evidence_pack_sha256',ph,'events',pack->'events','known_knowledge','[]'::jsonb);
 ch:=saly.visual_evidence_text_sha_v1(ctx::text);
 prop:=jsonb_build_object('schema','VISUAL_LEARNING_ANALYSIS_V1','order_id',90001,'item_id',91001,'analysis_context_sha256',ch,'state','PENDING_GOVERNED_HOMOLOGATION','candidates','[]'::jsonb,'unclassified_events',(SELECT jsonb_agg(jsonb_build_object('event_id',e->'event_id','reason','Synthetic fixture, no semantic analysis')) FROM jsonb_array_elements(pack->'events') e));
 req:=jsonb_build_object('order_id',90001,'workflow_run_id','126','source_text',src::text,'evidence_pack_text',pack::text,'analysis_context_text',ctx::text,'proposal_text',prop::text);
 BEGIN
  PERFORM public.lf_saly_visual_learning_proposals_record_v1(req||jsonb_build_object('source_text',(src||jsonb_build_object('reviews','[]'::jsonb))::text));
  RAISE EXCEPTION 'STALE_SOURCE_NOT_REJECTED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'VISUAL_PROPOSAL_SOURCE_STALE' THEN RAISE; END IF; END;
 BEGIN
  PERFORM public.lf_saly_visual_learning_proposals_record_v1(req||jsonb_build_object('proposal_text',(prop||jsonb_build_object('unclassified_events','[]'::jsonb))::text));
  RAISE EXCEPTION 'EVENT_COVERAGE_NOT_REJECTED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'VISUAL_PROPOSAL_EVENT_COVERAGE' THEN RAISE; END IF; END;
 r:=public.lf_saly_visual_learning_proposals_record_v1(req);
 IF r->>'state'<>'PENDING_GOVERNED_HOMOLOGATION' OR public.lf_saly_visual_learning_proposals_record_v1(req)->>'state'<>'IDEMPOTENT'
 THEN RAISE EXCEPTION 'PROPOSAL_REPLAY_FAILED'; END IF;
 IF (SELECT count(*) FROM saly.visual_learning_proposals_v44)<>1 THEN RAISE EXCEPTION 'PROPOSAL_COUNT'; END IF;
END $test$;
SET LOCAL ROLE service_role;
DO $acl$ BEGIN
 IF NOT has_function_privilege('service_role','public.lf_saly_visual_candidate_record_v1(jsonb)','EXECUTE')
 OR has_function_privilege('anon','public.lf_saly_visual_candidate_record_v1(jsonb)','EXECUTE')
 OR has_table_privilege('service_role','saly.visual_candidate_evidence_v44','INSERT')
 THEN RAISE EXCEPTION 'VISUAL_EVIDENCE_ACL'; END IF;
 IF jsonb_array_length(public.lf_saly_visual_learning_sources_v1(90001)->'reviews')<>1 THEN RAISE EXCEPTION 'SERVICE_READBACK'; END IF;
END $acl$;
RESET ROLE;
ROLLBACK;
DO $$ BEGIN IF EXISTS(SELECT 1 FROM saly.visual_candidate_evidence_v44) OR EXISTS(SELECT 1 FROM saly.visual_review_evidence_v44) OR EXISTS(SELECT 1 FROM saly.visual_learning_proposals_v44) THEN RAISE EXCEPTION 'ROLLBACK_FAILED'; END IF; END $$;
SELECT 'VISUAL_EVIDENCE_V44_PG17_RECORD_REVIEW_REPLAY_ACL_ROLLBACK_PASS';

BEGIN;
DO $failure$
DECLARE v jsonb; req jsonb; out jsonb;
BEGIN
 v:=jsonb_build_object('schema','VISUAL_OPERATIONAL_FAILURE_V1','kind','WORKFLOW_FAILURE','order_id',90001,
 'workflow_run_id',1234,'workflow_run_attempt',1,'workflow_head_sha',repeat('a',40),'job_id',1235,
 'report_comment_id',1236,'report_sha256',repeat('b',64),'step_number',10,'stage','RENDER',
 'elapsed_reported_seconds',26,'reported_error_codes',jsonb_build_array('RENDER_FINAL_OCR'),
 'record_step_conclusion','skipped','spec_sha256',NULL,'creative_attempt',NULL,
 'cause_status','UNRESOLVED','state','CANDIDATE_ANALYSIS_REQUIRED');
 req:=jsonb_build_object('order_id',90001,'failure_text',v::text);
 BEGIN
  PERFORM public.lf_saly_visual_failure_record_v1(req||jsonb_build_object('failure_text',(v||jsonb_build_object('cause_status','CONFIRMED'))::text));
  RAISE EXCEPTION 'FALSE_CAUSAL_CERTAINTY_ACCEPTED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'VISUAL_FAILURE_BINDING' THEN RAISE; END IF; END;
 BEGIN
  PERFORM public.lf_saly_visual_failure_record_v1(req||jsonb_build_object('order_id',90002));
  RAISE EXCEPTION 'FOREIGN_FAILURE_ACCEPTED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'VISUAL_FAILURE_BINDING' THEN RAISE; END IF; END;
 out:=public.lf_saly_visual_failure_record_v1(req);
 IF out->>'state' IS DISTINCT FROM 'RECORDED_FAILURE_CANDIDATE'
 OR public.lf_saly_visual_failure_record_v1(req)->>'state' IS DISTINCT FROM 'IDEMPOTENT'
 OR public.lf_saly_visual_failure_sources_v1(90001)#>>'{failures,0,sha256}' IS DISTINCT FROM out->>'failure_sha256'
 THEN RAISE EXCEPTION 'VISUAL_FAILURE_READBACK'; END IF;
 BEGIN
  PERFORM public.lf_saly_visual_failure_record_v1(req||jsonb_build_object('failure_text',(v||jsonb_build_object('elapsed_reported_seconds',27))::text));
  RAISE EXCEPTION 'FAILURE_REPLAY_CONFLICT_ACCEPTED';
 EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'VISUAL_FAILURE_CONFLICT' THEN RAISE; END IF; END;
 IF EXISTS(SELECT 1 FROM saly.creative_renders_v1) THEN RAISE EXCEPTION 'FAILURE_PUBLISHED_RENDER'; END IF;
END $failure$;
SET LOCAL ROLE service_role;
DO $acl$ BEGIN
 IF jsonb_array_length(public.lf_saly_visual_failure_sources_v1(90001)->'failures')<>1
 OR has_table_privilege('service_role','saly.visual_operational_failures_v44','INSERT')
 OR has_function_privilege('anon','public.lf_saly_visual_failure_record_v1(jsonb)','EXECUTE')
 THEN RAISE EXCEPTION 'VISUAL_FAILURE_ACL'; END IF;
END $acl$;
RESET ROLE;
ROLLBACK;
DO $$ BEGIN IF EXISTS(SELECT 1 FROM saly.visual_operational_failures_v44) THEN RAISE EXCEPTION 'VISUAL_FAILURE_ROLLBACK'; END IF; END $$;
SELECT 'VISUAL_PRE_PNG_FAILURE_DURABILITY_SCOPE_REPLAY_ACL_ROLLBACK_PASS';
