-- Pedido 11: registrar segunda recurrencia del lease vencido antes de transmisión.
BEGIN;

DO $recurrence$
DECLARE
  v_rows integer;
BEGIN
  UPDATE transversal.error_knowledge
  SET frecuencia=2,
      ultima_vez='2026-11-29 23:45:38.123217+00'::timestamptz,
      updated_at=clock_timestamp(),
      validacion=coalesce(validacion,'') ||
        E'\nRecurrencia 2: RUN 18 / claim 13 / reserva 6 repitieron el patrón; RUN 18 terminó FALLIDO/LEASE_EXPIRED, claim 13 EXPIRED y reserva 6 permaneció RESERVED_NOT_DISPATCHED. Recuperación final: RUN 21 EXITOSO, claim 16 DONE, pedido 11 TERMINADO.',
      evidencia=coalesce(evidencia,'') ||
        E'\nReadback 2026-11-29T23:48Z: RUN 18 attempt 2 FALLIDO/LEASE_EXPIRED; claim 13 EXPIRED; reserva 6 RESERVED_NOT_DISPATCHED; RUN 21 attempt 3 EXITOSO; artifact SHA 1806d5637731c75186c5f82785ea5281f600957e49cc518fb8761109a1b0f242.'
  WHERE codigo='SALY-CREATIVE-RESERVED-RUN-LEASE-EXPIRED-RETRY-20261129-001'
    AND frecuencia=1;

  GET DIAGNOSTICS v_rows = ROW_COUNT;
  IF v_rows<>1 THEN
    RAISE EXCEPTION 'SALY11_LEASE_RECURRENCE_UPDATE_EXPECTED_1_GOT_%',v_rows;
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM transversal.error_knowledge
    WHERE codigo='SALY-CREATIVE-RESERVED-RUN-LEASE-EXPIRED-RETRY-20261129-001'
      AND frecuencia=2
      AND ultima_vez='2026-11-29 23:45:38.123217+00'::timestamptz
      AND evidencia LIKE '%RUN 18 attempt 2 FALLIDO/LEASE_EXPIRED%'
  ) THEN
    RAISE EXCEPTION 'SALY11_LEASE_RECURRENCE_READBACK_FAILED';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM saly.creative_orders o
    JOIN saly.creative_order_items i ON i.order_id=o.id
    JOIN saly.creative_runs r ON r.id=(i.qa_receipt->>'run_id')::bigint
    WHERE o.id=11 AND i.id=15
      AND o.status='TERMINADO'
      AND i.status='TERMINADO'
      AND r.id=21
      AND r.state='EXITOSO'
      AND r.output_evidence->>'sha256'='1806d5637731c75186c5f82785ea5281f600957e49cc518fb8761109a1b0f242'
  ) THEN
    RAISE EXCEPTION 'SALY11_LEASE_RECURRENCE_TERMINAL_DRIFT';
  END IF;

  RAISE NOTICE 'SALY11_LEASE_RECURRENCE|PASS|frequency=2|order=TERMINADO|run=21';
END
$recurrence$;

COMMIT;
