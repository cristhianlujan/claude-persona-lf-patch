-- Enciende las dimensiones: desde aquí cada perfil recibe las suyas en el paso 45 y las contesta en el paso 70.
-- Se publica cuando los siete perfiles ya declaran dimension_answers. Las ejecuciones abiertas no cambian: solo se
-- exige lo que cada una recibió. Para apagarlo, la misma fila con "enabled":false.
BEGIN;
DO $on$
DECLARE d jsonb;
BEGIN
 PERFORM pg_advisory_xact_lock(hashtextextended('NUCLEO:ANALYSIS_DIMENSIONS',0));
 SELECT config_value::jsonb INTO d FROM plataforma.config_global
  WHERE scope='NUCLEO' AND config_key='ANALYSIS_DIMENSIONS' ORDER BY valid_from DESC LIMIT 1;
 IF d->'version' IS DISTINCT FROM '1'::jsonb OR d->'enabled' IS DISTINCT FROM 'false'::jsonb THEN
  RAISE EXCEPTION 'Reconciliar la versión vigente de ANALYSIS_DIMENSIONS antes de encender (%)',d->'version';
 END IF;
 INSERT INTO plataforma.config_global(scope,config_key,config_value,value_type,value_status,description,valid_from)
 VALUES('NUCLEO','ANALYSIS_DIMENSIONS',(d||'{"version":2,"enabled":true}')::text,'JSON','REAL',
  'Dimensiones del análisis, encendidas para los siete perfiles.',clock_timestamp());
END $on$;
COMMIT;
