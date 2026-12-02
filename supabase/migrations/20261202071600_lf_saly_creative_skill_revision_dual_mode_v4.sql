BEGIN;
DO $bind$
DECLARE previous text;
BEGIN
 SELECT source_revision INTO STRICT previous FROM public.lf_skill_selection_registry_v1
 WHERE skill_code='SALY_CREATIVE_FACTORY' FOR UPDATE;
 IF previous NOT IN ('gitblob:ec6a97a55b20a5ea3292b81ef6bb374d2a4a9380','gitblob:e5fecbc3df0ad27d7afc20787f1f0a9cddbd06a8')
 THEN RAISE EXCEPTION 'SALY_SKILL_SOURCE_REVISION_CONFLICT'; END IF;
 UPDATE public.lf_skill_selection_registry_v1 SET source_revision='gitblob:e5fecbc3df0ad27d7afc20787f1f0a9cddbd06a8'
 WHERE skill_code='SALY_CREATIVE_FACTORY' AND source_revision=previous;
 IF NOT EXISTS (SELECT 1 FROM public.lf_skill_selection_registry_v1 WHERE skill_code='SALY_CREATIVE_FACTORY' AND source_revision='gitblob:e5fecbc3df0ad27d7afc20787f1f0a9cddbd06a8') THEN RAISE EXCEPTION 'SALY_SKILL_REVISION_READBACK'; END IF;
END
$bind$;
COMMIT;
