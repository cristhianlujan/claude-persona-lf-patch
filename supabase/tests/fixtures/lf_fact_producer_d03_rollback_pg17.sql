-- Isolated forward restoration candidate, not a published migration.
-- Real restoration requires separately authorized governed migration and O disposition.
DO $restore$
DECLARE
 oid0 regprocedure; before0 text; after0 text; owner0 oid; acl0 aclitem[];
 old0 text:=$old$rb:=public.lf_execution_facts_v1(p_execution_id,ctx#>>'{stage,lifecycle_stage}');$old$;
 new0 text:=$new$rb:=private.lf_fact_producer_resolve_declared_v1(b,jsonb_build_object('execution_id',p_execution_id,'stage',ctx#>>'{stage,lifecycle_stage}'));$new$;
BEGIN
 IF current_user IS DISTINCT FROM (SELECT pg_get_userbyid(relowner) FROM pg_class WHERE oid='public.lf_qualification_receipts'::regclass)
 THEN RAISE EXCEPTION 'FACT_PRODUCER_D03_RESTORE_OWNER_REQUIRED'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('lf_component:FACT_PRODUCER:public.lf_execution_facts_v1(text,text)',0));
 oid0:=to_regprocedure('private.lf_harness_prepare_fact_material_candidate_v1(text,text,text,text,text)');
 before0:=pg_get_functiondef(oid0);
 SELECT proowner,proacl INTO owner0,acl0 FROM pg_proc WHERE oid=oid0;
 IF before0 IS NULL OR position('FACT_MATERIAL_SOURCE_RECEIPT_NOT_UNIQUE' in before0)=0
 OR (length(before0)-length(replace(before0,new0,'')))/length(new0)<>1
 OR position(old0 in before0)>0
 THEN RAISE EXCEPTION 'FACT_PRODUCER_D03_RESTORE_PREIMAGE_MISMATCH'; END IF;
 after0:=replace(before0,new0,old0);
 EXECUTE after0;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=oid0 AND proowner=owner0 AND proacl IS NOT DISTINCT FROM acl0)
 OR pg_get_functiondef(oid0) IS DISTINCT FROM after0
 THEN RAISE EXCEPTION 'FACT_PRODUCER_D03_RESTORE_READBACK_MISMATCH'; END IF;
END $restore$;
