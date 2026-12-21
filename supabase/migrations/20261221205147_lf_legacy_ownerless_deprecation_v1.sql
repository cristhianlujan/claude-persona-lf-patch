-- Owner decision 2026-12-21 15:47 Lima. Historical cohort only (20261212002000).
BEGIN;
SET LOCAL lock_timeout = '3s';
DO $cohort$
DECLARE
  r record;
  failures text[] := '{}';
  cohort_id constant text := 'OWNERLESS_LEGACY_20261221_1547';
  activity timestamptz;
  seen integer := 0;
BEGIN
  -- No concurrent admissions, step appends or dispatches between snapshot and readback.
  LOCK TABLE private.lf_execution_pins_v1, public.lf_operation_execution_steps,
             private.lf_harness_dispatch_v1 IN SHARE MODE NOWAIT;
  FOR r IN SELECT * FROM (VALUES
    ('EXEC-PROFILE-GATE2-0EB827DC444E60904717AC2B', 'EJECUCION_PERFIL_LF', '2026-12-19 04:34:28.903223+00'::timestamptz, 7, 4, 'b78d19319f9a810a571819e0daef4bcd0e32eb3c223135e1e8b506fccb1103da',
     'Sin sustitución. Acción: relanzar por la ruta vigente si la necesidad sigue.'),
    ('EXEC-PROFILE-GATE2-5704F098047218EF5B1DD863', 'EJECUCION_PERFIL_LF', '2026-12-21 17:51:31.591297+00'::timestamptz, 7, 4, 'b78d19319f9a810a571819e0daef4bcd0e32eb3c223135e1e8b506fccb1103da',
     'Prueba OIDC superada. Ejecución posterior EXEC-PROFILE-GATE2-8D7B16B05A73DB33635F183A por GATE2.'),
    ('EXEC-PROFILE-GATE2-6267DF7896640F3CC2A8F1D0', 'EJECUCION_PERFIL_LF', '2026-12-21 00:52:02.99332+00'::timestamptz, 4, 4, 'b78d19319f9a810a571819e0daef4bcd0e32eb3c223135e1e8b506fccb1103da',
     '#6266 y #6269. EXEC-SKILL-8B9CF8E333418A20 y EXEC-SKILL-0D8C838FF097E73B pasaron el paso 50. La segunda reutilizó el intento 104. Ambas CANCELLED tras la prueba, sin publicación.'),
    ('EXEC-PROFILE-GATE2-65B90140C481A7B6646432FE', 'EJECUCION_PERFIL_LF', '2026-12-21 15:45:32.504214+00'::timestamptz, 9, 4, 'b78d19319f9a810a571819e0daef4bcd0e32eb3c223135e1e8b506fccb1103da',
     'Encargo repetido y completado con el mismo input_sha256 en EXEC-PROFILE-GATE2-1062AE840F5CE20EC3EF92F2.'),
    ('EXEC-PROFILE-GATE2-7017AB5FD8F956B2634738A3', 'EJECUCION_PERFIL_LF', '2026-12-18 21:24:49.973249+00'::timestamptz, 7, 4, 'b78d19319f9a810a571819e0daef4bcd0e32eb3c223135e1e8b506fccb1103da',
     '#6111. Creación del perfil cubierta por el activo Process Architect formalizado (#6298) y ejecución posterior EXEC-PROFILE-GATE2-8D7B16B05A73DB33635F183A en SALY. No acredita diagnóstico de deuda LF. Relanzarlo si sigue vigente.'),
    ('EXEC-PROFILE-GATE2-8B178C5F1B7DF9612463449E', 'EJECUCION_PERFIL_LF', '2026-12-20 01:54:06.313539+00'::timestamptz, 7, 4, 'b78d19319f9a810a571819e0daef4bcd0e32eb3c223135e1e8b506fccb1103da',
     '#6206. Admisión y actualización de Process Architect cubiertas por #6281, #6298 y ejecución posterior EXEC-PROFILE-GATE2-8D7B16B05A73DB33635F183A completada.'),
    ('EXEC-PROFILE-GATE2-B58E3813BCBBF360291B1F01', 'EJECUCION_PERFIL_LF', '2026-12-21 17:37:25.073272+00'::timestamptz, 5, 4, 'b78d19319f9a810a571819e0daef4bcd0e32eb3c223135e1e8b506fccb1103da',
     'Producto relanzado por GATE2 con el mismo input_sha256 en EXEC-PROFILE-GATE2-E6FDA4B8EA534239A1B30B41 (#6361). No reanudar ni asignar owner al histórico.'),
    ('EXEC-PROFILE-GATE2-BE40EEA7FB645874003AAD3D', 'EJECUCION_PERFIL_LF', '2026-12-21 18:12:04.190414+00'::timestamptz, 7, 4, 'dcc8d096ab96b6dc5eed1a4e1354a786c9ec4b1247bbeca86604ab49bb5552ce',
     'Prueba D06 superada. Procesos completó 11/11 en EXEC-PROFILE-GATE2-8D7B16B05A73DB33635F183A tras #6338.'),
    ('EXEC-SALY-P5-50054276163-8c43b40c1ec9', 'EJECUCION_P5_SALY', '2026-12-17 12:38:09.695381+00'::timestamptz, 2, 0, NULL,
     'Sin sustitución. Acción: relanzar por la ruta vigente si la necesidad sigue.'),
    ('EXEC-SKILL-075101D8D8BA2BA5', 'ACTUALIZACION_SKILL_LF', '2026-12-20 01:40:13.80146+00'::timestamptz, 9, 0, NULL,
     'Actualización de ACT-0045 completada en EXEC-SKILL-4B2FFB94D70980A2.')
  ) AS t(id, op, stamp, steps, pins, revision, disposition)
  LOOP
    seen := seen + 1;
    SELECT greatest(e.started_at,e.updated_at,
             (SELECT max(s.observed_at) FROM public.lf_operation_execution_steps s WHERE s.execution_id=r.id))
      INTO activity
      FROM public.lf_operation_execution e
     WHERE e.execution_id=r.id AND e.operation_code=r.op AND e.updated_at=r.stamp
       AND e.status='IN_PROGRESS' AND e.completed_at IS NULL
       AND NOT (e.lease_owner IS NOT NULL AND e.lease_expires_at > clock_timestamp())
       AND NOT EXISTS (SELECT FROM private.lf_harness_execution_deprecation_v1 d WHERE d.execution_id=r.id)
       AND NOT EXISTS (SELECT FROM private.lf_harness_dispatch_v1 d WHERE d.execution_id=r.id AND d.status IN ('QUEUED','CLAIMED'))
       AND (SELECT count(*) FROM public.lf_operation_execution_steps s WHERE s.execution_id=r.id)=r.steps
       AND (SELECT count(*)=r.pins AND count(*) FILTER (WHERE p.pin_kind='OWNER_LANE')=0
               AND count(*) FILTER (WHERE p.pin_kind='OPERATION_REVISION')=CASE WHEN r.revision IS NULL THEN 0 ELSE 1 END
               AND (max(p.pin_sha256) FILTER (WHERE p.pin_kind='OPERATION_REVISION')) IS NOT DISTINCT FROM r.revision
              FROM private.lf_execution_pins_v1 p WHERE p.execution_id=r.id)
     FOR UPDATE OF e;
    IF NOT FOUND THEN
      failures := array_append(failures,'SNAPSHOT_DRIFT:'||r.id);
      CONTINUE;
    END IF;
    INSERT INTO private.lf_harness_execution_deprecation_v1
      (execution_id,cohort,reason_code,reason_text,operation_code,status_at_deprecation,last_activity_at)
    VALUES (r.id,cohort_id,'LEGACY_WITHOUT_OWNER_LANE',r.disposition,r.op,'IN_PROGRESS',activity);
    IF NOT EXISTS (SELECT FROM private.lf_harness_execution_deprecation_v1 d
       JOIN public.lf_operation_execution e USING (execution_id)
       WHERE d.execution_id=r.id AND d.cohort=cohort_id AND d.reason_text=r.disposition
         AND d.reason_code='LEGACY_WITHOUT_OWNER_LANE' AND d.last_activity_at=activity
         AND d.operation_code=r.op AND d.status_at_deprecation=e.status
         AND e.status='IN_PROGRESS' AND e.updated_at=r.stamp)
       OR EXISTS (SELECT FROM private.lf_operation_execution_open_v1 o WHERE o.execution_id=r.id) THEN
      failures := array_append(failures,'READBACK_FAILED:'||r.id);
    END IF;
  END LOOP;
  IF seen<>10 OR cardinality(failures)>0 OR
     (SELECT count(*) FROM private.lf_harness_execution_deprecation_v1 WHERE cohort=cohort_id)<>10 THEN
    RAISE EXCEPTION 'LEGACY_DEPRECATION_ABORT: %', failures
      USING HINT='Reconcile the ten exact IDs, pins, activity, leases, dispatches and open view before retrying the Train.';
  END IF;
EXCEPTION WHEN lock_not_available THEN
  RAISE EXCEPTION 'LEGACY_DEPRECATION_BUSY' USING HINT='Retry the Train after concurrent work finishes and recheck the cohort.';
END $cohort$;
COMMIT;
