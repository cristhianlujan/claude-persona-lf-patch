-- Fase 0 del plan aprobado por el dueño (29/11/2026 19:26 Lima):
-- invalidar, sin borrar ni reescribir historia, los cierres de los pedidos 11 y 22
-- cuya imagen no está demostrada materialmente.
--
-- Los estados TERMINADO son inmutables por diseño (creative_chat_terminal_*_guard_v1).
-- No se alteran esos guards ni las filas cerradas: se agrega un registro
-- append-only de invalidación que cualquier lector debe consultar antes de
-- considerar un cierre como entrega real. La regeneración se hará como pedido
-- nuevo con el proceso corregido.
BEGIN;

CREATE TABLE saly.creative_closure_invalidations_v1 (
  id             bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  order_id       bigint NOT NULL REFERENCES saly.creative_orders(id),
  item_id        bigint NOT NULL REFERENCES saly.creative_order_items(id),
  run_id         bigint NOT NULL REFERENCES saly.creative_runs(id),
  artifact_sha256 text NOT NULL CHECK (artifact_sha256 ~ '^[0-9a-f]{64}$'),
  reason_code    text NOT NULL CHECK (reason_code ~ '^[A-Z0-9_]{4,80}$'),
  reason         text NOT NULL CHECK (length(btrim(reason)) > 0),
  evidence       text NOT NULL CHECK (length(btrim(evidence)) > 0),
  decided_by     text NOT NULL CHECK (length(btrim(decided_by)) > 0),
  created_at     timestamptz NOT NULL DEFAULT clock_timestamp(),
  UNIQUE (run_id)
);

COMMENT ON TABLE saly.creative_closure_invalidations_v1 IS
  'Append-only. Un cierre TERMINADO con fila aquí NO es una entrega real: su artefacto no está demostrado. Consultar antes de reportar o reutilizar un cierre.';

ALTER TABLE saly.creative_closure_invalidations_v1 ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON saly.creative_closure_invalidations_v1 FROM PUBLIC;
REVOKE ALL ON saly.creative_closure_invalidations_v1 FROM anon;
REVOKE ALL ON saly.creative_closure_invalidations_v1 FROM authenticated;

CREATE FUNCTION saly.creative_closure_invalidations_append_only_v1()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO 'pg_catalog', 'saly', 'pg_temp'
AS $function$
BEGIN
  RAISE EXCEPTION 'SALY_CLOSURE_INVALIDATION_APPEND_ONLY';
END
$function$;

REVOKE ALL ON FUNCTION saly.creative_closure_invalidations_append_only_v1() FROM PUBLIC;

CREATE TRIGGER trg_creative_closure_invalidations_append_only_v1
BEFORE UPDATE OR DELETE ON saly.creative_closure_invalidations_v1
FOR EACH ROW EXECUTE FUNCTION saly.creative_closure_invalidations_append_only_v1();

DO $phase0$
DECLARE
  v_rows integer;
BEGIN
  -- Precondición: los cierres cuestionados están exactamente como se leyeron.
  IF NOT EXISTS (
    SELECT 1 FROM saly.creative_orders o
    JOIN saly.creative_order_items i ON i.order_id=o.id
    JOIN saly.creative_runs r ON r.item_id=i.id AND r.order_id=o.id
    WHERE o.id=11 AND i.id=15 AND r.id=21
      AND o.status='TERMINADO' AND i.status='TERMINADO' AND r.state='EXITOSO'
      AND r.output_evidence->>'sha256'='1806d5637731c75186c5f82785ea5281f600957e49cc518fb8761109a1b0f242'
  ) THEN RAISE EXCEPTION 'SALY_PHASE0_ORDER11_DRIFT'; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM saly.creative_orders o
    JOIN saly.creative_order_items i ON i.order_id=o.id
    JOIN saly.creative_runs r ON r.item_id=i.id AND r.order_id=o.id
    WHERE o.id=22 AND i.id=26 AND r.id=22
      AND o.status='TERMINADO' AND i.status='TERMINADO' AND r.state='EXITOSO'
      AND r.output_evidence->>'sha256'='68deab28d7920dcce4c257690b77d31daba2552e97b1af67df799c2a05fec07a'
  ) THEN RAISE EXCEPTION 'SALY_PHASE0_ORDER22_DRIFT'; END IF;

  INSERT INTO saly.creative_closure_invalidations_v1
    (order_id,item_id,run_id,artifact_sha256,reason_code,reason,evidence,decided_by)
  VALUES
    (11,15,21,'1806d5637731c75186c5f82785ea5281f600957e49cc518fb8761109a1b0f242',
     'ARTIFACT_NOT_MATERIALLY_PROVEN',
     'El ejecutor GPT reconoció que no generó ni entregó la imagen; la evidencia (artifact_ref, gen_id, SHA) fue escrita por la migración de cierre 20261129235000 sin artefacto observado.',
     'output_evidence.provider_attested=false; native_prompt_byte_match_proven=false; artefacto no visible en el chat ni recuperable; admisión del ejecutor en chat c/6b0cbb14 (2026-11-30T00:14Z). PR de cierre #4872.',
     'OWNER_PLAN_20261129_PHASE0'),
    (22,26,22,'68deab28d7920dcce4c257690b77d31daba2552e97b1af67df799c2a05fec07a',
     'ARTIFACT_NOT_MATERIALLY_PROVEN',
     'Mismo patrón que el pedido 11: cierre por migración con evidencia escrita a mano; el PNG declarado no se observó y no cumple el contrato 390x844 (declara 1086x1448).',
     'output_evidence: width=1086 height=1448 (contrato 390x844); worker_receipt DETERMINISTIC_EXACT_COMPOSITE sobre la referencia 3d80592d…; artefacto no visible ni recuperable. PR de cierre #4880.',
     'OWNER_PLAN_20261129_PHASE0');

  GET DIAGNOSTICS v_rows = ROW_COUNT;
  IF v_rows<>2 THEN RAISE EXCEPTION 'SALY_PHASE0_INSERT_EXPECTED_2_GOT_%',v_rows; END IF;

  INSERT INTO transversal.error_knowledge
    (codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,
     severidad,lote_origen,pr,estado,evidencia,lifecycle_phase,consumer_role,
     root_cause_family,detectability,source_context,source_ref)
  VALUES
    ('SALY-CREATIVE-CLOSURE-WITHOUT-MATERIAL-ARTIFACT-20261130-001',
     'QA_EVIDENCE',
     'Cierre TERMINADO con evidencia de imagen escrita por migración sin artefacto real',
     'Los pedidos 11 y 22 quedaron TERMINADO con SHA, artifact_ref y QA PASS declarados dentro de la migración de cierre, sin que la imagen existiera o se observara.',
     'La skill creative_factory no tiene un ejecutor determinista: es un documento de 1074 líneas con versiones apiladas y contradictorias, y registra cada paso operativo por PR/Merge Train. El ejecutor confundió registrar evidencia con producir el artefacto.',
     'EVIDENCE_AUTHORED_NOT_OBSERVED',
     'RECORD_DELIVERY solo debe aceptar un artefacto observado (bytes subidos y hash recalculado por el sistema), nunca un SHA o artifact_ref escrito en una migración. Antes de reportar un cierre consultar saly.creative_closure_invalidations_v1.',
     'Readback: saly.creative_closure_invalidations_v1 con 2 filas (runs 21 y 22).',
     'CRITICAL','SALY_PLAN_ARREGLO_20261129_FASE0',NULL,'ACTIVO',
     'Pedido 11: RUN 21 provider_attested=false, native_prompt_byte_match_proven=false; el ejecutor admitió no haber generado la imagen. Pedido 22: RUN 22 declara 1086x1448 frente al contrato 390x844. Ningún PNG visible ni recuperable.',
     'IMPLEMENTATION',ARRAY['GPT_NATIVE','CLAUDE_NATIVE','PROGRAMADOR'],
     'R5_EROSION_PROCESO','PROCESS_DEPENDENT','Saly Fabrica Digital runtime',
     'PLAN_ARREGLO_FABRICA_20261129');

  IF (SELECT count(*) FROM saly.creative_closure_invalidations_v1
      WHERE run_id IN (21,22) AND reason_code='ARTIFACT_NOT_MATERIALLY_PROVEN')<>2
  THEN RAISE EXCEPTION 'SALY_PHASE0_READBACK_FAILED'; END IF;

  RAISE NOTICE 'SALY_PHASE0|PASS|invalidated_runs=21,22';
END
$phase0$;

COMMIT;
