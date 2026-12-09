-- #5663: piloto de regla constructiva ZERO_COST_ONLY.
-- Fuente: CLAUDE.md, blob fa2eec3c3bdd6c524e393f014bb80d4e1fada6e8, Zero-cost runtime policy.
-- EKB S26-CLOUDFLARE-ZERO-COST-BILLING-READ-403-001.
-- Puertas del núcleo; sin juicio sintético ni cambios al Harness.
BEGIN;
INSERT INTO plataforma.nucleo_familias(codigo,dominio,origen,descripcion,estado,min_pruebas,tipo)
VALUES ('RUNTIME_CONFIG','CALIDAD','NUEVA','Configuración en tiempo de ejecución leída desde fuentes gobernadas.','ACTIVA',2,'TECNICA');
INSERT INTO plataforma.nucleo_autoridades(codigo,tipo,descripcion)
VALUES ('POL-ZERO-COST-RUNTIME','POLITICA','CLAUDE.md blob fa2eec3c3bdd6c524e393f014bb80d4e1fada6e8, Zero-cost runtime policy; ratificación del alcance #5663.');
INSERT INTO plataforma.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES
 ('runtime_real_autorizado','boolean','ninguna','Existe un runtime real, disponible y autorizado para la ejecución operativa; falso cuando no existe o no se acredita.'),
 ('costo_cero_acreditado','boolean','ninguna','El costo monetario incremental cero está acreditado para el proveedor y entorno actual; falso ante costo, riesgo de cargo o incertidumbre.'),
 ('openai_api_live','boolean','ninguna','Se pretende ejecutar OpenAI API live, incluso cuando hay credenciales.'),
 ('evidencia_sustituta','boolean','ninguna','Se pretende usar adaptador o verificador de prueba, fixture, resultado esperado, resumen o reconstrucción manual como ejecución real.'),
 ('bypass_generador','boolean','ninguna','Se pretende saltar la ejecución real del perfil e ir directamente a un generador downstream.'),
 ('atestacion_requerida_disponible','boolean','ninguna','El verificador de atestación independiente requerido está disponible; verdadero si no es requerido por el contrato.');
INSERT INTO plataforma.nucleo_familia_vocabulario(familia,hecho,origen)
SELECT 'RUNTIME_CONFIG',codigo,'CURADO' FROM plataforma.nucleo_hechos WHERE codigo IN ('runtime_real_autorizado','costo_cero_acreditado','openai_api_live','evidencia_sustituta','bypass_generador','atestacion_requerida_disponible');
DO $proposal$
DECLARE p jsonb := '{"codigo":"ZERO_COST_ONLY","clave":"zero_cost_only","titulo":"Bloqueo de ejecución operativa de perfiles sin runtime real autorizado de costo cero acreditado","descripcion":"Antes de invocar un runtime operativo de perfiles, exigir proveedor real autorizado y costo monetario incremental cero acreditado en el entorno actual. Bloquear API, hosted model, servicio externo, crédito, add-on o endpoint que pueda generar un cargo o cuyo costo cero no esté acreditado. OpenAI API live está deshabilitada aun con credenciales; su implementación anterior solo se conserva como referencia o prueba offline, y run_openai_profile.py debe fallar cerrado con PAID_PROVIDER_DISABLED_BY_ZERO_COST_POLICY sin efectuar requests. Si no existe runtime real autorizado de costo cero, o no está disponible el verificador de atestación independiente exigido por el contrato, devolver BLOCK_PIPELINE; nunca fallback pagado, adaptador/verificador de prueba, fixture, resultado esperado, resumen de decisión, reconstrucción manual de profile_output ni salto directo al generador. No atribuir un error de disponibilidad o cuota al juicio semántico.","familia":"RUNTIME_CONFIG","naturaleza":"CONDUCTA","autoridad":"POL-ZERO-COST-RUNTIME","dueno":"LF_GOVERNANCE","alcance":"GLOBAL","modo":"FIJA","clase":"TRANSVERSAL","efecto":"BLOQUEAR","impacto":"IMPLEMENTAR","origen":{"tipo":"CHAT","ref":"https://github.com/cristhianlujan/claude-persona-lf-patch/issues/5663","solicitante":"Cristhian Lujan"},"condicion":{"op":"o","izq":{"op":"o","izq":{"op":"o","izq":{"op":"o","izq":{"op":"o","izq":{"op":"=","izq":{"hecho":"runtime_real_autorizado"},"der":{"lit":false}},"der":{"op":"=","izq":{"hecho":"costo_cero_acreditado"},"der":{"lit":false}}},"der":{"op":"=","izq":{"hecho":"openai_api_live"},"der":{"lit":true}}},"der":{"op":"=","izq":{"hecho":"evidencia_sustituta"},"der":{"lit":true}}},"der":{"op":"=","izq":{"hecho":"bypass_generador"},"der":{"lit":true}}},"der":{"op":"=","izq":{"hecho":"atestacion_requerida_disponible"},"der":{"lit":false}}},"pruebas":[{"casuistica":"NO_SE_CUMPLE","entrada":{"runtime_real_autorizado":true,"costo_cero_acreditado":true,"openai_api_live":false,"evidencia_sustituta":false,"bypass_generador":false,"atestacion_requerida_disponible":true},"esperado":false},{"casuistica":"SE_CUMPLE","entrada":{"runtime_real_autorizado":false,"costo_cero_acreditado":true,"openai_api_live":false,"evidencia_sustituta":false,"bypass_generador":false,"atestacion_requerida_disponible":true},"esperado":true},{"casuistica":"SE_CUMPLE","entrada":{"runtime_real_autorizado":true,"costo_cero_acreditado":false,"openai_api_live":false,"evidencia_sustituta":false,"bypass_generador":false,"atestacion_requerida_disponible":true},"esperado":true},{"casuistica":"SE_CUMPLE","entrada":{"runtime_real_autorizado":true,"costo_cero_acreditado":true,"openai_api_live":true,"evidencia_sustituta":false,"bypass_generador":false,"atestacion_requerida_disponible":true},"esperado":true},{"casuistica":"SE_CUMPLE","entrada":{"runtime_real_autorizado":true,"costo_cero_acreditado":true,"openai_api_live":false,"evidencia_sustituta":true,"bypass_generador":false,"atestacion_requerida_disponible":true},"esperado":true},{"casuistica":"SE_CUMPLE","entrada":{"runtime_real_autorizado":true,"costo_cero_acreditado":true,"openai_api_live":false,"evidencia_sustituta":false,"bypass_generador":true,"atestacion_requerida_disponible":true},"esperado":true},{"casuistica":"SE_CUMPLE","entrada":{"runtime_real_autorizado":true,"costo_cero_acreditado":true,"openai_api_live":false,"evidencia_sustituta":false,"bypass_generador":false,"atestacion_requerida_disponible":false},"esperado":true}]}'::jsonb; r jsonb; e jsonb; missing_rejected boolean:=false;
BEGIN
 r:=plataforma.nucleo_regla_proponer_v1(p,true);
 IF r->>'resultado' IS DISTINCT FROM 'CANDIDATA' THEN RAISE EXCEPTION 'ZERO_COST_PROPOSAL_FAILED %',r; END IF;
 IF EXISTS(SELECT 1 FROM plataforma.nucleo_reglas_efectivas_v1('GLOBAL') WHERE regla='ZERO_COST_ONLY')
 THEN RAISE EXCEPTION 'ZERO_COST_PREMATURE_PUBLICATION'; END IF;
 e:=plataforma.nucleo_regla_evaluar_v1('ZERO_COST_ONLY',false);
 IF e->>'decision' IS DISTINCT FROM 'BLOQUEADA' THEN RAISE EXCEPTION 'ZERO_COST_MISSING_JUDGE_NOT_BLOCKED %',e; END IF;
 BEGIN
   PERFORM plataforma.nucleo_eval_v1(p->'condicion',(p->'pruebas'->0->'entrada')-'costo_cero_acreditado');
 EXCEPTION WHEN others THEN missing_rejected:=SQLERRM LIKE 'NUCLEO_EVAL_HECHO_SIN_VALOR%'; END;
 IF NOT missing_rejected THEN RAISE EXCEPTION 'ZERO_COST_MISSING_FACT_NOT_REJECTED'; END IF;
 RAISE NOTICE 'ZERO_COST_PACKAGE_HASH %',e->>'hash_paquete';
 RAISE NOTICE 'ZERO_COST_PROPOSAL_PASS 7/7; missing fact rejected; pending actual judgment';
END $proposal$;
COMMIT;
