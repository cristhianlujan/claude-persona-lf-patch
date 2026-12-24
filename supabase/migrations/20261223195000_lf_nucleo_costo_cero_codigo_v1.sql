-- Núcleo plataforma: código de resultado que exige la puerta de propuesta para ZERO_COST_ONLY v4.
-- Decisión del dueño 23/12/2026 14:46 Lima. Agrega una fila de catálogo. Sin DDL, sin publicar reglas y sin efecto en ejecución.
BEGIN;
DO $pre$
BEGIN
  IF EXISTS (SELECT 1 FROM plataforma.nucleo_errores WHERE codigo = 'RUNTIME_CONFIG_MODEL_COST_NOT_ZERO') THEN
    RAISE EXCEPTION 'NUCLEO_COSTO_CERO_CODIGO_PREEXISTS_RECONCILE';
  END IF;
END $pre$;

INSERT INTO plataforma.nucleo_errores (codigo, puerta, significado, accion) VALUES
  ('RUNTIME_CONFIG_MODEL_COST_NOT_ZERO', 'MODULO.D06',
   'El modelo que ejecuta el perfil no acredita costo cero',
   'Ejecutar el perfil con el modelo de la conversación nativa autorizada y reintentar el mismo paso. No cambiar a un proveedor de pago.');

DO $post$
BEGIN
  IF (SELECT count(*) FROM plataforma.nucleo_errores
       WHERE codigo = 'RUNTIME_CONFIG_MODEL_COST_NOT_ZERO' AND puerta = 'MODULO.D06') <> 1 THEN
    RAISE EXCEPTION 'NUCLEO_COSTO_CERO_CODIGO_READBACK_FAILED';
  END IF;
END $post$;
COMMIT;
