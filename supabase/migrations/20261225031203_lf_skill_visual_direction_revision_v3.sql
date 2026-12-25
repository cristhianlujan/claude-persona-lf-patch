-- Apunta la ficha de búsqueda de VISUAL_DIRECTION a SKILL.md v0.6. Sus textos de selección no cambiaron.
-- Vuelta atrás: gitblob:47b3212a92d4ea57c30869747db7ed5ae6e6969f.
BEGIN;
DO $fix$
DECLARE n integer;
BEGIN
  UPDATE public.lf_skill_selection_registry_v1 SET source_revision='gitblob:a745231e8d0fece51b77bc0186694136bfc4deed'
   WHERE skill_code='VISUAL_DIRECTION' AND source_revision='gitblob:47b3212a92d4ea57c30869747db7ed5ae6e6969f';
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 1 THEN RAISE EXCEPTION 'VISUAL_DIRECTION_REVISION_PRESTATE_DRIFT:%', n; END IF;
END
$fix$;
COMMIT;
