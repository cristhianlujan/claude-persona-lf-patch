-- V4.4 candidate evidence persistence. Does not publish a render or change an order.
BEGIN;
CREATE TABLE saly.visual_candidate_evidence_v44 (
 order_id bigint NOT NULL REFERENCES saly.creative_orders(id),
 item_id bigint NOT NULL REFERENCES saly.creative_order_items(id),
 attempt integer NOT NULL CHECK (attempt BETWEEN 1 AND 3),
 spec_sha256 text NOT NULL CHECK (spec_sha256 ~ '^[0-9a-f]{64}$'),
 candidate_sha256 text NOT NULL CHECK (candidate_sha256 ~ '^[0-9a-f]{64}$'),
 candidate_envelope_sha256 text NOT NULL CHECK (candidate_envelope_sha256 ~ '^[0-9a-f]{64}$'),
 prepared_sha256 text NOT NULL CHECK (prepared_sha256 ~ '^[0-9a-f]{64}$'),
 receipt_sha256 text NOT NULL CHECK (receipt_sha256 ~ '^[0-9a-f]{64}$'),
 png_bytes integer NOT NULL CHECK (png_bytes BETWEEN 1 AND 5242880),
 storage_path text NOT NULL,
 workflow_run_id text NOT NULL CHECK (workflow_run_id ~ '^[0-9]+$'),
 prepared_text text NOT NULL,
 candidate_text text NOT NULL,
 context_text text NOT NULL,
 receipt_text text NOT NULL,
 created_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(order_id,attempt),
 UNIQUE(order_id,candidate_envelope_sha256)
);
CREATE TABLE saly.visual_review_evidence_v44 (
 order_id bigint NOT NULL,
 attempt integer NOT NULL,
 review_sha256 text NOT NULL CHECK (review_sha256 ~ '^[0-9a-f]{64}$'),
 state text NOT NULL CHECK (state IN ('REVISE','EXHAUSTED','REVIEW_ACCEPTED_CANDIDATE')),
 review_text text NOT NULL,
 workflow_run_id text NOT NULL CHECK (workflow_run_id ~ '^[0-9]+$'),
 created_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(order_id,attempt),
 UNIQUE(order_id,review_sha256),
 FOREIGN KEY(order_id,attempt) REFERENCES saly.visual_candidate_evidence_v44(order_id,attempt)
);
ALTER TABLE saly.visual_candidate_evidence_v44 ENABLE ROW LEVEL SECURITY;
ALTER TABLE saly.visual_review_evidence_v44 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON saly.visual_candidate_evidence_v44,saly.visual_review_evidence_v44 FROM PUBLIC,anon,authenticated,service_role;
-- No API grants on tables. Only exact bounded service-role RPCs below.
CREATE FUNCTION saly.visual_evidence_text_sha_v1(p text) RETURNS text
LANGUAGE sql IMMUTABLE STRICT SECURITY INVOKER SET search_path=pg_catalog
AS $$ SELECT encode(sha256(convert_to(p,'UTF8')),'hex') $$;
REVOKE ALL ON FUNCTION saly.visual_evidence_text_sha_v1(text) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.lf_saly_visual_knowledge_context_v1(p_order_id bigint,p_phase text,p_dimensions text[] DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,saly,transversal,pg_temp
AS $fn$
DECLARE s jsonb;
BEGIN
 IF p_order_id IS NULL OR p_order_id<=0 THEN RAISE EXCEPTION 'VISUAL_ORDER_REQUIRED'; END IF;
 s:=public.lf_saly_creative_dispatch_spec_v4(p_order_id);
 IF s->>'dispatch_version' IS DISTINCT FROM '4' OR s->>'business' IS DISTINCT FROM 'SALY-001'
 THEN RAISE EXCEPTION 'VISUAL_V44_SPEC_REQUIRED'; END IF;
 RETURN jsonb_build_object('order_id',p_order_id,'item_id',s->'item_id','spec_sha256',s->'spec_sha256',
 'knowledge',transversal.visual_knowledge_lookup_v1('SALY',p_phase,p_dimensions));
END $fn$;

CREATE FUNCTION public.lf_saly_visual_candidate_record_v1(p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,saly,pg_temp
SET lock_timeout='3s' SET statement_timeout='15s'
AS $fn$
DECLARE o bigint; i bigint; a integer; bytes integer; s jsonb; pr jsonb; c jsonb; ctx jsonb; rc jsonb;
 path text; existing saly.visual_candidate_evidence_v44; prior saly.visual_review_evidence_v44;
 csha text; psha text; rsha text; ctxsha text; pngsha text;
BEGIN
 IF jsonb_typeof(p) IS DISTINCT FROM 'object' OR NOT (p ?& ARRAY['order_id','attempt','workflow_run_id','prepared_text','candidate_text','context_text','receipt_text','png_bytes'])
 OR (SELECT count(*) FROM jsonb_object_keys(p))<>8
 OR COALESCE(p->>'order_id','') !~ '^[1-9][0-9]{0,17}$'
 OR COALESCE(p->>'attempt','') !~ '^[1-3]$'
 OR COALESCE(p->>'png_bytes','') !~ '^[1-9][0-9]{0,6}$'
 OR COALESCE(p->>'workflow_run_id','') !~ '^[0-9]{1,24}$'
 OR EXISTS(SELECT 1 FROM unnest(ARRAY['prepared_text','candidate_text','context_text','receipt_text']) k
  WHERE jsonb_typeof(p->k) IS DISTINCT FROM 'string' OR octet_length(p->>k) NOT BETWEEN 2 AND 1048576)
 THEN RAISE EXCEPTION 'VISUAL_CANDIDATE_CONTRACT'; END IF;
 o:=(p->>'order_id')::bigint; a:=(p->>'attempt')::integer; bytes:=(p->>'png_bytes')::integer;
 IF bytes>5242880 THEN RAISE EXCEPTION 'VISUAL_CANDIDATE_SIZE'; END IF;
 s:=public.lf_saly_creative_dispatch_spec_v4(o);
 IF s->>'dispatch_version' IS DISTINCT FROM '4' OR s->>'business' IS DISTINCT FROM 'SALY-001'
 THEN RAISE EXCEPTION 'VISUAL_V44_SPEC_REQUIRED'; END IF;
 i:=(s->>'item_id')::bigint;
 IF NOT EXISTS(SELECT 1 FROM saly.creative_order_items WHERE id=i AND order_id=o) THEN RAISE EXCEPTION 'VISUAL_ITEM_MISMATCH'; END IF;
 pr:=(p->>'prepared_text')::jsonb; c:=(p->>'candidate_text')::jsonb;
 ctx:=(p->>'context_text')::jsonb; rc:=(p->>'receipt_text')::jsonb;
 psha:=saly.visual_evidence_text_sha_v1(p->>'prepared_text'); csha:=saly.visual_evidence_text_sha_v1(p->>'candidate_text');
 ctxsha:=saly.visual_evidence_text_sha_v1(p->>'context_text'); rsha:=saly.visual_evidence_text_sha_v1(p->>'receipt_text');
 pngsha:=c->>'candidate_sha256';
 IF jsonb_typeof(pr) IS DISTINCT FROM 'object' OR jsonb_typeof(c) IS DISTINCT FROM 'object'
 OR jsonb_typeof(ctx) IS DISTINCT FROM 'object' OR jsonb_typeof(rc) IS DISTINCT FROM 'object'
 OR pr->'context' IS DISTINCT FROM ctx
 OR ctx->>'schema' IS DISTINCT FROM 'SALY_COGNITIVE_GATE_V1'
 OR ctx->>'order_id' IS DISTINCT FROM o::text OR ctx->>'spec_sha256' IS DISTINCT FROM s->>'spec_sha256'
 OR ctx->>'mode' IS DISTINCT FROM s->>'mode'
 OR ctx->>'engine' IS DISTINCT FROM (CASE WHEN s->>'mode'='PRODUCTION' THEN 'DETERMINISTIC_RECIPE' ELSE 'GPT_COMPOSITION' END)
 OR ctx#>>'{device,width}' IS DISTINCT FROM s->>'width' OR ctx#>>'{device,height}' IS DISTINCT FROM s->>'height'
 OR pr#>>'{assessment,attempt}' IS DISTINCT FROM a::text OR c->>'attempt' IS DISTINCT FROM a::text
 OR c->>'prepared_sha256' IS DISTINCT FROM psha OR c->>'context_sha256' IS DISTINCT FROM ctxsha
 OR c->>'receipt_sha256' IS DISTINCT FROM rsha OR COALESCE(pngsha,'') !~ '^[0-9a-f]{64}$'
 OR rc->>'sha256' IS DISTINCT FROM pngsha OR rc->>'mode' IS DISTINCT FROM ctx->>'mode'
 OR rc->>'engine' IS DISTINCT FROM ctx->>'engine' OR rc->>'engine_version' IS DISTINCT FROM ctx->>'engine_version'
 OR rc->>'final_ocr' IS DISTINCT FROM 'PASS' OR rc->>'literals_missing' IS DISTINCT FROM '0'
 THEN RAISE EXCEPTION 'VISUAL_CANDIDATE_BINDING'; END IF;
 path:='v44-candidates/order-'||o||'/'||pngsha||'.png';
 PERFORM pg_advisory_xact_lock(hashtextextended('saly.visual_v44:'||o,0));
 IF NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='saly-creative-renders' AND name=path
   AND metadata->>'size'=bytes::text AND metadata->>'mimetype'='image/png')
 THEN RAISE EXCEPTION 'VISUAL_CANDIDATE_OBJECT_MISSING'; END IF;
 SELECT * INTO existing FROM saly.visual_candidate_evidence_v44 WHERE order_id=o AND attempt=a;
 IF FOUND THEN
  IF existing.candidate_envelope_sha256<>csha OR existing.prepared_sha256<>psha OR existing.receipt_sha256<>rsha
  OR existing.png_bytes<>bytes THEN RAISE EXCEPTION 'VISUAL_CANDIDATE_CONFLICT'; END IF;
  RETURN jsonb_build_object('state','IDEMPOTENT','order_id',o,'attempt',a,'candidate_envelope_sha256',csha,'storage_path',existing.storage_path);
 END IF;
 IF a>1 THEN
  SELECT * INTO prior FROM saly.visual_review_evidence_v44 WHERE order_id=o AND attempt=a-1;
  IF NOT FOUND OR prior.state<>'REVISE' OR pr#>>'{assessment,previous_review_sha256}' IS DISTINCT FROM prior.review_sha256
  OR EXISTS(SELECT 1 FROM saly.visual_candidate_evidence_v44 WHERE order_id=o AND candidate_sha256=pngsha)
  THEN RAISE EXCEPTION 'VISUAL_CANDIDATE_SEQUENCE'; END IF;
 ELSIF pr#>>'{assessment,previous_review_sha256}' IS NOT NULL THEN RAISE EXCEPTION 'VISUAL_CANDIDATE_SEQUENCE';
 END IF;
 -- Edge must compute and verify bytes before upload. DB checks durable object metadata,
 -- not actual bytes; no assertion of independent image-byte verification by SQL.

 INSERT INTO saly.visual_candidate_evidence_v44(order_id,item_id,attempt,spec_sha256,candidate_sha256,candidate_envelope_sha256,
 prepared_sha256,receipt_sha256,png_bytes,storage_path,workflow_run_id,prepared_text,candidate_text,context_text,receipt_text)
 VALUES(o,i,a,s->>'spec_sha256',pngsha,csha,psha,rsha,bytes,path,p->>'workflow_run_id',p->>'prepared_text',p->>'candidate_text',p->>'context_text',p->>'receipt_text');
 RETURN jsonb_build_object('state','RECORDED_CANDIDATE','order_id',o,'attempt',a,'candidate_envelope_sha256',csha,'storage_path',path);
END $fn$;

CREATE FUNCTION public.lf_saly_visual_review_record_v1(p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,saly,pg_temp
SET lock_timeout='3s' SET statement_timeout='15s'
AS $fn$
DECLARE o bigint; a integer; s jsonb; r jsonb; h text; st text; c saly.visual_candidate_evidence_v44; old saly.visual_review_evidence_v44;
BEGIN
 IF jsonb_typeof(p) IS DISTINCT FROM 'object' OR NOT (p ?& ARRAY['order_id','attempt','workflow_run_id','review_text'])
 OR (SELECT count(*) FROM jsonb_object_keys(p))<>4
 OR COALESCE(p->>'order_id','') !~ '^[1-9][0-9]{0,17}$' OR COALESCE(p->>'attempt','') !~ '^[1-3]$'
 OR COALESCE(p->>'workflow_run_id','') !~ '^[0-9]{1,24}$'
 OR jsonb_typeof(p->'review_text') IS DISTINCT FROM 'string' OR octet_length(p->>'review_text') NOT BETWEEN 2 AND 1048576
 THEN RAISE EXCEPTION 'VISUAL_REVIEW_CONTRACT'; END IF;
 o:=(p->>'order_id')::bigint; a:=(p->>'attempt')::integer;
 s:=public.lf_saly_creative_dispatch_spec_v4(o);
 IF s->>'dispatch_version' IS DISTINCT FROM '4' OR s->>'business' IS DISTINCT FROM 'SALY-001'
 THEN RAISE EXCEPTION 'VISUAL_V44_SPEC_REQUIRED'; END IF;
 r:=(p->>'review_text')::jsonb; h:=saly.visual_evidence_text_sha_v1(p->>'review_text'); st:=r->>'state';
 PERFORM pg_advisory_xact_lock(hashtextextended('saly.visual_v44:'||o,0));
 SELECT * INTO c FROM saly.visual_candidate_evidence_v44 WHERE order_id=o AND attempt=a;
 IF NOT FOUND THEN RAISE EXCEPTION 'VISUAL_REVIEW_CANDIDATE_MISSING'; END IF;
 IF c.spec_sha256 IS DISTINCT FROM s->>'spec_sha256' OR r->>'spec_sha256' IS DISTINCT FROM c.spec_sha256
 OR r->>'schema' IS DISTINCT FROM 'SALY_COGNITIVE_GATE_V1' OR r->>'order_id' IS DISTINCT FROM o::text
 OR r->>'attempt' IS DISTINCT FROM a::text OR r->>'mode' IS DISTINCT FROM s->>'mode'
 OR r->>'candidate_sha256' IS DISTINCT FROM c.candidate_sha256 OR r->>'receipt_sha256' IS DISTINCT FROM c.receipt_sha256
 OR r#>>'{review,candidate_envelope_sha256}' IS DISTINCT FROM c.candidate_envelope_sha256
 OR r->>'context_sha256' IS DISTINCT FROM (c.candidate_text::jsonb)->>'context_sha256'
 OR COALESCE(st,'') NOT IN ('REVISE','EXHAUSTED','REVIEW_ACCEPTED_CANDIDATE')
 OR (st='REVISE' AND a=3) OR (st='EXHAUSTED' AND a<3)
 OR jsonb_typeof(r#>'{review,criteria}') IS DISTINCT FROM 'object'
 OR NOT (r#>'{review,criteria}' ?& ARRAY['PROPORTIONALITY','HIERARCHY','COMPOSITION','HARMONY','QUALITY','LEGIBILITY','IDENTITY','USABILITY','REFERENCE_FIDELITY','SELF_CRITIQUE','DIAGNOSIS','OPTIMIZATION'])
 OR (SELECT count(*) FROM jsonb_object_keys(r#>'{review,criteria}'))<>12
 OR EXISTS(SELECT 1 FROM jsonb_each(r#>'{review,criteria}') x WHERE COALESCE(x.value->>'status','') NOT IN ('PASS','DEFECT','UNVERIFIED'))
 OR r->'technical_qa' IS DISTINCT FROM (c.receipt_text::jsonb)->'design_qa'
 OR r->'technical_block' IS DISTINCT FROM to_jsonb(COALESCE((c.receipt_text::jsonb)#>>'{design_qa,score}','0') NOT IN ('5','6'))
 THEN RAISE EXCEPTION 'VISUAL_REVIEW_BINDING'; END IF;
 IF st='REVIEW_ACCEPTED_CANDIDATE' AND (r->'technical_block' IS DISTINCT FROM 'false'::jsonb
 OR r->'unresolved_dimensions' IS DISTINCT FROM '[]'::jsonb
 OR r#>'{review,criteria}' IS NULL OR jsonb_typeof(r#>'{review,criteria}')<>'object'
 OR (SELECT count(*) FROM jsonb_object_keys(r#>'{review,criteria}'))<>12
 OR EXISTS(SELECT 1 FROM jsonb_each(r#>'{review,criteria}') x WHERE x.value->>'status' IS DISTINCT FROM 'PASS')
 OR COALESCE((c.receipt_text::jsonb)#>>'{design_qa,score}','0') NOT IN ('5','6'))
 THEN RAISE EXCEPTION 'VISUAL_REVIEW_ACCEPTANCE_CONFLICT'; END IF;
 SELECT * INTO old FROM saly.visual_review_evidence_v44 WHERE order_id=o AND attempt=a;
 IF FOUND THEN
  IF old.review_sha256<>h THEN RAISE EXCEPTION 'VISUAL_REVIEW_CONFLICT'; END IF;
  RETURN jsonb_build_object('state','IDEMPOTENT','review_sha256',h,'review_state',old.state);
 END IF;
 INSERT INTO saly.visual_review_evidence_v44(order_id,attempt,review_sha256,state,review_text,workflow_run_id)
 VALUES(o,a,h,st,p->>'review_text',p->>'workflow_run_id');
 RETURN jsonb_build_object('state','RECORDED_REVIEW','review_sha256',h,'review_state',st);
END $fn$;

CREATE FUNCTION public.lf_saly_visual_learning_sources_v1(p_order_id bigint)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,saly,pg_temp
AS $fn$
DECLARE s jsonb; i bigint; reviews jsonb; renders jsonb; owners jsonb; runs jsonb;
BEGIN
 IF p_order_id IS NULL OR p_order_id<=0 THEN RAISE EXCEPTION 'VISUAL_ORDER_REQUIRED'; END IF;
 s:=public.lf_saly_creative_dispatch_spec_v4(p_order_id);
 IF s->>'dispatch_version' IS DISTINCT FROM '4' OR s->>'business' IS DISTINCT FROM 'SALY-001' THEN RAISE EXCEPTION 'VISUAL_V44_SPEC_REQUIRED'; END IF;
 i:=(s->>'item_id')::bigint;
 SELECT coalesce(jsonb_agg(jsonb_build_object('sha256',r.review_sha256,'payload',r.review_text::jsonb) ORDER BY r.attempt),'[]') INTO reviews
 FROM saly.visual_review_evidence_v44 r JOIN saly.visual_candidate_evidence_v44 c USING(order_id,attempt)
 WHERE c.order_id=p_order_id AND c.item_id=i AND c.spec_sha256=s->>'spec_sha256';
 SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.id),'[]') INTO renders FROM (
 SELECT id,order_id,item_id,layout,spec_sha256,png_sha256,width,height,evidence_source,workflow_run_id,created_at,
 render_receipt->>'engine' AS engine,render_receipt->>'final_ocr' AS final_ocr
 FROM saly.creative_renders_v1 WHERE order_id=p_order_id AND item_id=i AND evidence_source='EDGE_COMPUTED_FROM_BYTES') x;
 SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.decided_at,x.decision,x.comment),'[]') INTO owners FROM (
 SELECT p_order_id AS order_id,item_id,decision,comment,decided_at FROM saly.creative_owner_decisions_v1 WHERE item_id=i) x;
 SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.id),'[]') INTO runs FROM (
 SELECT id,order_id,item_id,attempt_number,state,error_code,finished_at FROM saly.creative_runs
 WHERE order_id=p_order_id AND item_id=i AND finished_at IS NOT NULL) x;
 RETURN jsonb_build_object('order_id',p_order_id,'item_id',i,'spec_sha256',s->'spec_sha256',
 'reviews',reviews,'render_rows',renders,'owner_rows',owners,'run_rows',runs);
END $fn$;
REVOKE ALL ON FUNCTION public.lf_saly_visual_knowledge_context_v1(bigint,text,text[]),
 public.lf_saly_visual_candidate_record_v1(jsonb),public.lf_saly_visual_review_record_v1(jsonb),
 public.lf_saly_visual_learning_sources_v1(bigint) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.lf_saly_visual_knowledge_context_v1(bigint,text,text[]),
 public.lf_saly_visual_candidate_record_v1(jsonb),public.lf_saly_visual_review_record_v1(jsonb),
 public.lf_saly_visual_learning_sources_v1(bigint) TO service_role;
CREATE TABLE saly.visual_learning_proposals_v44 (
 order_id bigint NOT NULL REFERENCES saly.creative_orders(id),
 item_id bigint NOT NULL REFERENCES saly.creative_order_items(id),
 source_sha256 text NOT NULL CHECK(source_sha256 ~ '^[0-9a-f]{64}$'),
 evidence_pack_sha256 text NOT NULL CHECK(evidence_pack_sha256 ~ '^[0-9a-f]{64}$'),
 analysis_context_sha256 text NOT NULL CHECK(analysis_context_sha256 ~ '^[0-9a-f]{64}$'),
 proposal_sha256 text NOT NULL CHECK(proposal_sha256 ~ '^[0-9a-f]{64}$'),
 source_text text NOT NULL,
 evidence_pack_text text NOT NULL,
 analysis_context_text text NOT NULL,
 proposal_text text NOT NULL,
 workflow_run_id text NOT NULL CHECK(workflow_run_id ~ '^[0-9]+$'),
 state text NOT NULL DEFAULT 'PENDING_GOVERNED_HOMOLOGATION' CHECK(state='PENDING_GOVERNED_HOMOLOGATION'),
 created_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(order_id,source_sha256)
);
ALTER TABLE saly.visual_learning_proposals_v44 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON saly.visual_learning_proposals_v44 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.lf_saly_visual_candidate_read_v1(p_order_id bigint,p_attempt integer)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,saly,pg_temp
AS $fn$
DECLARE s jsonb; c saly.visual_candidate_evidence_v44; r saly.visual_review_evidence_v44;
BEGIN
 IF p_order_id IS NULL OR p_order_id<=0 OR p_attempt IS NULL OR p_attempt NOT BETWEEN 1 AND 3 THEN RAISE EXCEPTION 'VISUAL_CANDIDATE_READ_CONTRACT'; END IF;
 s:=public.lf_saly_creative_dispatch_spec_v4(p_order_id);
 IF s->>'dispatch_version' IS DISTINCT FROM '4' OR s->>'business' IS DISTINCT FROM 'SALY-001' THEN RAISE EXCEPTION 'VISUAL_V44_SPEC_REQUIRED'; END IF;
 SELECT * INTO c FROM saly.visual_candidate_evidence_v44 WHERE order_id=p_order_id AND attempt=p_attempt;
 IF NOT FOUND THEN RAISE EXCEPTION 'VISUAL_CANDIDATE_READ_MISSING'; END IF;
 IF c.spec_sha256 IS DISTINCT FROM s->>'spec_sha256' OR c.item_id::text IS DISTINCT FROM s->>'item_id' THEN RAISE EXCEPTION 'VISUAL_CANDIDATE_SPEC_STALE'; END IF;
 SELECT * INTO r FROM saly.visual_review_evidence_v44 WHERE order_id=p_order_id AND attempt=p_attempt;
 RETURN jsonb_build_object('order_id',c.order_id,'item_id',c.item_id,'attempt',c.attempt,'storage_path',c.storage_path,
 'candidate_sha256',c.candidate_sha256,'png_bytes',c.png_bytes,
 'prepared',jsonb_build_object('payload',c.prepared_text::jsonb,'sha256',c.prepared_sha256),
 'candidate',jsonb_build_object('payload',c.candidate_text::jsonb,'sha256',c.candidate_envelope_sha256),
 'receipt',c.receipt_text::jsonb,'receipt_sha256',c.receipt_sha256,
 'review',CASE WHEN r.review_sha256 IS NOT NULL THEN jsonb_build_object('payload',r.review_text::jsonb,'sha256',r.review_sha256) END);
END $fn$;

-- Canonical expected facts derived directly from authorized source snapshots.
-- JSON object comparison avoids depending on Python/PG key ordering.
CREATE FUNCTION saly.visual_learning_expected_events_v1(src jsonb)
RETURNS SETOF jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path=pg_catalog,saly
AS $fn$
 WITH rev AS (SELECT v->>'sha256' h,v->'payload' r FROM jsonb_array_elements(src->'reviews') v),
 facts AS (
 SELECT jsonb_build_object('kind','JUDGE_OBSERVATION','source_key',saly.visual_evidence_text_sha_v1('["'||h||'","'||d.key||'"]'),
  'payload',jsonb_build_object('event_id',saly.visual_evidence_text_sha_v1('["'||h||'","'||d.key||'"]'),
  'review_sha256',h,'order_id',r->'order_id','spec_sha256',r->'spec_sha256','candidate_sha256',r->'candidate_sha256',
  'receipt_sha256',r->'receipt_sha256','attempt',r->'attempt','mode',r->'mode','dimension',d.key,'finding',d.value,
  'comparison',CASE WHEN r#>'{review,comparison}'='null'::jsonb THEN NULL ELSE r#>'{review,comparison,results}'->d.key END,
  'state','CANDIDATE_ANALYSIS_REQUIRED')) j FROM rev CROSS JOIN LATERAL jsonb_each(r#>'{review,criteria}') d
 UNION ALL
 SELECT jsonb_build_object('kind','TECHNICAL_QA','source_key',h,'payload',jsonb_build_object('order_id',r->'order_id',
 'candidate_sha256',r->'candidate_sha256','attempt',r->'attempt','qa',r->'technical_qa','blocked',r->'technical_block')) FROM rev
 UNION ALL
 SELECT jsonb_build_object('kind','RENDER_RECEIPT','source_key','saly.creative_renders_v1:'||(v->>'id'),'payload',v)
 FROM jsonb_array_elements(src->'render_rows') v
 UNION ALL
 SELECT jsonb_build_object('kind','OWNER_DECISION','source_key','saly.creative_owner_decisions_v1:'||(v->>'item_id')||':'||(v->>'decided_at'),
 'payload',v||jsonb_build_object('artifact_binding','ITEM_ONLY_UNLESS_SEPARATELY_VERIFIED')) FROM jsonb_array_elements(src->'owner_rows') v
 UNION ALL
 SELECT jsonb_build_object('kind','EXECUTION_RESULT','source_key','saly.creative_runs:'||(v->>'id'),'payload',v)
 FROM jsonb_array_elements(src->'run_rows') v
 ) SELECT DISTINCT j FROM facts
$fn$;
REVOKE ALL ON FUNCTION saly.visual_learning_expected_events_v1(jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.lf_saly_visual_learning_proposals_record_v1(p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,saly,pg_temp
SET lock_timeout='3s' SET statement_timeout='15s'
AS $fn$
DECLARE o bigint; i bigint; src jsonb; pack jsonb; ctx jsonb; proposal jsonb; sh text; ph text; ch text; ah text; old saly.visual_learning_proposals_v44;
BEGIN
 IF jsonb_typeof(p) IS DISTINCT FROM 'object' OR NOT (p ?& ARRAY['order_id','workflow_run_id','source_text','evidence_pack_text','analysis_context_text','proposal_text'])
 OR (SELECT count(*) FROM jsonb_object_keys(p))<>6 OR COALESCE(p->>'order_id','') !~ '^[1-9][0-9]{0,17}$'
 OR COALESCE(p->>'workflow_run_id','') !~ '^[0-9]{1,24}$'
 OR EXISTS(SELECT 1 FROM unnest(ARRAY['source_text','evidence_pack_text','analysis_context_text','proposal_text']) k
 WHERE jsonb_typeof(p->k) IS DISTINCT FROM 'string' OR octet_length(p->>k) NOT BETWEEN 2 AND 2097152)
 THEN RAISE EXCEPTION 'VISUAL_PROPOSAL_CONTRACT'; END IF;
 o:=(p->>'order_id')::bigint;
 PERFORM pg_advisory_xact_lock(hashtextextended('saly.visual_v44:'||o,0));
 src:=(p->>'source_text')::jsonb; pack:=(p->>'evidence_pack_text')::jsonb;
 ctx:=(p->>'analysis_context_text')::jsonb; proposal:=(p->>'proposal_text')::jsonb;
 sh:=saly.visual_evidence_text_sha_v1(src::text); ph:=saly.visual_evidence_text_sha_v1(p->>'evidence_pack_text');
 ch:=saly.visual_evidence_text_sha_v1(p->>'analysis_context_text'); ah:=saly.visual_evidence_text_sha_v1(p->>'proposal_text');
 IF jsonb_typeof(src) IS DISTINCT FROM 'object' OR jsonb_typeof(pack) IS DISTINCT FROM 'object'
 OR jsonb_typeof(ctx) IS DISTINCT FROM 'object' OR jsonb_typeof(proposal) IS DISTINCT FROM 'object'
 OR src->>'order_id' IS DISTINCT FROM o::text OR COALESCE(src->>'item_id','') !~ '^[1-9][0-9]{0,17}$'
 OR pack->>'schema' IS DISTINCT FROM 'VISUAL_LEARNING_EVIDENCE_V1'
 OR ctx->>'schema' IS DISTINCT FROM 'VISUAL_LEARNING_ANALYSIS_V1'
 OR proposal->>'schema' IS DISTINCT FROM 'VISUAL_LEARNING_ANALYSIS_V1'
 OR ctx->>'evidence_pack_sha256' IS DISTINCT FROM ph
 OR ctx->'events' IS DISTINCT FROM pack->'events'
 OR proposal->>'analysis_context_sha256' IS DISTINCT FROM ch
 OR proposal->>'state' IS DISTINCT FROM 'PENDING_GOVERNED_HOMOLOGATION'
 OR pack->>'order_id' IS DISTINCT FROM o::text OR ctx->>'order_id' IS DISTINCT FROM o::text OR proposal->>'order_id' IS DISTINCT FROM o::text
 OR pack->>'item_id' IS DISTINCT FROM src->>'item_id' OR ctx->>'item_id' IS DISTINCT FROM src->>'item_id'
 OR proposal->>'item_id' IS DISTINCT FROM src->>'item_id'
 OR jsonb_typeof(pack->'events') IS DISTINCT FROM 'array'
 OR jsonb_typeof(proposal->'candidates') IS DISTINCT FROM 'array'
 OR jsonb_typeof(proposal->'unclassified_events') IS DISTINCT FROM 'array'
 THEN RAISE EXCEPTION 'VISUAL_PROPOSAL_BINDING'; END IF;
 i:=(src->>'item_id')::bigint;
 -- Verify exact source identity on first admission; changed facts require re-extraction.
 SELECT * INTO old FROM saly.visual_learning_proposals_v44 WHERE order_id=o AND source_sha256=sh;
 IF FOUND THEN
  IF old.proposal_sha256<>ah OR old.analysis_context_sha256<>ch OR old.evidence_pack_sha256<>ph
  THEN RAISE EXCEPTION 'VISUAL_PROPOSAL_CONFLICT'; END IF;
  RETURN jsonb_build_object('state','IDEMPOTENT','proposal_sha256',ah,'candidate_count',jsonb_array_length(proposal->'candidates'));
 END IF;
 IF public.lf_saly_visual_learning_sources_v1(o) IS DISTINCT FROM src THEN RAISE EXCEPTION 'VISUAL_PROPOSAL_SOURCE_STALE'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(pack->'events') e
  WHERE COALESCE(e->>'event_id','') !~ '^[0-9a-f]{64}$')
 OR (SELECT count(*) FROM jsonb_array_elements(pack->'events'))<>(SELECT count(DISTINCT e->>'event_id') FROM jsonb_array_elements(pack->'events') e)
 OR (SELECT count(*) FROM jsonb_array_elements(pack->'events'))<>(SELECT count(*) FROM saly.visual_learning_expected_events_v1(src))
 OR EXISTS(
  (SELECT e-'event_id' FROM jsonb_array_elements(pack->'events') e EXCEPT SELECT * FROM saly.visual_learning_expected_events_v1(src))
  UNION ALL
  (SELECT * FROM saly.visual_learning_expected_events_v1(src) EXCEPT SELECT e-'event_id' FROM jsonb_array_elements(pack->'events') e))
 THEN RAISE EXCEPTION 'VISUAL_PROPOSAL_EXTRACTION_MISMATCH'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(proposal->'candidates') c
  WHERE c->>'state' IS DISTINCT FROM 'HOMOLOGATION_REQUIRED' OR c->>'domain' IS DISTINCT FROM 'VISUAL_DESIGN'
  OR c->>'analysis_context_sha256' IS DISTINCT FROM ch OR COALESCE(c->>'fingerprint','') !~ '^[0-9a-f]{64}$'
  OR jsonb_typeof(c->'source_evidence_ids') IS DISTINCT FROM 'array')
 THEN RAISE EXCEPTION 'VISUAL_PROPOSAL_NOT_CANDIDATE'; END IF;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(proposal->'candidates') c
 WHERE jsonb_array_length(c->'source_evidence_ids')=0 OR EXISTS(
 SELECT 1 FROM jsonb_array_elements_text(c->'source_evidence_ids') eid
 WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(pack->'events') e WHERE e->>'event_id'=eid)))
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(proposal->'unclassified_events') u
 WHERE NOT EXISTS(SELECT 1 FROM jsonb_array_elements(pack->'events') e WHERE e->>'event_id'=u->>'event_id'))
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(pack->'events') e WHERE
  (EXISTS(SELECT 1 FROM jsonb_array_elements(proposal->'candidates') c WHERE c->'source_evidence_ids' ? (e->>'event_id')))
  = (EXISTS(SELECT 1 FROM jsonb_array_elements(proposal->'unclassified_events') u WHERE u->>'event_id'=e->>'event_id')))
 THEN RAISE EXCEPTION 'VISUAL_PROPOSAL_EVENT_COVERAGE'; END IF;
 -- Semantic candidate contract is validated by Python before RPC.
 -- This SQL does not independently evaluate model reasoning or promote a proposal.
 INSERT INTO saly.visual_learning_proposals_v44(order_id,item_id,source_sha256,evidence_pack_sha256,
 analysis_context_sha256,proposal_sha256,source_text,evidence_pack_text,analysis_context_text,proposal_text,workflow_run_id)
 VALUES(o,i,sh,ph,ch,ah,p->>'source_text',p->>'evidence_pack_text',p->>'analysis_context_text',p->>'proposal_text',p->>'workflow_run_id');
 RETURN jsonb_build_object('state','PENDING_GOVERNED_HOMOLOGATION','proposal_sha256',ah,'candidate_count',jsonb_array_length(proposal->'candidates'));
END $fn$;
REVOKE ALL ON FUNCTION public.lf_saly_visual_candidate_read_v1(bigint,integer),public.lf_saly_visual_learning_proposals_record_v1(jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.lf_saly_visual_candidate_read_v1(bigint,integer),public.lf_saly_visual_learning_proposals_record_v1(jsonb) TO service_role;

-- Durable pre-PNG failure facts, not an assertion of historical spec/attempt or causal certainty.
-- The restricted caller must independently recover GitHub comment/run/job and verify provenance.
CREATE TABLE saly.visual_operational_failures_v44 (
 order_id bigint NOT NULL REFERENCES saly.creative_orders(id),
 item_id bigint NOT NULL REFERENCES saly.creative_order_items(id),
 workflow_run_id text NOT NULL CHECK(workflow_run_id ~ '^[1-9][0-9]{0,23}$'),
 workflow_run_attempt integer NOT NULL CHECK(workflow_run_attempt>0),
 failure_sha256 text NOT NULL CHECK(failure_sha256 ~ '^[0-9a-f]{64}$'),
 failure_text text NOT NULL,
 recorded_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(order_id,workflow_run_id,workflow_run_attempt),
 UNIQUE(order_id,failure_sha256)
);
ALTER TABLE saly.visual_operational_failures_v44 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON saly.visual_operational_failures_v44 FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION public.lf_saly_visual_failure_record_v1(p jsonb)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,saly,pg_temp
SET lock_timeout='3s' SET statement_timeout='15s'
AS $fn$
DECLARE o bigint; i bigint; s jsonb; v jsonb; h text; a integer; rid text; old saly.visual_operational_failures_v44;
BEGIN
 IF jsonb_typeof(p) IS DISTINCT FROM 'object' OR NOT(p ?& ARRAY['order_id','failure_text'])
 OR (SELECT count(*) FROM jsonb_object_keys(p))<>2
 OR COALESCE(p->>'order_id','') !~ '^[1-9][0-9]{0,17}$'
 OR jsonb_typeof(p->'failure_text') IS DISTINCT FROM 'string'
 OR octet_length(p->>'failure_text') NOT BETWEEN 2 AND 65536
 THEN RAISE EXCEPTION 'VISUAL_FAILURE_CONTRACT'; END IF;
 o:=(p->>'order_id')::bigint; v:=(p->>'failure_text')::jsonb;
 IF jsonb_typeof(v) IS DISTINCT FROM 'object'
 OR NOT(v ?& ARRAY['schema','kind','order_id','workflow_run_id','workflow_run_attempt','workflow_head_sha','job_id',
  'report_comment_id','report_sha256','step_number','stage','elapsed_reported_seconds','reported_error_codes',
  'record_step_conclusion','spec_sha256','creative_attempt','cause_status','state'])
 OR (SELECT count(*) FROM jsonb_object_keys(v))<>18
 OR v->>'schema' IS DISTINCT FROM 'VISUAL_OPERATIONAL_FAILURE_V1'
 OR v->>'kind' IS DISTINCT FROM 'WORKFLOW_FAILURE'
 OR v->>'order_id' IS DISTINCT FROM o::text
 OR COALESCE(v->>'workflow_run_id','') !~ '^[1-9][0-9]{0,23}$'
 OR COALESCE(v->>'workflow_run_attempt','') !~ '^[1-9][0-9]{0,8}$'
 OR COALESCE(v->>'workflow_head_sha','') !~ '^[0-9a-f]{40}$'
 OR COALESCE(v->>'job_id','') !~ '^[1-9][0-9]{0,23}$'
 OR COALESCE(v->>'report_comment_id','') !~ '^[1-9][0-9]{0,23}$'
 OR COALESCE(v->>'report_sha256','') !~ '^[0-9a-f]{64}$'
 OR COALESCE(v->>'step_number','') !~ '^[1-9][0-9]{0,8}$'
 OR COALESCE(v->>'stage','') NOT IN ('COMMAND','DEPENDENCIES','AUTH','SPEC','RENDER','ART','RECORD')
 OR COALESCE(v->>'elapsed_reported_seconds','') !~ '^[0-9]{1,8}$'
 OR COALESCE(v->>'record_step_conclusion','') NOT IN ('success','failure','skipped','cancelled')
 OR jsonb_typeof(v->'reported_error_codes') IS DISTINCT FROM 'array'
 OR v->'spec_sha256' IS DISTINCT FROM 'null'::jsonb
 OR v->'creative_attempt' IS DISTINCT FROM 'null'::jsonb
 OR v->>'cause_status' IS DISTINCT FROM 'UNRESOLVED'
 OR v->>'state' IS DISTINCT FROM 'CANDIDATE_ANALYSIS_REQUIRED'
 THEN RAISE EXCEPTION 'VISUAL_FAILURE_BINDING'; END IF;
 IF jsonb_array_length(v->'reported_error_codes')>64
 OR EXISTS(SELECT 1 FROM jsonb_array_elements(v->'reported_error_codes') x
  WHERE jsonb_typeof(x) IS DISTINCT FROM 'string'
  OR (x#>>'{}') !~ '^[A-Z][A-Z0-9_]{2,100}(:[A-Za-z0-9_,.-]{1,160})*$')
 OR (SELECT count(*) FROM jsonb_array_elements(v->'reported_error_codes'))<>
    (SELECT count(DISTINCT x) FROM jsonb_array_elements(v->'reported_error_codes') x)
 THEN RAISE EXCEPTION 'VISUAL_FAILURE_CODES'; END IF;
 s:=public.lf_saly_creative_dispatch_spec_v4(o);
 IF s->>'dispatch_version' IS DISTINCT FROM '4' OR s->>'business' IS DISTINCT FROM 'SALY-001'
 OR s->>'order_id' IS DISTINCT FROM o::text THEN RAISE EXCEPTION 'VISUAL_V44_SPEC_REQUIRED'; END IF;
 i:=(s->>'item_id')::bigint;
 IF NOT EXISTS(SELECT 1 FROM saly.creative_order_items WHERE id=i AND order_id=o) THEN RAISE EXCEPTION 'VISUAL_ITEM_MISMATCH'; END IF;
 a:=(v->>'workflow_run_attempt')::integer; rid:=v->>'workflow_run_id';
 h:=saly.visual_evidence_text_sha_v1(p->>'failure_text');
 PERFORM pg_advisory_xact_lock(hashtextextended('saly.visual_v44:'||o,0));
 SELECT * INTO old FROM saly.visual_operational_failures_v44
 WHERE order_id=o AND workflow_run_id=rid AND workflow_run_attempt=a;
 IF FOUND THEN
  IF old.failure_sha256<>h THEN RAISE EXCEPTION 'VISUAL_FAILURE_CONFLICT'; END IF;
  RETURN jsonb_build_object('state','IDEMPOTENT','failure_sha256',h);
 END IF;
 INSERT INTO saly.visual_operational_failures_v44(order_id,item_id,workflow_run_id,workflow_run_attempt,failure_sha256,failure_text)
 VALUES(o,i,rid,a,h,p->>'failure_text');
 RETURN jsonb_build_object('state','RECORDED_FAILURE_CANDIDATE','failure_sha256',h);
END $fn$;
CREATE FUNCTION public.lf_saly_visual_failure_sources_v1(p_order_id bigint)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,saly,pg_temp
AS $fn$
DECLARE s jsonb;
BEGIN
 IF p_order_id IS NULL OR p_order_id<=0 THEN RAISE EXCEPTION 'VISUAL_ORDER_REQUIRED'; END IF;
 s:=public.lf_saly_creative_dispatch_spec_v4(p_order_id);
 IF s->>'dispatch_version' IS DISTINCT FROM '4' OR s->>'business' IS DISTINCT FROM 'SALY-001'
 OR s->>'order_id' IS DISTINCT FROM p_order_id::text THEN RAISE EXCEPTION 'VISUAL_V44_SPEC_REQUIRED'; END IF;
 RETURN jsonb_build_object('order_id',p_order_id,'item_id',s->'item_id',
 'failures',(SELECT coalesce(jsonb_agg(jsonb_build_object('payload',f.failure_text::jsonb,'sha256',f.failure_sha256)
 ORDER BY f.workflow_run_id,f.workflow_run_attempt),'[]') FROM saly.visual_operational_failures_v44 f
 WHERE f.order_id=p_order_id AND f.item_id::text=s->>'item_id'));
END $fn$;
REVOKE ALL ON FUNCTION public.lf_saly_visual_failure_record_v1(jsonb),public.lf_saly_visual_failure_sources_v1(bigint)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.lf_saly_visual_failure_record_v1(jsonb),public.lf_saly_visual_failure_sources_v1(bigint) TO service_role;

COMMIT;
