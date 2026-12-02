BEGIN;

ALTER TABLE saly.creative_orders DROP CONSTRAINT creative_orders_design_mode_check,
 ADD CONSTRAINT creative_orders_design_mode_check CHECK (design_mode='EXPLORE' OR (project_id=2 AND design_mode='PRODUCTION'));
ALTER TABLE saly.creative_context_sets DROP CONSTRAINT creative_context_sets_mode_check,
 ADD CONSTRAINT creative_context_sets_mode_check CHECK (mode='EXPLORE' OR (project_id=2 AND mode='PRODUCTION'));

-- Provision one recipe context through the existing identity and seal triggers.
DO $context$
DECLARE src saly.creative_context_sets; dest bigint;
BEGIN
 SELECT * INTO STRICT src FROM saly.creative_context_sets WHERE id=5 AND project_id=2 AND state='SEALED' AND mode='EXPLORE';
 INSERT INTO saly.creative_context_sets(project_id,code,version_label,mode,state,provenance)
 VALUES(2,'SALY_CREATIVE_PRODUCTION_V4','v4','PRODUCTION','DRAFT',src.provenance) RETURNING id INTO dest;
 INSERT INTO saly.creative_context_tokens(context_set_id,identity_version_id,role,value_sha256)
 SELECT dest,identity_version_id,role,value_sha256 FROM saly.creative_context_tokens WHERE context_set_id=src.id;
 UPDATE saly.creative_context_sets SET state='SEALED' WHERE id=dest AND state='DRAFT';
END
$context$;

-- The fixed experiment key selects the authorized historical scenario and mode.
CREATE FUNCTION public.lf_saly_creative_experiment_create_v4(p_experiment text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,saly,pg_temp AS $body$
DECLARE src saly.creative_orders; src_copy saly.creative_render_copy_v1;
 auth saly.creative_render_authorizations_v1; v_mode text; ctx bigint; ord bigint; item bigint;
 key text; parent_id bigint; scope jsonb;
BEGIN
 IF p_experiment IS NULL OR p_experiment NOT IN ('26-A','26-B','27-A','27-B') THEN RAISE EXCEPTION 'EXPERIMENT_NOT_AUTHORIZED'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('SALY_CREATIVE_V4_EXPERIMENTS',0));
 v_mode:=CASE right(p_experiment,1) WHEN 'A' THEN 'PRODUCTION' ELSE 'EXPLORE' END;
 parent_id:=left(p_experiment,2)::bigint;
 key:='SALY_CREATIVE_V4_'||replace(p_experiment,'-','_');
 SELECT o.id,i.id INTO ord,item FROM saly.creative_orders o JOIN saly.creative_order_items i ON i.order_id=o.id WHERE o.project_id=2 AND o.request_key=key;
 IF FOUND THEN RETURN jsonb_build_object('order_id',ord,'item_id',item,'mode',v_mode); END IF;
 SELECT * INTO STRICT src FROM saly.creative_orders WHERE id=parent_id AND project_id=2 AND code=CASE parent_id WHEN 26 THEN 'SALY_EXP_AB_SOLICITAR_20261202' ELSE 'SALY_EXP_AB_HOME_20261202' END;
 SELECT * INTO STRICT src_copy FROM saly.creative_render_copy_v1 WHERE order_id=src.id;
 SELECT * INTO STRICT auth FROM saly.creative_render_authorizations_v1 WHERE order_id=src.id;
 SELECT id INTO STRICT ctx FROM saly.creative_context_sets WHERE project_id=2 AND state='SEALED' AND creative_context_sets.mode=CASE right(p_experiment,1) WHEN 'A' THEN 'PRODUCTION' ELSE 'EXPLORE' END AND code=CASE WHEN v_mode='PRODUCTION' THEN 'SALY_CREATIVE_PRODUCTION_V4' ELSE 'SALY_FULL_ACTIVE_DS_20261124' END;
 scope:=jsonb_build_object('module',src.scope_json->'module','state_code',src.scope_json->'state_code','queue_mode','SERIAL_V1','review_only',true,'creative_version',4,'base_order_id',src.id,'experiment',p_experiment,'literal_request',(SELECT string_agg(value,' / ' ORDER BY k) FROM jsonb_each_text(src_copy.copy) e(k,value)));
 INSERT INTO saly.creative_orders(project_id,context_set_id,code,request_key,title,request_kind,design_mode,requested_by,scope_json,identity_snapshot,status)
 VALUES(2,ctx,key,key,src.title||' '||p_experiment,'APP_SCREEN_SINGLE',v_mode,'CHAT_USER',scope,'{}','PLANIFICADO') RETURNING id INTO ord;
 INSERT INTO saly.creative_order_items(order_id,code,ordinal,kind,title,acceptance_json,context_json,status)
 VALUES(ord,key||'_SCREEN',1,'SCREEN',src.title,'{}','{}','PENDIENTE') RETURNING id INTO item;
 INSERT INTO saly.creative_render_authorizations_v1(order_id,item_id,layout,authorized_by,reason)
 VALUES(ord,item,auth.layout,'OWNER_APPROVED_EXPERIMENT_20261202','Comparación V4 '||p_experiment);
 INSERT INTO saly.creative_render_copy_v1(order_id,copy,visual,base_order_id,cta_bg,cta_fg,logo_source,logo_id,logo_sha256,source_note,width,height)
 VALUES(ord,src_copy.copy,'{}',src.id,src_copy.cta_bg,src_copy.cta_fg,src_copy.logo_source,src_copy.logo_id,src_copy.logo_sha256,'Contrato V4 de pantalla sin marco',1206,2622);
 RETURN jsonb_build_object('order_id',ord,'item_id',item,'mode',v_mode);
END
$body$;
REVOKE ALL ON FUNCTION public.lf_saly_creative_experiment_create_v4(text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_saly_creative_experiment_create_v4(text) TO service_role;

CREATE FUNCTION public.lf_saly_creative_dispatch_spec_v4(p_order_id bigint)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,saly,pg_temp AS $body$
DECLARE s jsonb; o saly.creative_orders;
BEGIN
 s:=saly.creative_render_spec_v1(p_order_id);
 SELECT * INTO STRICT o FROM saly.creative_orders WHERE id=p_order_id;
 IF o.scope_json->>'creative_version' IS DISTINCT FROM '4' THEN RETURN s; END IF;
 RETURN s || jsonb_build_object('dispatch_version',4,'mode',o.design_mode,'project_id',o.project_id,'experiment',o.scope_json->'experiment','state_code',o.scope_json->'state_code');
END
$body$;
REVOKE ALL ON FUNCTION public.lf_saly_creative_dispatch_spec_v4(bigint) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lf_saly_creative_dispatch_spec_v4(bigint) TO service_role;

CREATE FUNCTION saly.creative_render_v4_guard() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,saly,pg_temp AS $body$
DECLARE s jsonb; r jsonb:=NEW.render_receipt;
BEGIN
 s:=public.lf_saly_creative_dispatch_spec_v4(NEW.order_id);
 IF s->>'dispatch_version' IS DISTINCT FROM '4' THEN RETURN NEW; END IF;
 IF r->>'mode' IS DISTINCT FROM s->>'mode' OR r->>'engine' IS DISTINCT FROM (CASE s->>'mode' WHEN 'EXPLORE' THEN 'GPT_COMPOSITION' ELSE 'DETERMINISTIC_RECIPE' END)
 OR r->>'sha256' IS DISTINCT FROM NEW.png_sha256 OR r->>'frame' IS DISTINCT FROM 'SCREEN_ONLY'
 OR r->>'final_ocr' IS DISTINCT FROM 'PASS' OR coalesce(r->>'contract_sha256','') !~ '^[0-9a-f]{64}$'
 OR (s->>'mode'='EXPLORE' AND coalesce(r->>'composition_sha256','') !~ '^[0-9a-f]{64}$') THEN RAISE EXCEPTION 'SALY_V4_RENDER_RECEIPT_INVALID'; END IF;
 RETURN NEW;
END
$body$;
CREATE TRIGGER creative_render_v4_guard BEFORE INSERT ON saly.creative_renders_v1 FOR EACH ROW EXECUTE FUNCTION saly.creative_render_v4_guard();
SELECT public.lf_write_pipeline_ekb_v1('ESCRITURA_BASE_CONOCIMIENTO_LF',jsonb_build_object(
 'codigo','SALY-CREATIVE-MODE-ENGINE-EVIDENCE-20261202','categoria','CREATIVE_FACTORY',
 'titulo','El modo declarado no acredita el motor ejecutado',
 'descripcion','Pedidos históricos 26 y 27 no sirven como comparación de motores.',
 'causa_raiz','Intake limitado a EXPLORE y renderer determinista único.',
 'prevencion','Sellar modo y versión, verificar la ruta real y juzgar el PNG final.',
 'validacion','Rechazar cruce de motores, verificar OCR final, hash y comprobante por pedido.',
 'severidad','High','lifecycle_phase','IMPLEMENTATION','consumer_role',jsonb_build_array('PROGRAMMING_AGENT'),
 'root_cause_family','R2_NO_VE','detectability','PROCESS_DEPENDENT','source_context','SALY creative_factory V4',
 'source_ref','GitHub #5039; Actions 46821848185 y 46822483953',
 'evidencia','26/item30: RENDER_COPY_PATTERN_UNSUPPORTED. 27/item31: render 47, motor determinista, 390x844, QA 5/6, no válido como EXPLORE. #5039: 9 pruebas de contrato pasaron.'),'SALY-CREATIVE-MODE-ENGINE-20261202');
COMMIT;
