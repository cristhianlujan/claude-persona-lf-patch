-- El texto de ayuda de tres bloqueos pedia adjuntar una atestacion que ninguna ruta de cambio usa.
-- Ahora nombra la ruta y enlaza la seccion de la guia. Solo datos: sin DDL, sin cambiar que se bloquea.
BEGIN;
DO $pre$
BEGIN
  IF (SELECT count(*) FROM public.lf_router_block_guidance_v1 WHERE (blocking_code, implement_in) IN (
      ('BLOCK_SCOPE_SEMANTICS_UNATTESTED','Adjuntar la atestacion semantica del alcance.'),
      ('BLOCK_UNSTRUCTURED_MUTATION_INTENT_UNATTESTED','Estructurar la intencion de mutacion y atestiguarla en el sobre de entrada.'),
      ('BLOCK_EXPLICIT_TARGET_INTENT_ATTESTATION_REQUIRED','Adjuntar la atestacion explicita de objetivo en el sobre de entrada.'))) <> 3 THEN
    RAISE EXCEPTION 'LF_ROUTER_GUIDANCE_PREIMAGE_CHANGED';
  END IF;
END $pre$;

UPDATE public.lf_router_block_guidance_v1 g
SET implement_in = m.motivo ||
  ' No es falta de permiso y reescribir la frase no lo resuelve. Usa la ruta de tu caso:'
  ' funcion, tabla o valor de configuracion = PR con migracion (docs/harness/consumo/cambiar_la_base.md#camino-normal);'
  ' regla = Issue op=proponer (docs/harness/consumo/proponer_una_regla.md#camino-normal);'
  ' correr un perfil = docs/harness/consumo/correr_un_perfil.md. Otros casos: docs/harness/INDEX.md.'
FROM (VALUES
  ('BLOCK_SCOPE_SEMANTICS_UNATTESTED','El pedido de cambio lleva una negacion (sin, no, excepto) y el Router no la interpreta.'),
  ('BLOCK_UNSTRUCTURED_MUTATION_INTENT_UNATTESTED','Es un pedido de cambio en lenguaje natural y el Router no lo convierte en una operacion.'),
  ('BLOCK_EXPLICIT_TARGET_INTENT_ATTESTATION_REQUIRED','Indicar el objetivo de un cambio no lo autoriza en el Router.')
) AS m(blocking_code, motivo)
WHERE g.blocking_code = m.blocking_code;

DO $post$
BEGIN
  IF (SELECT count(*) FROM public.lf_router_block_guidance_v1
      WHERE implement_in LIKE '%cambiar_la_base.md#camino-normal%proponer_una_regla.md#camino-normal%') <> 3 THEN
    RAISE EXCEPTION 'LF_ROUTER_GUIDANCE_READBACK_FAILED';
  END IF;
END $post$;
COMMIT;
