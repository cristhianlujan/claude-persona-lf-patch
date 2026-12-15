"""P5 candidate read-only resolver. Caller supplies an authorized DB-API connection.
No production fallback; no implicit activation; no credential or network setup.
A resolution is not a generation receipt or authorization to render.
"""
import json

def resolve(conn, *, mode, channel, audience, device, target, version_id=None, context_id=None):
    with conn.cursor() as cur:
        if mode == "PRODUCTION":
            if version_id is not None or context_id is not None:
                raise ValueError("PRODUCTION_EXPLICIT_CANDIDATE_FORBIDDEN")
            cur.execute("""SELECT v.id,v.manifest_json,v.manifest_sha256
                FROM visual.standard_activations a JOIN visual.standard_versions v
                ON v.id=a.standard_version_id AND v.brand_code=a.brand_code AND v.kind=a.kind
                WHERE a.brand_code='SALY' AND a.kind='BRAND' AND v.state='APPROVED'
                AND a.channel_code=%s AND a.audience_code=%s AND a.device_class=%s AND a.output_target=%s
                AND a.valid_from<=now() AND (a.valid_to IS NULL OR a.valid_to>now())
                AND v.manifest_sha256=encode(extensions.digest(v.manifest_json::text,'sha256'),'hex')""",
                (channel,audience,device,target))
        elif mode == "EXPLORE":
            if version_id is None or context_id is None:
                raise ValueError("EXPLICIT_CANDIDATE_AND_CONTEXT_REQUIRED")
            cur.execute("""SELECT v.id,v.manifest_json,v.manifest_sha256
                FROM visual.standard_versions v JOIN saly.creative_context_sets c ON c.id=%s
                JOIN saly.proyecto p ON p.id=c.project_id
                WHERE v.id=%s AND v.brand_code='SALY' AND v.kind='BRAND'
                AND v.state IN ('DRAFT','CANDIDATE') AND c.state='DRAFT' AND c.mode='EXPLORE'
                AND p.codigo='SALY-001'
                AND c.provenance::jsonb->>'standard_version_id'=v.id::text
                AND c.provenance::jsonb->>'manifest_sha256'=v.manifest_sha256
                AND v.manifest_sha256=encode(extensions.digest(v.manifest_json::text,'sha256'),'hex')
                AND (SELECT count(*) FROM saly.creative_context_tokens t WHERE t.context_set_id=c.id)=2
                AND (SELECT count(*) FROM saly.creative_context_tokens t JOIN saly.identity_versions iv ON iv.id=t.identity_version_id JOIN saly.identity_elements e ON e.id=iv.element_id
                    WHERE t.context_set_id=c.id AND t.role='OFFICIAL' AND e.project_id=c.project_id AND iv.approval_status='APPROVED'
                    AND t.value_sha256=encode(extensions.digest(iv.value_json::text,'sha256'),'hex')
                    AND ((e.code='color.brand.primary' AND iv.value_json->>'value'='#00C853') OR (e.code='color.action.primary.bg' AND iv.value_json->>'value'='#008200')))=2""",
                (context_id,version_id))
        else:
            raise ValueError("UNKNOWN_MODE")
        rows=cur.fetchall()
    if len(rows)!=1:
        raise ValueError("MANIFEST_MISSING_OR_AMBIGUOUS")
    vid,manifest,digest=rows[0]
    if isinstance(manifest,str): manifest=json.loads(manifest)
    if manifest["color"]["ecosystem"]["saly_rewards"]["surface"]["$value"]["hex"]!="#FDF6E2":
        raise ValueError("REWARDS_SURFACE_MISMATCH")
    return {"standard_version_id":vid,"manifest_sha256":digest,"manifest":manifest,"mode":mode,"context_id":context_id,"effect_authority":False}

# Receipt construction is declarative; an authorized writer must persist it after actual generation.
def receipt_binding(resolution):
    return {"brand_code":"SALY","mode":"EXPLORE" if resolution["mode"]=="EXPLORE" else "OFFICIAL",
            "version_refs":[{"standard_version_id":resolution["standard_version_id"],"manifest_sha256":resolution["manifest_sha256"],"context_id":resolution["context_id"]}],
            "state":"CANDIDATE","qa_status":"NOT_RUN"}
