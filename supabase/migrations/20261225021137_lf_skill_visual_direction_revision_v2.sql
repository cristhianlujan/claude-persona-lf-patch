-- Apunta la ficha de búsqueda de VISUAL_DIRECTION a SKILL.md v0.5. Sus textos de selección no cambiaron.
-- Vuelta atrás: gitblob:92e91ee28c0474111db91ab48de295453ad59a42.
BEGIN;
DO $fix$
DECLARE n integer;
BEGIN
  UPDATE public.lf_skill_selection_registry_v1 SET source_revision='gitblob:47b3212a92d4ea57c30869747db7ed5ae6e6969f'
   WHERE skill_code='VISUAL_DIRECTION' AND source_revision='gitblob:92e91ee28c0474111db91ab48de295453ad59a42';
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 1 THEN RAISE EXCEPTION 'VISUAL_DIRECTION_REVISION_PRESTATE_DRIFT:%', n; END IF;
END
$fix$;
COMMIT;
