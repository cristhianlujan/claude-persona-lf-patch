-- UX, Producto y Procesos también reciben, solo para leer y analizar, los pedidos que nacen en Programación.
-- OK del dueño por tarjeta, 24/12/2026 16:33 Lima: "Sí, a los tres, solo lectura".
-- Procesos es un perfil integral: su admisión comparaba los canales solo con los de su creación. Desde aquí acepta también
-- la lista exacta que apruebe una decisión vigente del dueño. Sin esa decisión, cualquier otra lista sigue sin admitirse.
BEGIN;
DO $canales$
DECLARE
 want constant jsonb:='{"PERFIL-UX-PRODUCT-EXPERIENCE-ARCHITECT-LF-20260531":["PRODUCTO","PROGRAMACION"],"PERFIL-PRODUCT-DIRECTOR-LF":["PRODUCTO","PROGRAMACION"],"PERFIL-PROCESS-ARCHITECT-LF":["OPERACIONES","PROGRAMACION"]}';
 had constant jsonb:='{"PERFIL-UX-PRODUCT-EXPERIENCE-ARCHITECT-LF-20260531":["PRODUCTO"],"PERFIL-PRODUCT-DIRECTOR-LF":["PRODUCTO"],"PERFIL-PROCESS-ARCHITECT-LF":["OPERACIONES"]}';
 old constant text:=$x$to_jsonb(ARRAY(SELECT unnest(sp.channels) ORDER BY 1))=p->'channels'$x$;
 new constant text:=$x$(to_jsonb(ARRAY(SELECT unnest(sp.channels) ORDER BY 1))=p->'channels'
          OR EXISTS(SELECT 1 FROM public.lf_decisiones_gov d WHERE d.estado_normalizado='VIGENTE'
            AND d.raw_payload#>>'{profile_channels,decision}'='APPROVE'
            AND d.raw_payload#>'{profile_channels,profiles}'->p_code=to_jsonb(ARRAY(SELECT unnest(sp.channels) ORDER BY 1))))$x$;
 fn constant regprocedure:='private.lf_profile_integral_admission_v1(text)'::regprocedure;
 def text; tr text; ref text; n bigint; k text; before_cat jsonb; after_cat jsonb; bad boolean;
BEGIN
 SELECT execution_id,'https://github.com/cristhianlujan/claude-persona-lf-patch/pull/'||(manifest->>'pr') INTO STRICT tr,ref
 FROM public.lf_operation_execution WHERE operation_code='ACTUALIZACION_DB_LF' AND target_type='MIGRATION' AND status='IN_PROGRESS'
  AND target_code ~ '^[0-9]{14}_lf_profile_channels_programacion_v1$' AND manifest->>'producer'='lf-migration-merge-train';
 LOCK TABLE public.lf_profile_selector_policy_v1,public.lf_decisiones_gov IN SHARE ROW EXCLUSIVE MODE;
 IF (SELECT md5(prosrc) FROM pg_proc WHERE oid=fn) IS DISTINCT FROM '627609af265c2563944802ebd413220f'
  OR EXISTS(SELECT 1 FROM public.lf_decisiones_gov WHERE id_decision='DEC-LF-CANALES-PROGRAMACION-20261224')
  OR (SELECT count(*) FROM public.lf_profile_selector_policy_v1 p WHERE to_jsonb(p.channels)=had->p.profile_code AND p.entry_policy='DIRECT')<>3
 THEN RAISE EXCEPTION 'PROFILE_CHANNELS_PREIMAGE_DRIFT' USING HINT='Releer canales, función y decisión vigentes antes de ampliar.'; END IF;
 before_cat:=public.lf_profile_selector_catalog_v1();
 IF private.lf_profile_integral_admission_v1('PERFIL-PROCESS-ARCHITECT-LF') IS NOT TRUE
 THEN RAISE EXCEPTION 'PROFILE_CHANNELS_PROCESS_NOT_CURRENT' USING HINT='Terminar la renovación de Procesos antes de ampliar su canal.'; END IF;

 def:=pg_get_functiondef(fn);
 IF (length(def)-length(replace(def,old,'')))/length(old)<>1 THEN RAISE EXCEPTION 'PROFILE_CHANNELS_ANCHOR_DRIFT'; END IF;
 EXECUTE replace(def,old,new);

 -- Sin decisión, la ampliación no se admite.
 BEGIN
  UPDATE public.lf_profile_selector_policy_v1 SET channels=ARRAY['OPERACIONES','PROGRAMACION'] WHERE profile_code='PERFIL-PROCESS-ARCHITECT-LF';
  bad:=private.lf_profile_integral_admission_v1('PERFIL-PROCESS-ARCHITECT-LF');
  RAISE EXCEPTION USING ERRCODE='P0099',MESSAGE='volver';
 EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; END;
 IF bad IS NOT FALSE THEN RAISE EXCEPTION 'PROFILE_CHANNELS_ADMITTED_WITHOUT_DECISION'; END IF;

 SELECT coalesce(max(decision_number),0)+1 INTO n FROM public.lf_decisiones_gov;
 INSERT INTO public.lf_decisiones_gov(id_decision,fecha,decision,contexto,impacto,estado_original,estado_normalizado,
  documento_relacionado,observaciones,source_sheet_name,migration_batch_id,raw_payload,decision_number,created_by_execution_id)
 VALUES('DEC-LF-CANALES-PROGRAMACION-20261224',DATE '2026-12-24','UX, Producto y Procesos reciben pedidos que nacen en Programación',
  'OK del dueño por tarjeta: "Sí, a los tres, solo lectura".','Solo leer y analizar. No habilita escritura ni otros canales.',
  'VIGENTE','VIGENTE',ref,'Para retirar el permiso: volver los canales anteriores y dejar esta decisión sin vigencia en la misma migración.',
  'CHAT_OWNER_DECISION',gen_random_uuid(),jsonb_build_object('profile_channels',jsonb_build_object('decision','APPROVE','profiles',want,
   'previous',had),'owner_ref',ref,'train_execution_id',tr,'effect_authority',false),n,tr);
 FOR k IN SELECT jsonb_object_keys(want) LOOP
  UPDATE public.lf_profile_selector_policy_v1 SET channels=ARRAY(SELECT jsonb_array_elements_text(want->k)),updated_at=clock_timestamp() WHERE profile_code=k;
 END LOOP;

 -- Una lista distinta de la aprobada tampoco se admite.
 BEGIN
  UPDATE public.lf_profile_selector_policy_v1 SET channels=ARRAY['OPERACIONES','PRODUCTO','PROGRAMACION'] WHERE profile_code='PERFIL-PROCESS-ARCHITECT-LF';
  bad:=private.lf_profile_integral_admission_v1('PERFIL-PROCESS-ARCHITECT-LF');
  RAISE EXCEPTION USING ERRCODE='P0099',MESSAGE='volver';
 EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; END;
 after_cat:=public.lf_profile_selector_catalog_v1();
 IF bad IS NOT FALSE OR private.lf_profile_integral_admission_v1('PERFIL-PROCESS-ARCHITECT-LF') IS NOT TRUE
  OR (SELECT count(*) FROM public.lf_profile_selector_policy_v1 p WHERE to_jsonb(p.channels)=want->p.profile_code)<>3
  OR after_cat->>'selectable_profile_count' IS DISTINCT FROM before_cat->>'selectable_profile_count'
  OR (SELECT jsonb_agg(x-'channels' ORDER BY x->>'profile_code') FROM jsonb_array_elements(after_cat->'profiles') x)
   IS DISTINCT FROM (SELECT jsonb_agg(x-'channels' ORDER BY x->>'profile_code') FROM jsonb_array_elements(before_cat->'profiles') x)
 THEN RAISE EXCEPTION 'PROFILE_CHANNELS_READBACK_FAILED'; END IF;
END $canales$;
COMMIT;
