-- El recibo de una skill nativa elegida por ser la única posible llega al paso 50.
-- Antes solo llegaba si la sesión declaraba la elección: el paso 40 la dejaba pendiente
-- (DEFERRED_NATIVE_SPEC_REQUIRED), la skill corría con recibo propio y ese recibo se perdía.
-- Las ejecuciones sin una skill nativa pendiente se comportan igual que antes.
BEGIN;
DO $patch$
DECLARE def text; patched text; acl aclitem[]; r text[];
BEGIN
 SELECT pg_get_functiondef(oid),proacl INTO STRICT def,acl FROM pg_proc WHERE oid='public.lf_profile_skill_reconcile_late_v1(text)'::regprocedure;
 IF md5(def) IS DISTINCT FROM '11a663ef548a2e5395994d89dc94d7eb' THEN RAISE EXCEPTION 'LATE_RECEIPT_PREIMAGE_DRIFT'; END IF;
 patched:=def;
 FOREACH r SLICE 1 IN ARRAY ARRAY[
  -- 1. Sin decisión declarada se sigue solo si el paso 40 dejó pendiente una skill nativa.
  [$o$ IF v_step IS NULL OR e.manifest->'skill_selection_decision' IS NULL THEN$o$,
   $n$ IF v_step IS NULL OR (e.manifest->'skill_selection_decision' IS NULL AND NOT jsonb_path_exists(v_step,
    '$.skill_execution_receipts[*] ? (@.status == "DEFERRED_NATIVE_SPEC_REQUIRED")')) THEN$n$],
  -- 2. La elección automática guarda la misma revisión como source_revision.
  [$o$       AND s.selection_evidence#>>'{selection_evidence,descriptor_revision}'=v_finding->>'descriptor_revision';$o$,
   $n$       AND coalesce(s.selection_evidence#>>'{selection_evidence,descriptor_revision}',CASE WHEN s.selection_evidence->>'selection_mode'='DETERMINISTIC_INPUT_UNIQUE'
         THEN s.selection_evidence#>>'{selection_evidence,source_revision}' END)=v_finding->>'descriptor_revision';$n$],
  -- 3. Sin decisión declarada no se invoca ninguna otra skill fuera del paso 40.
  [$o$   IF EXISTS(SELECT 1 FROM jsonb_array_elements(v_step->'skill_execution_receipts') x$o$,
   $n$   IF e.manifest->'skill_selection_decision' IS NULL THEN CONTINUE; END IF;
   IF EXISTS(SELECT 1 FROM jsonb_array_elements(v_step->'skill_execution_receipts') x$n$]
 ] LOOP
  IF (length(patched)-length(replace(patched,r[1],'')))/length(r[1])<>1 THEN RAISE EXCEPTION 'LATE_RECEIPT_ANCHOR_DRIFT'; END IF;
  patched:=replace(patched,r[1],r[2]);
 END LOOP;
 EXECUTE patched;
 IF (SELECT proacl FROM pg_proc WHERE oid='public.lf_profile_skill_reconcile_late_v1(text)'::regprocedure) IS DISTINCT FROM acl THEN RAISE EXCEPTION 'LATE_RECEIPT_ACL_DRIFT'; END IF;
END $patch$;
COMMIT;
