-- SALY ONB lote 3: seis NUEVA, 2 flags REAL, vectores incorporados.
-- Sin DDL, nuevos nodos, cambios config, catálogos, proveedores, BIN, bancos, juicio, publicación ni runtime.
BEGIN;
DO $pre$ DECLARE k text; BEGIN
 IF NOT EXISTS(SELECT 1 FROM saly.nucleo_nodos WHERE codigo='ONBOARDING' AND padre='EMPRESAS' AND nivel='MODULO') OR NOT EXISTS(SELECT 1 FROM saly.nucleo_familias WHERE codigo='ONBOARDING') THEN RAISE EXCEPTION 'ONB_L3_PRECONDITION'; END IF;
 FOREACH k IN ARRAY ARRAY['CARD_REGISTRATION_ENABLED','CARD_SKIP_ON_ERROR_ALLOWED'] LOOP
  IF NOT EXISTS(SELECT 1 FROM (SELECT value_type,value_status,config_value FROM saly.config_global WHERE scope='ONBOARDING' AND config_key=k AND valid_from<=now() ORDER BY valid_from DESC LIMIT 1) g WHERE value_type='BOOLEAN' AND value_status='REAL' AND config_value IN ('true','false')) THEN RAISE EXCEPTION 'ONB_L3_PARAM_INVALID %',k; END IF;
 END LOOP;
END $pre$;
INSERT INTO saly.nucleo_autoridades(codigo,tipo,descripcion) VALUES('ONB-20261130-L3','DECISION_DUENO','Conformidades docs.09,16,17,20,28,35,40; orden lote 3 30/11/2026 14:27 Lima');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_registro_bancario','boolean','ninguna','Se intenta aceptar o persistir datos bancarios del paso 5; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_registro_bancario','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_cuenta_declarada_colaborador','boolean','ninguna','Colaborador aporta o confirma banco, cuenta y CCI propios; declaración no acredita titularidad; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_cuenta_declarada_colaborador','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_banco_catalogo_vigente','boolean','ninguna','Banco seleccionado desde catálogo SALY vigente y habilitado para uso; no desde lista fija; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_banco_catalogo_vigente','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_cuenta_campos_validos','boolean','ninguna','Banco, cuenta y CCI completos, formato según catálogo por banco/tipo y coherencia del prefijo CCI; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_cuenta_campos_validos','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_cuenta_cci_texto','boolean','ninguna','Cuenta y CCI se conservan como texto sin perder ceros significativos; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_cuenta_cci_texto','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_persistencia_bancaria_protegida','boolean','ninguna','Registro específico de cuenta asociado a cliente, intento, transacción, método, resultado, instante, versión y evidencia; historial y datos protegidos, sin datos bancarios en logs; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_persistencia_bancaria_protegida','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_discrepancia_tratada','boolean','ninguna','Se intenta resolver una discrepancia o cambio de dato precargado; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_discrepancia_tratada','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_documento_incorrecto','boolean','ninguna','Documento seleccionado incorrecto; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_documento_incorrecto','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_avance_documento_incorrecto','boolean','ninguna','Se permite avanzar con documento incorrecto o se revela existencia/causa; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_avance_documento_incorrecto','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_identidad_discrepante','boolean','ninguna','Identidad personal discrepante respecto de RRHH; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_identidad_discrepante','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_identidad_resolucion_indebida','boolean','ninguna','Se resuelve identidad discrepante sin evidencia autorizada, se permite editar identidad libremente, se inventan datos o se sobrescribe información laboral; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_identidad_resolucion_indebida','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_contacto_modificado','boolean','ninguna','Se modificó celular o correo; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_contacto_modificado','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_contacto_revalidacion_omitida','boolean','ninguna','No se exige OTP del canal cambiado, se transfiere evidencia antigua o se invalida otro canal vigente/reinicia límite global; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_contacto_revalidacion_omitida','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_cuenta_modificada','boolean','ninguna','Se cambia cuenta bancaria; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_cuenta_modificada','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_cuenta_evidencia_transferida','boolean','ninguna','Se transfiere evidencia de titularidad previa, se omite 044 o se habilita cuenta discrepante; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_cuenta_evidencia_transferida','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_laboral_discrepante','boolean','ninguna','Dato laboral incorrecto; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_laboral_discrepante','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_laboral_modificacion_indebida','boolean','ninguna','No se deriva dato laboral incorrecto a RRHH o se permite edición por colaborador; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_laboral_modificacion_indebida','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_cambio_trazable','boolean','ninguna','Se conserva procedencia, evidencia e historial de cambios; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_cambio_trazable','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_decision_titularidad','boolean','ninguna','Se intenta aceptar cuenta, resolver titularidad o decidir elegibilidad de abono desde onboarding; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_decision_titularidad','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_formato_bancario_valido','boolean','ninguna','Formato vigente cuenta/CCI válido conforme catálogo; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_formato_bancario_valido','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_config_bancaria_valida','boolean','ninguna','Configuración de banco, capacidad de cruce, método y habilitación de uso vigentes y verificables; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_config_bancaria_valida','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_discrepancia_confirmada_no_resuelta','boolean','ninguna','Discrepancia confirmada actual o previa de misma cuenta sin resolución acreditada; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_discrepancia_confirmada_no_resuelta','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_titularidad_evidencia_valida','boolean','ninguna','Evidencia autorizada y vigente confirma titularidad de cuenta efectiva del colaborador; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_titularidad_evidencia_valida','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_cruce_no_habilitado','boolean','ninguna','Ausencia de capacidad de cruce acreditada por configuración; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_cruce_no_habilitado','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_fallo_tecnico_identificado','boolean','ninguna','Servicio habilitado no confirma titularidad por causa técnica identificada; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_fallo_tecnico_identificado','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_respuesta_ambigua','boolean','ninguna','Resultado desconocido o ambiguo pendiente de conciliación; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_respuesta_ambigua','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_cruce_ejecutado_si_aplica','boolean','ninguna','Cruce ejecutado con método autorizado si está habilitado; si no aplica, omisión conforme configuración; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_cruce_ejecutado_si_aplica','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_marca_titular_confirmado','boolean','ninguna','Se marca cuenta como titularidad confirmada; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_marca_titular_confirmado','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_avance_con_cuenta','boolean','ninguna','Se permite avanzar con esa cuenta; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_avance_con_cuenta','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_ruta_manual_habilitada','boolean','ninguna','Se concede elegibilidad para abono manual; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_ruta_manual_habilitada','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_manual_config_permite','boolean','ninguna','Ruta manual habilitada por configuración y demás controles aplicables; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_manual_config_permite','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_ruta_automatica_habilitada','boolean','ninguna','Se concede elegibilidad para ruta automática; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_ruta_automatica_habilitada','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_auto_cruce_incorporado','boolean','ninguna','Ruta automática incorpora comprobación autorizada antes del desembolso; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_auto_cruce_incorporado','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_autoriza_abono_automatico','boolean','ninguna','Se autoriza abono automático de cuenta efectiva; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_autoriza_abono_automatico','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_auto_config_permite','boolean','ninguna','Ruta automática habilitada por configuración y demás controles aplicables; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_auto_config_permite','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_decision_aplicabilidad_tarjeta','boolean','ninguna','Se decide plan/pantalla o apertura proveedor de registro tarjeta; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_decision_aplicabilidad_tarjeta','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_config_tarjeta_valida','boolean','ninguna','Configuración REAL, catálogo y evidencia vigente necesarios para resolver aplicabilidad; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_config_tarjeta_valida','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_excepcion_whitelist_vigente','boolean','ninguna','Excepción lista blanca activa, vigente, autorizada por MAKER de propia empresa o Soporte SALY en ámbito; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_excepcion_whitelist_vigente','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_banco_abono_excluido','boolean','ninguna','Banco de cuenta de abono inequívocamente excluido por catálogo vigente; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_banco_abono_excluido','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_omite_paso_tarjeta','boolean','ninguna','Se omite el paso de registro de tarjeta antes de mostrar pantalla; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_omite_paso_tarjeta','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_omision_silenciosa_auditada','boolean','ninguna','Omisión previa transparente sin mensaje ni exponer criterios, motivo codificado y auditoría; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_omision_silenciosa_auditada','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_abre_proveedor_tarjeta','boolean','ninguna','Se presenta pantalla de tarjeta o se abre componente proveedor; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_abre_proveedor_tarjeta','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_cambio_whitelist_solicitado','boolean','ninguna','Se registra, cambia vigencia o revoca excepción; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_cambio_whitelist_solicitado','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_whitelist_actor_autorizado','boolean','ninguna','MAKER de empresa propia o Soporte SALY en ámbito, autorización verificada e historial íntegro; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_whitelist_actor_autorizado','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_red_no_admitida_confirmada','boolean','ninguna','Red no admitida confirmada por catálogo proveedor/uso vigente; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_red_no_admitida_confirmada','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_red_no_admitida_tratada_mal','boolean','ninguna','Se trata red no admitida como éxito o no se informa error funcional ni permite continuar sin tarjeta; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_red_no_admitida_tratada_mal','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_red_sin_evidencia_asumida','boolean','ninguna','Se presume red admitida sin evidencia contractual o catálogo vigente; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_red_sin_evidencia_asumida','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_operacion_tokenizacion','boolean','ninguna','Se intenta capturar, procesar, persistir o usar referencia de tarjeta; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_operacion_tokenizacion','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_componente_proveedor_seguro','boolean','ninguna','Componente seguro autorizado por proveedor y contrato, destino permitido; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_componente_proveedor_seguro','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_pan_cvv_secreto_expuesto','boolean','ninguna','PAN/CVV o secretos se guardan en base de negocio/logs/analítica o se exponen indebidamente; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_pan_cvv_secreto_expuesto','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_token_confirmado_valido','boolean','ninguna','Resultado de tokenización confirmado y referencia permitida vigente; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_token_confirmado_valido','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_declara_token_valido','boolean','ninguna','Se declara token válido; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_declara_token_valido','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_tokenizacion_incierta','boolean','ninguna','Resultado incierto pendiente de reconciliación; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_tokenizacion_incierta','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_reconciliacion_token_segura','boolean','ninguna','Resultado incierto queda correlacionado para reconciliar, sin duplicar ni fingir éxito; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_reconciliacion_token_segura','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_habilita_operacion_requiere_token','boolean','ninguna','Se habilita operación que requiere token válido; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_habilita_operacion_requiere_token','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_tratamiento_error_tarjeta','boolean','ninguna','Se trata error, resultado incierto o imposibilidad de registrar tarjeta; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_tratamiento_error_tarjeta','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_error_tarjeta_catalogo_seguro','boolean','ninguna','Error confirmado mapeado por catálogo SALY; desconocido usa respuesta segura genérica sin inferir código; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_error_tarjeta_catalogo_seguro','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_guia_emisor_correcta','boolean','ninguna','Guía específica solo si emisor confiable y guía vigente aprobada para error; de otro modo selector/ayuda genérica, no banco abono como emisor; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_guia_emisor_correcta','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_reintento_tarjeta_solicitado','boolean','ninguna','Se intenta repetir tokenización; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_reintento_tarjeta_solicitado','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_reintento_tarjeta_autorizado','boolean','ninguna','Backend autoriza reintento correlacionado sin duplicidad y resultado previo reconciliado; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_reintento_tarjeta_autorizado','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_continuidad_sin_tarjeta','boolean','ninguna','Se acepta continuar onboarding sin tarjeta por imposibilidad/error; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_continuidad_sin_tarjeta','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_continuidad_autorizada_disponible','boolean','ninguna','Se ofrece continuidad sin tarjeta conforme política aplicable, sin omitir otros controles; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_continuidad_autorizada_disponible','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_omision_error_trazable','boolean','ninguna','Se registra causa/decisión de continuar separada de estado técnico de tokenización; mantiene conciliación; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_omision_error_trazable','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_resultado_incierto_borrado','boolean','ninguna','Se reemplaza resultado incierto por omitido o se registra falso éxito; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_resultado_incierto_borrado','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_error_red_no_admitida_confirmada','boolean','ninguna','Error de red no admitida confirmado según 045; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_error_red_no_admitida_confirmada','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_card_registration_config','boolean','ninguna','Valor booleano vigente de habilitación del registro tarjeta; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_card_registration_config','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l3_card_skip_config','boolean','ninguna','Valor booleano vigente de continuidad sin tarjeta ante error; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l3_card_skip_config','CURADO');
INSERT INTO saly.nucleo_parametros(scope,config_key,hecho,minimo,maximo,dueno) VALUES('ONBOARDING','CARD_REGISTRATION_ENABLED','onb_l3_card_registration_config',NULL,NULL,'PRODUCTO');
INSERT INTO saly.nucleo_parametros(scope,config_key,hecho,minimo,maximo,dueno) VALUES('ONBOARDING','CARD_SKIP_ON_ERROR_ALLOWED','onb_l3_card_skip_config',NULL,NULL,'PRODUCTO');
DO $onb$
DECLARE packs jsonb := $pack$[
  {
    "codigo": "SALY-ONB-027",
    "fuente": "09_Homologacion_Catalogo_Bancario; 28 §3; 20; 40",
    "paquete": {
      "tipo": "NUEVA",
      "codigo": "SALY-ONB-027",
      "clave": "onb_registro_cuenta_bancaria",
      "familia": "ONBOARDING",
      "naturaleza": "CONDUCTA",
      "clase": "BACKEND",
      "alcance": "ONBOARDING",
      "modo": "SOLO_AQUI",
      "dueno": "PRODUCTO",
      "titulo": "Origen y persistencia de cuenta bancaria",
      "descripcion": "Bloquear aceptación/persistencia de cuenta si no es declarada o confirmada por colaborador como propia, no consta banco habilitado en catálogo único, faltan campos o formato/coherencia vigentes, no se preservan ceros en cuenta/CCI como texto o falta persistencia protegida con historial y trazabilidad. La declaración y formato no acreditan titularidad; aplicar resultado y contingencias 044. No crear catálogo ni definir bancos.",
      "efecto": "BLOQUEAR",
      "autoridad": "ONB-20261130-L3",
      "impacto": "REVISAR",
      "origen": {
        "tipo": "CHAT",
        "ref": "09_Homologacion_Catalogo_Bancario; 28 §3; 20; 40; autorización lote 3 30/11/2026 14:27 Lima",
        "solicitante": "DUENO via Claude"
      },
      "condicion": {
        "op": "y",
        "izq": {
          "op": "=",
          "izq": {
            "hecho": "onb_l3_registro_bancario"
          },
          "der": {
            "lit": true
          }
        },
        "der": {
          "op": "o",
          "izq": {
            "op": "o",
            "izq": {
              "op": "o",
              "izq": {
                "op": "o",
                "izq": {
                  "op": "=",
                  "izq": {
                    "hecho": "onb_l3_cuenta_declarada_colaborador"
                  },
                  "der": {
                    "lit": false
                  }
                },
                "der": {
                  "op": "=",
                  "izq": {
                    "hecho": "onb_l3_banco_catalogo_vigente"
                  },
                  "der": {
                    "lit": false
                  }
                }
              },
              "der": {
                "op": "=",
                "izq": {
                  "hecho": "onb_l3_cuenta_campos_validos"
                },
                "der": {
                  "lit": false
                }
              }
            },
            "der": {
              "op": "=",
              "izq": {
                "hecho": "onb_l3_cuenta_cci_texto"
              },
              "der": {
                "lit": false
              }
            }
          },
          "der": {
            "op": "=",
            "izq": {
              "hecho": "onb_l3_persistencia_bancaria_protegida"
            },
            "der": {
              "lit": false
            }
          }
        }
      },
      "pruebas": [
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l3_registro_bancario": true,
            "onb_l3_cuenta_declarada_colaborador": true,
            "onb_l3_banco_catalogo_vigente": true,
            "onb_l3_cuenta_campos_validos": true,
            "onb_l3_cuenta_cci_texto": true,
            "onb_l3_persistencia_bancaria_protegida": true
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_registro_bancario": true,
            "onb_l3_cuenta_declarada_colaborador": false,
            "onb_l3_banco_catalogo_vigente": true,
            "onb_l3_cuenta_campos_validos": true,
            "onb_l3_cuenta_cci_texto": true,
            "onb_l3_persistencia_bancaria_protegida": true
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_registro_bancario": true,
            "onb_l3_cuenta_declarada_colaborador": true,
            "onb_l3_banco_catalogo_vigente": false,
            "onb_l3_cuenta_campos_validos": true,
            "onb_l3_cuenta_cci_texto": true,
            "onb_l3_persistencia_bancaria_protegida": true
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_registro_bancario": true,
            "onb_l3_cuenta_declarada_colaborador": true,
            "onb_l3_banco_catalogo_vigente": true,
            "onb_l3_cuenta_campos_validos": false,
            "onb_l3_cuenta_cci_texto": true,
            "onb_l3_persistencia_bancaria_protegida": true
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_registro_bancario": true,
            "onb_l3_cuenta_declarada_colaborador": true,
            "onb_l3_banco_catalogo_vigente": true,
            "onb_l3_cuenta_campos_validos": true,
            "onb_l3_cuenta_cci_texto": false,
            "onb_l3_persistencia_bancaria_protegida": true
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_registro_bancario": true,
            "onb_l3_cuenta_declarada_colaborador": true,
            "onb_l3_banco_catalogo_vigente": true,
            "onb_l3_cuenta_campos_validos": true,
            "onb_l3_cuenta_cci_texto": true,
            "onb_l3_persistencia_bancaria_protegida": false
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l3_registro_bancario": false,
            "onb_l3_cuenta_declarada_colaborador": true,
            "onb_l3_banco_catalogo_vigente": true,
            "onb_l3_cuenta_campos_validos": false,
            "onb_l3_cuenta_cci_texto": true,
            "onb_l3_persistencia_bancaria_protegida": true
          },
          "esperado": false
        }
      ]
    }
  },
  {
    "codigo": "SALY-ONB-028",
    "fuente": "28_Homologacion_Fuentes_Datos_y_Discrepancias §2; 40",
    "paquete": {
      "tipo": "NUEVA",
      "codigo": "SALY-ONB-028",
      "clave": "onb_resolucion_discrepancias",
      "familia": "ONBOARDING",
      "naturaleza": "CONDUCTA",
      "clase": "BACKEND",
      "alcance": "ONBOARDING",
      "modo": "SOLO_AQUI",
      "dueno": "PRODUCTO",
      "titulo": "Tratamiento de discrepancias y cambios de datos",
      "descripcion": "Resolver diferencias con fuente autorizada, no editar libremente identidad ni laboral. Documento incorrecto bloquea avance con respuesta genérica y corrección autorizada; contacto cambiado requiere OTP del canal afectado, conserva otro vigente y límites globales 041; cuenta cambiada reevalúa 044 sin transferir verificación; dato laboral incorrecto deriva a RRHH. Conservar procedencia, evidencia y trazabilidad. Complementa matriz de origen/edición 004 sin repetir su control previo.",
      "efecto": "BLOQUEAR",
      "autoridad": "ONB-20261130-L3",
      "impacto": "REVISAR",
      "origen": {
        "tipo": "CHAT",
        "ref": "28_Homologacion_Fuentes_Datos_y_Discrepancias §2; 40; autorización lote 3 30/11/2026 14:27 Lima",
        "solicitante": "DUENO via Claude"
      },
      "condicion": {
        "op": "y",
        "izq": {
          "op": "=",
          "izq": {
            "hecho": "onb_l3_discrepancia_tratada"
          },
          "der": {
            "lit": true
          }
        },
        "der": {
          "op": "o",
          "izq": {
            "op": "o",
            "izq": {
              "op": "o",
              "izq": {
                "op": "o",
                "izq": {
                  "op": "o",
                  "izq": {
                    "op": "=",
                    "izq": {
                      "hecho": "onb_l3_cambio_trazable"
                    },
                    "der": {
                      "lit": false
                    }
                  },
                  "der": {
                    "op": "y",
                    "izq": {
                      "op": "=",
                      "izq": {
                        "hecho": "onb_l3_documento_incorrecto"
                      },
                      "der": {
                        "lit": true
                      }
                    },
                    "der": {
                      "op": "=",
                      "izq": {
                        "hecho": "onb_l3_avance_documento_incorrecto"
                      },
                      "der": {
                        "lit": true
                      }
                    }
                  }
                },
                "der": {
                  "op": "y",
                  "izq": {
                    "op": "=",
                    "izq": {
                      "hecho": "onb_l3_identidad_discrepante"
                    },
                    "der": {
                      "lit": true
                    }
                  },
                  "der": {
                    "op": "=",
                    "izq": {
                      "hecho": "onb_l3_identidad_resolucion_indebida"
                    },
                    "der": {
                      "lit": true
                    }
                  }
                }
              },
              "der": {
                "op": "y",
                "izq": {
                  "op": "=",
                  "izq": {
                    "hecho": "onb_l3_contacto_modificado"
                  },
                  "der": {
                    "lit": true
                  }
                },
                "der": {
                  "op": "=",
                  "izq": {
                    "hecho": "onb_l3_contacto_revalidacion_omitida"
                  },
                  "der": {
                    "lit": true
                  }
                }
              }
            },
            "der": {
              "op": "y",
              "izq": {
                "op": "=",
                "izq": {
                  "hecho": "onb_l3_cuenta_modificada"
                },
                "der": {
                  "lit": true
                }
              },
              "der": {
                "op": "=",
                "izq": {
                  "hecho": "onb_l3_cuenta_evidencia_transferida"
                },
                "der": {
                  "lit": true
                }
              }
            }
          },
          "der": {
            "op": "y",
            "izq": {
              "op": "=",
              "izq": {
                "hecho": "onb_l3_laboral_discrepante"
              },
              "der": {
                "lit": true
              }
            },
            "der": {
              "op": "=",
              "izq": {
                "hecho": "onb_l3_laboral_modificacion_indebida"
              },
              "der": {
                "lit": true
              }
            }
          }
        }
      },
      "pruebas": [
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l3_discrepancia_tratada": true,
            "onb_l3_documento_incorrecto": false,
            "onb_l3_avance_documento_incorrecto": false,
            "onb_l3_identidad_discrepante": false,
            "onb_l3_identidad_resolucion_indebida": false,
            "onb_l3_contacto_modificado": false,
            "onb_l3_contacto_revalidacion_omitida": false,
            "onb_l3_cuenta_modificada": false,
            "onb_l3_cuenta_evidencia_transferida": false,
            "onb_l3_laboral_discrepante": false,
            "onb_l3_laboral_modificacion_indebida": false,
            "onb_l3_cambio_trazable": true
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_discrepancia_tratada": true,
            "onb_l3_documento_incorrecto": true,
            "onb_l3_avance_documento_incorrecto": true,
            "onb_l3_identidad_discrepante": false,
            "onb_l3_identidad_resolucion_indebida": false,
            "onb_l3_contacto_modificado": false,
            "onb_l3_contacto_revalidacion_omitida": false,
            "onb_l3_cuenta_modificada": false,
            "onb_l3_cuenta_evidencia_transferida": false,
            "onb_l3_laboral_discrepante": false,
            "onb_l3_laboral_modificacion_indebida": false,
            "onb_l3_cambio_trazable": true
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l3_discrepancia_tratada": true,
            "onb_l3_documento_incorrecto": true,
            "onb_l3_avance_documento_incorrecto": false,
            "onb_l3_identidad_discrepante": false,
            "onb_l3_identidad_resolucion_indebida": false,
            "onb_l3_contacto_modificado": false,
            "onb_l3_contacto_revalidacion_omitida": false,
            "onb_l3_cuenta_modificada": false,
            "onb_l3_cuenta_evidencia_transferida": false,
            "onb_l3_laboral_discrepante": false,
            "onb_l3_laboral_modificacion_indebida": false,
            "onb_l3_cambio_trazable": true
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_discrepancia_tratada": true,
            "onb_l3_documento_incorrecto": false,
            "onb_l3_avance_documento_incorrecto": false,
            "onb_l3_identidad_discrepante": true,
            "onb_l3_identidad_resolucion_indebida": true,
            "onb_l3_contacto_modificado": false,
            "onb_l3_contacto_revalidacion_omitida": false,
            "onb_l3_cuenta_modificada": false,
            "onb_l3_cuenta_evidencia_transferida": false,
            "onb_l3_laboral_discrepante": false,
            "onb_l3_laboral_modificacion_indebida": false,
            "onb_l3_cambio_trazable": true
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l3_discrepancia_tratada": true,
            "onb_l3_documento_incorrecto": false,
            "onb_l3_avance_documento_incorrecto": false,
            "onb_l3_identidad_discrepante": true,
            "onb_l3_identidad_resolucion_indebida": false,
            "onb_l3_contacto_modificado": false,
            "onb_l3_contacto_revalidacion_omitida": false,
            "onb_l3_cuenta_modificada": false,
            "onb_l3_cuenta_evidencia_transferida": false,
            "onb_l3_laboral_discrepante": false,
            "onb_l3_laboral_modificacion_indebida": false,
            "onb_l3_cambio_trazable": true
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_discrepancia_tratada": true,
            "onb_l3_documento_incorrecto": false,
            "onb_l3_avance_documento_incorrecto": false,
            "onb_l3_identidad_discrepante": false,
            "onb_l3_identidad_resolucion_indebida": false,
            "onb_l3_contacto_modificado": true,
            "onb_l3_contacto_revalidacion_omitida": true,
            "onb_l3_cuenta_modificada": false,
            "onb_l3_cuenta_evidencia_transferida": false,
            "onb_l3_laboral_discrepante": false,
            "onb_l3_laboral_modificacion_indebida": false,
            "onb_l3_cambio_trazable": true
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l3_discrepancia_tratada": true,
            "onb_l3_documento_incorrecto": false,
            "onb_l3_avance_documento_incorrecto": false,
            "onb_l3_identidad_discrepante": false,
            "onb_l3_identidad_resolucion_indebida": false,
            "onb_l3_contacto_modificado": true,
            "onb_l3_contacto_revalidacion_omitida": false,
            "onb_l3_cuenta_modificada": false,
            "onb_l3_cuenta_evidencia_transferida": false,
            "onb_l3_laboral_discrepante": false,
            "onb_l3_laboral_modificacion_indebida": false,
            "onb_l3_cambio_trazable": true
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_discrepancia_tratada": true,
            "onb_l3_documento_incorrecto": false,
            "onb_l3_avance_documento_incorrecto": false,
            "onb_l3_identidad_discrepante": false,
            "onb_l3_identidad_resolucion_indebida": false,
            "onb_l3_contacto_modificado": false,
            "onb_l3_contacto_revalidacion_omitida": false,
            "onb_l3_cuenta_modificada": true,
            "onb_l3_cuenta_evidencia_transferida": true,
            "onb_l3_laboral_discrepante": false,
            "onb_l3_laboral_modificacion_indebida": false,
            "onb_l3_cambio_trazable": true
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l3_discrepancia_tratada": true,
            "onb_l3_documento_incorrecto": false,
            "onb_l3_avance_documento_incorrecto": false,
            "onb_l3_identidad_discrepante": false,
            "onb_l3_identidad_resolucion_indebida": false,
            "onb_l3_contacto_modificado": false,
            "onb_l3_contacto_revalidacion_omitida": false,
            "onb_l3_cuenta_modificada": true,
            "onb_l3_cuenta_evidencia_transferida": false,
            "onb_l3_laboral_discrepante": false,
            "onb_l3_laboral_modificacion_indebida": false,
            "onb_l3_cambio_trazable": true
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_discrepancia_tratada": true,
            "onb_l3_documento_incorrecto": false,
            "onb_l3_avance_documento_incorrecto": false,
            "onb_l3_identidad_discrepante": false,
            "onb_l3_identidad_resolucion_indebida": false,
            "onb_l3_contacto_modificado": false,
            "onb_l3_contacto_revalidacion_omitida": false,
            "onb_l3_cuenta_modificada": false,
            "onb_l3_cuenta_evidencia_transferida": false,
            "onb_l3_laboral_discrepante": true,
            "onb_l3_laboral_modificacion_indebida": true,
            "onb_l3_cambio_trazable": true
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l3_discrepancia_tratada": true,
            "onb_l3_documento_incorrecto": false,
            "onb_l3_avance_documento_incorrecto": false,
            "onb_l3_identidad_discrepante": false,
            "onb_l3_identidad_resolucion_indebida": false,
            "onb_l3_contacto_modificado": false,
            "onb_l3_contacto_revalidacion_omitida": false,
            "onb_l3_cuenta_modificada": false,
            "onb_l3_cuenta_evidencia_transferida": false,
            "onb_l3_laboral_discrepante": true,
            "onb_l3_laboral_modificacion_indebida": false,
            "onb_l3_cambio_trazable": true
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_discrepancia_tratada": true,
            "onb_l3_documento_incorrecto": false,
            "onb_l3_avance_documento_incorrecto": false,
            "onb_l3_identidad_discrepante": false,
            "onb_l3_identidad_resolucion_indebida": false,
            "onb_l3_contacto_modificado": false,
            "onb_l3_contacto_revalidacion_omitida": false,
            "onb_l3_cuenta_modificada": false,
            "onb_l3_cuenta_evidencia_transferida": false,
            "onb_l3_laboral_discrepante": false,
            "onb_l3_laboral_modificacion_indebida": false,
            "onb_l3_cambio_trazable": false
          },
          "esperado": true
        }
      ]
    }
  },
  {
    "codigo": "SALY-ONB-044",
    "fuente": "09; 20_Homologacion_Titularidad_Bancaria, conformidad final; 28; 40",
    "paquete": {
      "tipo": "NUEVA",
      "codigo": "SALY-ONB-044",
      "clave": "onb_titularidad_bancaria",
      "familia": "ONBOARDING",
      "naturaleza": "CONDUCTA",
      "clase": "BACKEND",
      "alcance": "ONBOARDING",
      "modo": "SOLO_AQUI",
      "dueno": "PRODUCTO",
      "titulo": "Titularidad, discrepancia y rutas de abono",
      "descripcion": "Consultar capacidad y método vigente por banco/proveedor. Bloquear aceptación con formato/config inválidos; no marcar titularidad sin evidencia vigente de esa cuenta. Discrepancia confirmada no resuelta bloquea avance y rutas manual/automática, incluso después de fallo técnico. Ausencia de cruce por configuración o causa técnica identificada con campos válidos permite registro no verificado y manual si autorizado; ruta automática solo con titularidad confirmada o cruce incorporado autorizado, abono solo tras confirmación efectiva. Resultado ambiguo no se presume técnico; conciliar antes de avanzar o habilitar ruta. Sin modificar Tesorería ni afirmar disponibilidad de proveedores.",
      "efecto": "BLOQUEAR",
      "autoridad": "ONB-20261130-L3",
      "impacto": "REVISAR",
      "origen": {
        "tipo": "CHAT",
        "ref": "09; 20_Homologacion_Titularidad_Bancaria, conformidad final; 28; 40; autorización lote 3 30/11/2026 14:27 Lima",
        "solicitante": "DUENO via Claude"
      },
      "condicion": {
        "op": "y",
        "izq": {
          "op": "=",
          "izq": {
            "hecho": "onb_l3_decision_titularidad"
          },
          "der": {
            "lit": true
          }
        },
        "der": {
          "op": "o",
          "izq": {
            "op": "o",
            "izq": {
              "op": "o",
              "izq": {
                "op": "o",
                "izq": {
                  "op": "o",
                  "izq": {
                    "op": "o",
                    "izq": {
                      "op": "o",
                      "izq": {
                        "op": "o",
                        "izq": {
                          "op": "o",
                          "izq": {
                            "op": "o",
                            "izq": {
                              "op": "=",
                              "izq": {
                                "hecho": "onb_l3_formato_bancario_valido"
                              },
                              "der": {
                                "lit": false
                              }
                            },
                            "der": {
                              "op": "=",
                              "izq": {
                                "hecho": "onb_l3_config_bancaria_valida"
                              },
                              "der": {
                                "lit": false
                              }
                            }
                          },
                          "der": {
                            "op": "=",
                            "izq": {
                              "hecho": "onb_l3_cruce_ejecutado_si_aplica"
                            },
                            "der": {
                              "lit": false
                            }
                          }
                        },
                        "der": {
                          "op": "y",
                          "izq": {
                            "op": "=",
                            "izq": {
                              "hecho": "onb_l3_discrepancia_confirmada_no_resuelta"
                            },
                            "der": {
                              "lit": true
                            }
                          },
                          "der": {
                            "op": "o",
                            "izq": {
                              "op": "o",
                              "izq": {
                                "op": "o",
                                "izq": {
                                  "op": "o",
                                  "izq": {
                                    "op": "=",
                                    "izq": {
                                      "hecho": "onb_l3_marca_titular_confirmado"
                                    },
                                    "der": {
                                      "lit": true
                                    }
                                  },
                                  "der": {
                                    "op": "=",
                                    "izq": {
                                      "hecho": "onb_l3_avance_con_cuenta"
                                    },
                                    "der": {
                                      "lit": true
                                    }
                                  }
                                },
                                "der": {
                                  "op": "=",
                                  "izq": {
                                    "hecho": "onb_l3_ruta_manual_habilitada"
                                  },
                                  "der": {
                                    "lit": true
                                  }
                                }
                              },
                              "der": {
                                "op": "=",
                                "izq": {
                                  "hecho": "onb_l3_ruta_automatica_habilitada"
                                },
                                "der": {
                                  "lit": true
                                }
                              }
                            },
                            "der": {
                              "op": "=",
                              "izq": {
                                "hecho": "onb_l3_autoriza_abono_automatico"
                              },
                              "der": {
                                "lit": true
                              }
                            }
                          }
                        }
                      },
                      "der": {
                        "op": "y",
                        "izq": {
                          "op": "=",
                          "izq": {
                            "hecho": "onb_l3_marca_titular_confirmado"
                          },
                          "der": {
                            "lit": true
                          }
                        },
                        "der": {
                          "op": "=",
                          "izq": {
                            "hecho": "onb_l3_titularidad_evidencia_valida"
                          },
                          "der": {
                            "lit": false
                          }
                        }
                      }
                    },
                    "der": {
                      "op": "y",
                      "izq": {
                        "op": "y",
                        "izq": {
                          "op": "y",
                          "izq": {
                            "op": "=",
                            "izq": {
                              "hecho": "onb_l3_titularidad_evidencia_valida"
                            },
                            "der": {
                              "lit": false
                            }
                          },
                          "der": {
                            "op": "=",
                            "izq": {
                              "hecho": "onb_l3_cruce_no_habilitado"
                            },
                            "der": {
                              "lit": false
                            }
                          }
                        },
                        "der": {
                          "op": "=",
                          "izq": {
                            "hecho": "onb_l3_fallo_tecnico_identificado"
                          },
                          "der": {
                            "lit": false
                          }
                        }
                      },
                      "der": {
                        "op": "o",
                        "izq": {
                          "op": "o",
                          "izq": {
                            "op": "o",
                            "izq": {
                              "op": "=",
                              "izq": {
                                "hecho": "onb_l3_avance_con_cuenta"
                              },
                              "der": {
                                "lit": true
                              }
                            },
                            "der": {
                              "op": "=",
                              "izq": {
                                "hecho": "onb_l3_ruta_manual_habilitada"
                              },
                              "der": {
                                "lit": true
                              }
                            }
                          },
                          "der": {
                            "op": "=",
                            "izq": {
                              "hecho": "onb_l3_ruta_automatica_habilitada"
                            },
                            "der": {
                              "lit": true
                            }
                          }
                        },
                        "der": {
                          "op": "=",
                          "izq": {
                            "hecho": "onb_l3_autoriza_abono_automatico"
                          },
                          "der": {
                            "lit": true
                          }
                        }
                      }
                    }
                  },
                  "der": {
                    "op": "y",
                    "izq": {
                      "op": "=",
                      "izq": {
                        "hecho": "onb_l3_respuesta_ambigua"
                      },
                      "der": {
                        "lit": true
                      }
                    },
                    "der": {
                      "op": "o",
                      "izq": {
                        "op": "o",
                        "izq": {
                          "op": "o",
                          "izq": {
                            "op": "o",
                            "izq": {
                              "op": "=",
                              "izq": {
                                "hecho": "onb_l3_marca_titular_confirmado"
                              },
                              "der": {
                                "lit": true
                              }
                            },
                            "der": {
                              "op": "=",
                              "izq": {
                                "hecho": "onb_l3_avance_con_cuenta"
                              },
                              "der": {
                                "lit": true
                              }
                            }
                          },
                          "der": {
                            "op": "=",
                            "izq": {
                              "hecho": "onb_l3_ruta_manual_habilitada"
                            },
                            "der": {
                              "lit": true
                            }
                          }
                        },
                        "der": {
                          "op": "=",
                          "izq": {
                            "hecho": "onb_l3_ruta_automatica_habilitada"
                          },
                          "der": {
                            "lit": true
                          }
                        }
                      },
                      "der": {
                        "op": "=",
                        "izq": {
                          "hecho": "onb_l3_autoriza_abono_automatico"
                        },
                        "der": {
                          "lit": true
                        }
                      }
                    }
                  }
                },
                "der": {
                  "op": "y",
                  "izq": {
                    "op": "=",
                    "izq": {
                      "hecho": "onb_l3_ruta_manual_habilitada"
                    },
                    "der": {
                      "lit": true
                    }
                  },
                  "der": {
                    "op": "=",
                    "izq": {
                      "hecho": "onb_l3_manual_config_permite"
                    },
                    "der": {
                      "lit": false
                    }
                  }
                }
              },
              "der": {
                "op": "y",
                "izq": {
                  "op": "o",
                  "izq": {
                    "op": "=",
                    "izq": {
                      "hecho": "onb_l3_ruta_automatica_habilitada"
                    },
                    "der": {
                      "lit": true
                    }
                  },
                  "der": {
                    "op": "=",
                    "izq": {
                      "hecho": "onb_l3_autoriza_abono_automatico"
                    },
                    "der": {
                      "lit": true
                    }
                  }
                },
                "der": {
                  "op": "=",
                  "izq": {
                    "hecho": "onb_l3_auto_config_permite"
                  },
                  "der": {
                    "lit": false
                  }
                }
              }
            },
            "der": {
              "op": "y",
              "izq": {
                "op": "y",
                "izq": {
                  "op": "=",
                  "izq": {
                    "hecho": "onb_l3_ruta_automatica_habilitada"
                  },
                  "der": {
                    "lit": true
                  }
                },
                "der": {
                  "op": "=",
                  "izq": {
                    "hecho": "onb_l3_titularidad_evidencia_valida"
                  },
                  "der": {
                    "lit": false
                  }
                }
              },
              "der": {
                "op": "=",
                "izq": {
                  "hecho": "onb_l3_auto_cruce_incorporado"
                },
                "der": {
                  "lit": false
                }
              }
            }
          },
          "der": {
            "op": "y",
            "izq": {
              "op": "=",
              "izq": {
                "hecho": "onb_l3_autoriza_abono_automatico"
              },
              "der": {
                "lit": true
              }
            },
            "der": {
              "op": "=",
              "izq": {
                "hecho": "onb_l3_titularidad_evidencia_valida"
              },
              "der": {
                "lit": false
              }
            }
          }
        }
      },
      "pruebas": [
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l3_decision_titularidad": true,
            "onb_l3_formato_bancario_valido": true,
            "onb_l3_config_bancaria_valida": true,
            "onb_l3_discrepancia_confirmada_no_resuelta": false,
            "onb_l3_titularidad_evidencia_valida": false,
            "onb_l3_cruce_no_habilitado": true,
            "onb_l3_fallo_tecnico_identificado": false,
            "onb_l3_respuesta_ambigua": false,
            "onb_l3_cruce_ejecutado_si_aplica": true,
            "onb_l3_marca_titular_confirmado": false,
            "onb_l3_avance_con_cuenta": true,
            "onb_l3_ruta_manual_habilitada": true,
            "onb_l3_manual_config_permite": true,
            "onb_l3_ruta_automatica_habilitada": false,
            "onb_l3_auto_cruce_incorporado": false,
            "onb_l3_autoriza_abono_automatico": false,
            "onb_l3_auto_config_permite": true
          },
          "esperado": false
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l3_decision_titularidad": true,
            "onb_l3_formato_bancario_valido": true,
            "onb_l3_config_bancaria_valida": true,
            "onb_l3_discrepancia_confirmada_no_resuelta": false,
            "onb_l3_titularidad_evidencia_valida": false,
            "onb_l3_cruce_no_habilitado": false,
            "onb_l3_fallo_tecnico_identificado": true,
            "onb_l3_respuesta_ambigua": false,
            "onb_l3_cruce_ejecutado_si_aplica": true,
            "onb_l3_marca_titular_confirmado": false,
            "onb_l3_avance_con_cuenta": true,
            "onb_l3_ruta_manual_habilitada": true,
            "onb_l3_manual_config_permite": true,
            "onb_l3_ruta_automatica_habilitada": false,
            "onb_l3_auto_cruce_incorporado": false,
            "onb_l3_autoriza_abono_automatico": false,
            "onb_l3_auto_config_permite": true
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_decision_titularidad": true,
            "onb_l3_formato_bancario_valido": true,
            "onb_l3_config_bancaria_valida": true,
            "onb_l3_discrepancia_confirmada_no_resuelta": true,
            "onb_l3_titularidad_evidencia_valida": false,
            "onb_l3_cruce_no_habilitado": true,
            "onb_l3_fallo_tecnico_identificado": false,
            "onb_l3_respuesta_ambigua": false,
            "onb_l3_cruce_ejecutado_si_aplica": true,
            "onb_l3_marca_titular_confirmado": false,
            "onb_l3_avance_con_cuenta": true,
            "onb_l3_ruta_manual_habilitada": true,
            "onb_l3_manual_config_permite": true,
            "onb_l3_ruta_automatica_habilitada": false,
            "onb_l3_auto_cruce_incorporado": false,
            "onb_l3_autoriza_abono_automatico": false,
            "onb_l3_auto_config_permite": true
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_decision_titularidad": true,
            "onb_l3_formato_bancario_valido": true,
            "onb_l3_config_bancaria_valida": true,
            "onb_l3_discrepancia_confirmada_no_resuelta": true,
            "onb_l3_titularidad_evidencia_valida": false,
            "onb_l3_cruce_no_habilitado": false,
            "onb_l3_fallo_tecnico_identificado": true,
            "onb_l3_respuesta_ambigua": false,
            "onb_l3_cruce_ejecutado_si_aplica": true,
            "onb_l3_marca_titular_confirmado": false,
            "onb_l3_avance_con_cuenta": true,
            "onb_l3_ruta_manual_habilitada": true,
            "onb_l3_manual_config_permite": true,
            "onb_l3_ruta_automatica_habilitada": false,
            "onb_l3_auto_cruce_incorporado": false,
            "onb_l3_autoriza_abono_automatico": false,
            "onb_l3_auto_config_permite": true
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_decision_titularidad": true,
            "onb_l3_formato_bancario_valido": false,
            "onb_l3_config_bancaria_valida": true,
            "onb_l3_discrepancia_confirmada_no_resuelta": false,
            "onb_l3_titularidad_evidencia_valida": false,
            "onb_l3_cruce_no_habilitado": true,
            "onb_l3_fallo_tecnico_identificado": false,
            "onb_l3_respuesta_ambigua": false,
            "onb_l3_cruce_ejecutado_si_aplica": true,
            "onb_l3_marca_titular_confirmado": false,
            "onb_l3_avance_con_cuenta": true,
            "onb_l3_ruta_manual_habilitada": true,
            "onb_l3_manual_config_permite": true,
            "onb_l3_ruta_automatica_habilitada": false,
            "onb_l3_auto_cruce_incorporado": false,
            "onb_l3_autoriza_abono_automatico": false,
            "onb_l3_auto_config_permite": true
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_decision_titularidad": true,
            "onb_l3_formato_bancario_valido": true,
            "onb_l3_config_bancaria_valida": false,
            "onb_l3_discrepancia_confirmada_no_resuelta": false,
            "onb_l3_titularidad_evidencia_valida": false,
            "onb_l3_cruce_no_habilitado": true,
            "onb_l3_fallo_tecnico_identificado": false,
            "onb_l3_respuesta_ambigua": false,
            "onb_l3_cruce_ejecutado_si_aplica": true,
            "onb_l3_marca_titular_confirmado": false,
            "onb_l3_avance_con_cuenta": true,
            "onb_l3_ruta_manual_habilitada": true,
            "onb_l3_manual_config_permite": true,
            "onb_l3_ruta_automatica_habilitada": false,
            "onb_l3_auto_cruce_incorporado": false,
            "onb_l3_autoriza_abono_automatico": false,
            "onb_l3_auto_config_permite": true
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_decision_titularidad": true,
            "onb_l3_formato_bancario_valido": true,
            "onb_l3_config_bancaria_valida": true,
            "onb_l3_discrepancia_confirmada_no_resuelta": false,
            "onb_l3_titularidad_evidencia_valida": false,
            "onb_l3_cruce_no_habilitado": true,
            "onb_l3_fallo_tecnico_identificado": false,
            "onb_l3_respuesta_ambigua": false,
            "onb_l3_cruce_ejecutado_si_aplica": true,
            "onb_l3_marca_titular_confirmado": true,
            "onb_l3_avance_con_cuenta": true,
            "onb_l3_ruta_manual_habilitada": true,
            "onb_l3_manual_config_permite": true,
            "onb_l3_ruta_automatica_habilitada": false,
            "onb_l3_auto_cruce_incorporado": false,
            "onb_l3_autoriza_abono_automatico": false,
            "onb_l3_auto_config_permite": true
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_decision_titularidad": true,
            "onb_l3_formato_bancario_valido": true,
            "onb_l3_config_bancaria_valida": true,
            "onb_l3_discrepancia_confirmada_no_resuelta": false,
            "onb_l3_titularidad_evidencia_valida": false,
            "onb_l3_cruce_no_habilitado": true,
            "onb_l3_fallo_tecnico_identificado": false,
            "onb_l3_respuesta_ambigua": true,
            "onb_l3_cruce_ejecutado_si_aplica": true,
            "onb_l3_marca_titular_confirmado": false,
            "onb_l3_avance_con_cuenta": true,
            "onb_l3_ruta_manual_habilitada": true,
            "onb_l3_manual_config_permite": true,
            "onb_l3_ruta_automatica_habilitada": false,
            "onb_l3_auto_cruce_incorporado": false,
            "onb_l3_autoriza_abono_automatico": false,
            "onb_l3_auto_config_permite": true
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_decision_titularidad": true,
            "onb_l3_formato_bancario_valido": true,
            "onb_l3_config_bancaria_valida": true,
            "onb_l3_discrepancia_confirmada_no_resuelta": false,
            "onb_l3_titularidad_evidencia_valida": false,
            "onb_l3_cruce_no_habilitado": true,
            "onb_l3_fallo_tecnico_identificado": false,
            "onb_l3_respuesta_ambigua": false,
            "onb_l3_cruce_ejecutado_si_aplica": true,
            "onb_l3_marca_titular_confirmado": false,
            "onb_l3_avance_con_cuenta": true,
            "onb_l3_ruta_manual_habilitada": true,
            "onb_l3_manual_config_permite": false,
            "onb_l3_ruta_automatica_habilitada": false,
            "onb_l3_auto_cruce_incorporado": false,
            "onb_l3_autoriza_abono_automatico": false,
            "onb_l3_auto_config_permite": true
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_decision_titularidad": true,
            "onb_l3_formato_bancario_valido": true,
            "onb_l3_config_bancaria_valida": true,
            "onb_l3_discrepancia_confirmada_no_resuelta": false,
            "onb_l3_titularidad_evidencia_valida": false,
            "onb_l3_cruce_no_habilitado": true,
            "onb_l3_fallo_tecnico_identificado": false,
            "onb_l3_respuesta_ambigua": false,
            "onb_l3_cruce_ejecutado_si_aplica": true,
            "onb_l3_marca_titular_confirmado": false,
            "onb_l3_avance_con_cuenta": true,
            "onb_l3_ruta_manual_habilitada": true,
            "onb_l3_manual_config_permite": true,
            "onb_l3_ruta_automatica_habilitada": true,
            "onb_l3_auto_cruce_incorporado": false,
            "onb_l3_autoriza_abono_automatico": false,
            "onb_l3_auto_config_permite": true
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l3_decision_titularidad": true,
            "onb_l3_formato_bancario_valido": true,
            "onb_l3_config_bancaria_valida": true,
            "onb_l3_discrepancia_confirmada_no_resuelta": false,
            "onb_l3_titularidad_evidencia_valida": false,
            "onb_l3_cruce_no_habilitado": true,
            "onb_l3_fallo_tecnico_identificado": false,
            "onb_l3_respuesta_ambigua": false,
            "onb_l3_cruce_ejecutado_si_aplica": true,
            "onb_l3_marca_titular_confirmado": false,
            "onb_l3_avance_con_cuenta": true,
            "onb_l3_ruta_manual_habilitada": true,
            "onb_l3_manual_config_permite": true,
            "onb_l3_ruta_automatica_habilitada": true,
            "onb_l3_auto_cruce_incorporado": true,
            "onb_l3_autoriza_abono_automatico": false,
            "onb_l3_auto_config_permite": true
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_decision_titularidad": true,
            "onb_l3_formato_bancario_valido": true,
            "onb_l3_config_bancaria_valida": true,
            "onb_l3_discrepancia_confirmada_no_resuelta": false,
            "onb_l3_titularidad_evidencia_valida": false,
            "onb_l3_cruce_no_habilitado": true,
            "onb_l3_fallo_tecnico_identificado": false,
            "onb_l3_respuesta_ambigua": false,
            "onb_l3_cruce_ejecutado_si_aplica": true,
            "onb_l3_marca_titular_confirmado": false,
            "onb_l3_avance_con_cuenta": true,
            "onb_l3_ruta_manual_habilitada": true,
            "onb_l3_manual_config_permite": true,
            "onb_l3_ruta_automatica_habilitada": true,
            "onb_l3_auto_cruce_incorporado": true,
            "onb_l3_autoriza_abono_automatico": true,
            "onb_l3_auto_config_permite": true
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l3_decision_titularidad": true,
            "onb_l3_formato_bancario_valido": true,
            "onb_l3_config_bancaria_valida": true,
            "onb_l3_discrepancia_confirmada_no_resuelta": false,
            "onb_l3_titularidad_evidencia_valida": true,
            "onb_l3_cruce_no_habilitado": false,
            "onb_l3_fallo_tecnico_identificado": false,
            "onb_l3_respuesta_ambigua": false,
            "onb_l3_cruce_ejecutado_si_aplica": true,
            "onb_l3_marca_titular_confirmado": true,
            "onb_l3_avance_con_cuenta": true,
            "onb_l3_ruta_manual_habilitada": true,
            "onb_l3_manual_config_permite": true,
            "onb_l3_ruta_automatica_habilitada": true,
            "onb_l3_auto_cruce_incorporado": false,
            "onb_l3_autoriza_abono_automatico": true,
            "onb_l3_auto_config_permite": true
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_decision_titularidad": true,
            "onb_l3_formato_bancario_valido": true,
            "onb_l3_config_bancaria_valida": true,
            "onb_l3_discrepancia_confirmada_no_resuelta": false,
            "onb_l3_titularidad_evidencia_valida": false,
            "onb_l3_cruce_no_habilitado": false,
            "onb_l3_fallo_tecnico_identificado": false,
            "onb_l3_respuesta_ambigua": false,
            "onb_l3_cruce_ejecutado_si_aplica": true,
            "onb_l3_marca_titular_confirmado": false,
            "onb_l3_avance_con_cuenta": true,
            "onb_l3_ruta_manual_habilitada": true,
            "onb_l3_manual_config_permite": true,
            "onb_l3_ruta_automatica_habilitada": false,
            "onb_l3_auto_cruce_incorporado": false,
            "onb_l3_autoriza_abono_automatico": false,
            "onb_l3_auto_config_permite": true
          },
          "esperado": true
        }
      ]
    }
  },
  {
    "codigo": "SALY-ONB-045",
    "fuente": "16 §2; 17 §5,7,8; 35; 40",
    "paquete": {
      "tipo": "NUEVA",
      "codigo": "SALY-ONB-045",
      "clave": "onb_aplicabilidad_tarjeta",
      "familia": "ONBOARDING",
      "naturaleza": "CONDUCTA",
      "clase": "BACKEND",
      "alcance": "ONBOARDING",
      "modo": "SOLO_AQUI",
      "dueno": "PRODUCTO",
      "titulo": "Aplicabilidad y excepciones de registro de tarjeta",
      "descripcion": "Backend evalúa flag vigente y excepciones de lista blanca o banco de abono antes de pantalla/proveedor. Si deshabilitado o excepción autorizada vigente, omitir silenciosamente y auditar; si falta configuración no inferir excepción ni abrir proveedor. MAKER de propia empresa y Soporte SALY en su ámbito autorizan cambios de whitelist con historial, sin exigir CHECKER. Catálogo de redes por proveedor/uso, red no admitida confirmada informa error y permite continuidad sin tarjeta; no presumir redes ni emisor. No exime otros controles.",
      "efecto": "BLOQUEAR",
      "autoridad": "ONB-20261130-L3",
      "impacto": "REVISAR",
      "origen": {
        "tipo": "CHAT",
        "ref": "16 §2; 17 §5,7,8; 35; 40; autorización lote 3 30/11/2026 14:27 Lima",
        "solicitante": "DUENO via Claude"
      },
      "condicion": {
        "op": "o",
        "izq": {
          "op": "o",
          "izq": {
            "op": "o",
            "izq": {
              "op": "y",
              "izq": {
                "op": "=",
                "izq": {
                  "hecho": "onb_l3_decision_aplicabilidad_tarjeta"
                },
                "der": {
                  "lit": true
                }
              },
              "der": {
                "op": "o",
                "izq": {
                  "op": "o",
                  "izq": {
                    "op": "=",
                    "izq": {
                      "hecho": "onb_l3_config_tarjeta_valida"
                    },
                    "der": {
                      "lit": false
                    }
                  },
                  "der": {
                    "op": "y",
                    "izq": {
                      "op": "o",
                      "izq": {
                        "op": "o",
                        "izq": {
                          "op": "=",
                          "izq": {
                            "param": "ONBOARDING.CARD_REGISTRATION_ENABLED"
                          },
                          "der": {
                            "lit": "false"
                          }
                        },
                        "der": {
                          "op": "=",
                          "izq": {
                            "hecho": "onb_l3_excepcion_whitelist_vigente"
                          },
                          "der": {
                            "lit": true
                          }
                        }
                      },
                      "der": {
                        "op": "=",
                        "izq": {
                          "hecho": "onb_l3_banco_abono_excluido"
                        },
                        "der": {
                          "lit": true
                        }
                      }
                    },
                    "der": {
                      "op": "o",
                      "izq": {
                        "op": "o",
                        "izq": {
                          "op": "=",
                          "izq": {
                            "hecho": "onb_l3_omite_paso_tarjeta"
                          },
                          "der": {
                            "lit": false
                          }
                        },
                        "der": {
                          "op": "=",
                          "izq": {
                            "hecho": "onb_l3_omision_silenciosa_auditada"
                          },
                          "der": {
                            "lit": false
                          }
                        }
                      },
                      "der": {
                        "op": "=",
                        "izq": {
                          "hecho": "onb_l3_abre_proveedor_tarjeta"
                        },
                        "der": {
                          "lit": true
                        }
                      }
                    }
                  }
                },
                "der": {
                  "op": "y",
                  "izq": {
                    "op": "y",
                    "izq": {
                      "op": "y",
                      "izq": {
                        "op": "=",
                        "izq": {
                          "param": "ONBOARDING.CARD_REGISTRATION_ENABLED"
                        },
                        "der": {
                          "lit": "true"
                        }
                      },
                      "der": {
                        "op": "=",
                        "izq": {
                          "hecho": "onb_l3_excepcion_whitelist_vigente"
                        },
                        "der": {
                          "lit": false
                        }
                      }
                    },
                    "der": {
                      "op": "=",
                      "izq": {
                        "hecho": "onb_l3_banco_abono_excluido"
                      },
                      "der": {
                        "lit": false
                      }
                    }
                  },
                  "der": {
                    "op": "=",
                    "izq": {
                      "hecho": "onb_l3_omite_paso_tarjeta"
                    },
                    "der": {
                      "lit": true
                    }
                  }
                }
              }
            },
            "der": {
              "op": "y",
              "izq": {
                "op": "=",
                "izq": {
                  "hecho": "onb_l3_cambio_whitelist_solicitado"
                },
                "der": {
                  "lit": true
                }
              },
              "der": {
                "op": "=",
                "izq": {
                  "hecho": "onb_l3_whitelist_actor_autorizado"
                },
                "der": {
                  "lit": false
                }
              }
            }
          },
          "der": {
            "op": "y",
            "izq": {
              "op": "=",
              "izq": {
                "hecho": "onb_l3_red_no_admitida_confirmada"
              },
              "der": {
                "lit": true
              }
            },
            "der": {
              "op": "=",
              "izq": {
                "hecho": "onb_l3_red_no_admitida_tratada_mal"
              },
              "der": {
                "lit": true
              }
            }
          }
        },
        "der": {
          "op": "=",
          "izq": {
            "hecho": "onb_l3_red_sin_evidencia_asumida"
          },
          "der": {
            "lit": true
          }
        }
      },
      "pruebas": [
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l3_decision_aplicabilidad_tarjeta": true,
            "onb_l3_config_tarjeta_valida": true,
            "onb_l3_excepcion_whitelist_vigente": false,
            "onb_l3_banco_abono_excluido": false,
            "onb_l3_omite_paso_tarjeta": false,
            "onb_l3_omision_silenciosa_auditada": true,
            "onb_l3_abre_proveedor_tarjeta": true,
            "onb_l3_cambio_whitelist_solicitado": false,
            "onb_l3_whitelist_actor_autorizado": true,
            "onb_l3_red_no_admitida_confirmada": false,
            "onb_l3_red_no_admitida_tratada_mal": false,
            "onb_l3_red_sin_evidencia_asumida": false
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_decision_aplicabilidad_tarjeta": true,
            "onb_l3_config_tarjeta_valida": true,
            "onb_l3_excepcion_whitelist_vigente": true,
            "onb_l3_banco_abono_excluido": false,
            "onb_l3_omite_paso_tarjeta": false,
            "onb_l3_omision_silenciosa_auditada": true,
            "onb_l3_abre_proveedor_tarjeta": true,
            "onb_l3_cambio_whitelist_solicitado": false,
            "onb_l3_whitelist_actor_autorizado": true,
            "onb_l3_red_no_admitida_confirmada": false,
            "onb_l3_red_no_admitida_tratada_mal": false,
            "onb_l3_red_sin_evidencia_asumida": false
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l3_decision_aplicabilidad_tarjeta": true,
            "onb_l3_config_tarjeta_valida": true,
            "onb_l3_excepcion_whitelist_vigente": true,
            "onb_l3_banco_abono_excluido": false,
            "onb_l3_omite_paso_tarjeta": true,
            "onb_l3_omision_silenciosa_auditada": true,
            "onb_l3_abre_proveedor_tarjeta": false,
            "onb_l3_cambio_whitelist_solicitado": false,
            "onb_l3_whitelist_actor_autorizado": true,
            "onb_l3_red_no_admitida_confirmada": false,
            "onb_l3_red_no_admitida_tratada_mal": false,
            "onb_l3_red_sin_evidencia_asumida": false
          },
          "esperado": false
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l3_decision_aplicabilidad_tarjeta": true,
            "onb_l3_config_tarjeta_valida": true,
            "onb_l3_excepcion_whitelist_vigente": false,
            "onb_l3_banco_abono_excluido": true,
            "onb_l3_omite_paso_tarjeta": true,
            "onb_l3_omision_silenciosa_auditada": true,
            "onb_l3_abre_proveedor_tarjeta": false,
            "onb_l3_cambio_whitelist_solicitado": false,
            "onb_l3_whitelist_actor_autorizado": true,
            "onb_l3_red_no_admitida_confirmada": false,
            "onb_l3_red_no_admitida_tratada_mal": false,
            "onb_l3_red_sin_evidencia_asumida": false
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_decision_aplicabilidad_tarjeta": true,
            "onb_l3_config_tarjeta_valida": true,
            "onb_l3_excepcion_whitelist_vigente": false,
            "onb_l3_banco_abono_excluido": false,
            "onb_l3_omite_paso_tarjeta": true,
            "onb_l3_omision_silenciosa_auditada": true,
            "onb_l3_abre_proveedor_tarjeta": true,
            "onb_l3_cambio_whitelist_solicitado": false,
            "onb_l3_whitelist_actor_autorizado": true,
            "onb_l3_red_no_admitida_confirmada": false,
            "onb_l3_red_no_admitida_tratada_mal": false,
            "onb_l3_red_sin_evidencia_asumida": false
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_decision_aplicabilidad_tarjeta": true,
            "onb_l3_config_tarjeta_valida": false,
            "onb_l3_excepcion_whitelist_vigente": false,
            "onb_l3_banco_abono_excluido": false,
            "onb_l3_omite_paso_tarjeta": false,
            "onb_l3_omision_silenciosa_auditada": true,
            "onb_l3_abre_proveedor_tarjeta": true,
            "onb_l3_cambio_whitelist_solicitado": false,
            "onb_l3_whitelist_actor_autorizado": true,
            "onb_l3_red_no_admitida_confirmada": false,
            "onb_l3_red_no_admitida_tratada_mal": false,
            "onb_l3_red_sin_evidencia_asumida": false
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_decision_aplicabilidad_tarjeta": true,
            "onb_l3_config_tarjeta_valida": true,
            "onb_l3_excepcion_whitelist_vigente": true,
            "onb_l3_banco_abono_excluido": false,
            "onb_l3_omite_paso_tarjeta": true,
            "onb_l3_omision_silenciosa_auditada": false,
            "onb_l3_abre_proveedor_tarjeta": false,
            "onb_l3_cambio_whitelist_solicitado": false,
            "onb_l3_whitelist_actor_autorizado": true,
            "onb_l3_red_no_admitida_confirmada": false,
            "onb_l3_red_no_admitida_tratada_mal": false,
            "onb_l3_red_sin_evidencia_asumida": false
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_decision_aplicabilidad_tarjeta": true,
            "onb_l3_config_tarjeta_valida": true,
            "onb_l3_excepcion_whitelist_vigente": false,
            "onb_l3_banco_abono_excluido": false,
            "onb_l3_omite_paso_tarjeta": false,
            "onb_l3_omision_silenciosa_auditada": true,
            "onb_l3_abre_proveedor_tarjeta": true,
            "onb_l3_cambio_whitelist_solicitado": true,
            "onb_l3_whitelist_actor_autorizado": false,
            "onb_l3_red_no_admitida_confirmada": false,
            "onb_l3_red_no_admitida_tratada_mal": false,
            "onb_l3_red_sin_evidencia_asumida": false
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l3_decision_aplicabilidad_tarjeta": true,
            "onb_l3_config_tarjeta_valida": true,
            "onb_l3_excepcion_whitelist_vigente": false,
            "onb_l3_banco_abono_excluido": false,
            "onb_l3_omite_paso_tarjeta": false,
            "onb_l3_omision_silenciosa_auditada": true,
            "onb_l3_abre_proveedor_tarjeta": true,
            "onb_l3_cambio_whitelist_solicitado": true,
            "onb_l3_whitelist_actor_autorizado": true,
            "onb_l3_red_no_admitida_confirmada": false,
            "onb_l3_red_no_admitida_tratada_mal": false,
            "onb_l3_red_sin_evidencia_asumida": false
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_decision_aplicabilidad_tarjeta": true,
            "onb_l3_config_tarjeta_valida": true,
            "onb_l3_excepcion_whitelist_vigente": false,
            "onb_l3_banco_abono_excluido": false,
            "onb_l3_omite_paso_tarjeta": false,
            "onb_l3_omision_silenciosa_auditada": true,
            "onb_l3_abre_proveedor_tarjeta": true,
            "onb_l3_cambio_whitelist_solicitado": false,
            "onb_l3_whitelist_actor_autorizado": true,
            "onb_l3_red_no_admitida_confirmada": true,
            "onb_l3_red_no_admitida_tratada_mal": true,
            "onb_l3_red_sin_evidencia_asumida": false
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l3_decision_aplicabilidad_tarjeta": true,
            "onb_l3_config_tarjeta_valida": true,
            "onb_l3_excepcion_whitelist_vigente": false,
            "onb_l3_banco_abono_excluido": false,
            "onb_l3_omite_paso_tarjeta": false,
            "onb_l3_omision_silenciosa_auditada": true,
            "onb_l3_abre_proveedor_tarjeta": true,
            "onb_l3_cambio_whitelist_solicitado": false,
            "onb_l3_whitelist_actor_autorizado": true,
            "onb_l3_red_no_admitida_confirmada": true,
            "onb_l3_red_no_admitida_tratada_mal": false,
            "onb_l3_red_sin_evidencia_asumida": false
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_decision_aplicabilidad_tarjeta": true,
            "onb_l3_config_tarjeta_valida": true,
            "onb_l3_excepcion_whitelist_vigente": false,
            "onb_l3_banco_abono_excluido": false,
            "onb_l3_omite_paso_tarjeta": false,
            "onb_l3_omision_silenciosa_auditada": true,
            "onb_l3_abre_proveedor_tarjeta": true,
            "onb_l3_cambio_whitelist_solicitado": false,
            "onb_l3_whitelist_actor_autorizado": true,
            "onb_l3_red_no_admitida_confirmada": false,
            "onb_l3_red_no_admitida_tratada_mal": false,
            "onb_l3_red_sin_evidencia_asumida": true
          },
          "esperado": true
        }
      ]
    }
  },
  {
    "codigo": "SALY-ONB-046",
    "fuente": "13 flujo 5.2; 14 AC-07; 16 §2; 35; 40",
    "paquete": {
      "tipo": "NUEVA",
      "codigo": "SALY-ONB-046",
      "clave": "onb_tokenizacion_segura",
      "familia": "ONBOARDING",
      "naturaleza": "CONDUCTA",
      "clase": "BACKEND",
      "alcance": "ONBOARDING",
      "modo": "SOLO_AQUI",
      "dueno": "PRODUCTO",
      "titulo": "Tokenización segura y confirmación de referencia",
      "descripcion": "Usar componente autorizado y seguro; no persistir PAN/CVV ni secretos en base de negocio, logs o analítica. Solo confirmar token con resultado corroborado y referencia permitida vigente; resultado incierto requiere reconciliación y no equivale a éxito. Bloquear operación que requiere token sin confirmación, incluso si onboarding continúa sin tarjeta. Sin asumir proveedor ni crear token ficticio.",
      "efecto": "BLOQUEAR",
      "autoridad": "ONB-20261130-L3",
      "impacto": "REVISAR",
      "origen": {
        "tipo": "CHAT",
        "ref": "13 flujo 5.2; 14 AC-07; 16 §2; 35; 40; autorización lote 3 30/11/2026 14:27 Lima",
        "solicitante": "DUENO via Claude"
      },
      "condicion": {
        "op": "y",
        "izq": {
          "op": "=",
          "izq": {
            "hecho": "onb_l3_operacion_tokenizacion"
          },
          "der": {
            "lit": true
          }
        },
        "der": {
          "op": "o",
          "izq": {
            "op": "o",
            "izq": {
              "op": "o",
              "izq": {
                "op": "=",
                "izq": {
                  "hecho": "onb_l3_componente_proveedor_seguro"
                },
                "der": {
                  "lit": false
                }
              },
              "der": {
                "op": "=",
                "izq": {
                  "hecho": "onb_l3_pan_cvv_secreto_expuesto"
                },
                "der": {
                  "lit": true
                }
              }
            },
            "der": {
              "op": "y",
              "izq": {
                "op": "o",
                "izq": {
                  "op": "=",
                  "izq": {
                    "hecho": "onb_l3_declara_token_valido"
                  },
                  "der": {
                    "lit": true
                  }
                },
                "der": {
                  "op": "=",
                  "izq": {
                    "hecho": "onb_l3_habilita_operacion_requiere_token"
                  },
                  "der": {
                    "lit": true
                  }
                }
              },
              "der": {
                "op": "=",
                "izq": {
                  "hecho": "onb_l3_token_confirmado_valido"
                },
                "der": {
                  "lit": false
                }
              }
            }
          },
          "der": {
            "op": "y",
            "izq": {
              "op": "=",
              "izq": {
                "hecho": "onb_l3_tokenizacion_incierta"
              },
              "der": {
                "lit": true
              }
            },
            "der": {
              "op": "o",
              "izq": {
                "op": "o",
                "izq": {
                  "op": "=",
                  "izq": {
                    "hecho": "onb_l3_reconciliacion_token_segura"
                  },
                  "der": {
                    "lit": false
                  }
                },
                "der": {
                  "op": "=",
                  "izq": {
                    "hecho": "onb_l3_declara_token_valido"
                  },
                  "der": {
                    "lit": true
                  }
                }
              },
              "der": {
                "op": "=",
                "izq": {
                  "hecho": "onb_l3_habilita_operacion_requiere_token"
                },
                "der": {
                  "lit": true
                }
              }
            }
          }
        }
      },
      "pruebas": [
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l3_operacion_tokenizacion": true,
            "onb_l3_componente_proveedor_seguro": true,
            "onb_l3_pan_cvv_secreto_expuesto": false,
            "onb_l3_token_confirmado_valido": true,
            "onb_l3_declara_token_valido": true,
            "onb_l3_tokenizacion_incierta": false,
            "onb_l3_reconciliacion_token_segura": true,
            "onb_l3_habilita_operacion_requiere_token": true
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_operacion_tokenizacion": true,
            "onb_l3_componente_proveedor_seguro": false,
            "onb_l3_pan_cvv_secreto_expuesto": false,
            "onb_l3_token_confirmado_valido": true,
            "onb_l3_declara_token_valido": true,
            "onb_l3_tokenizacion_incierta": false,
            "onb_l3_reconciliacion_token_segura": true,
            "onb_l3_habilita_operacion_requiere_token": true
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_operacion_tokenizacion": true,
            "onb_l3_componente_proveedor_seguro": true,
            "onb_l3_pan_cvv_secreto_expuesto": true,
            "onb_l3_token_confirmado_valido": true,
            "onb_l3_declara_token_valido": true,
            "onb_l3_tokenizacion_incierta": false,
            "onb_l3_reconciliacion_token_segura": true,
            "onb_l3_habilita_operacion_requiere_token": true
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_operacion_tokenizacion": true,
            "onb_l3_componente_proveedor_seguro": true,
            "onb_l3_pan_cvv_secreto_expuesto": false,
            "onb_l3_token_confirmado_valido": false,
            "onb_l3_declara_token_valido": true,
            "onb_l3_tokenizacion_incierta": false,
            "onb_l3_reconciliacion_token_segura": true,
            "onb_l3_habilita_operacion_requiere_token": true
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_operacion_tokenizacion": true,
            "onb_l3_componente_proveedor_seguro": true,
            "onb_l3_pan_cvv_secreto_expuesto": false,
            "onb_l3_token_confirmado_valido": true,
            "onb_l3_declara_token_valido": true,
            "onb_l3_tokenizacion_incierta": true,
            "onb_l3_reconciliacion_token_segura": true,
            "onb_l3_habilita_operacion_requiere_token": true
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l3_operacion_tokenizacion": true,
            "onb_l3_componente_proveedor_seguro": true,
            "onb_l3_pan_cvv_secreto_expuesto": false,
            "onb_l3_token_confirmado_valido": false,
            "onb_l3_declara_token_valido": false,
            "onb_l3_tokenizacion_incierta": true,
            "onb_l3_reconciliacion_token_segura": true,
            "onb_l3_habilita_operacion_requiere_token": false
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_operacion_tokenizacion": true,
            "onb_l3_componente_proveedor_seguro": true,
            "onb_l3_pan_cvv_secreto_expuesto": false,
            "onb_l3_token_confirmado_valido": false,
            "onb_l3_declara_token_valido": false,
            "onb_l3_tokenizacion_incierta": true,
            "onb_l3_reconciliacion_token_segura": false,
            "onb_l3_habilita_operacion_requiere_token": false
          },
          "esperado": true
        }
      ]
    }
  },
  {
    "codigo": "SALY-ONB-047",
    "fuente": "16 §2; 17 §5,8; 35; 40",
    "paquete": {
      "tipo": "NUEVA",
      "codigo": "SALY-ONB-047",
      "clave": "onb_errores_y_continuidad_tarjeta",
      "familia": "ONBOARDING",
      "naturaleza": "CONDUCTA",
      "clase": "BACKEND",
      "alcance": "ONBOARDING",
      "modo": "SOLO_AQUI",
      "dueno": "PRODUCTO",
      "titulo": "Errores, guía y continuidad sin tarjeta",
      "descripcion": "Resolver errores mediante catálogo SALY y guías validadas por emisor y error; si emisor desconocido, selector o ayuda genérica. Reintentar solo si backend autoriza, sin duplicidad y con reconciliación previa. Permitir continuidad sin tarjeta según flag CARD_SKIP_ON_ERROR_ALLOWED y excepción de red no admitida confirmada 045; auditar decisión aparte de estado técnico, no borrar incertidumbre ni fingir token válido. No fijar bancos, BIN, códigos externos ni proveedor; no eximir otros controles.",
      "efecto": "BLOQUEAR",
      "autoridad": "ONB-20261130-L3",
      "impacto": "REVISAR",
      "origen": {
        "tipo": "CHAT",
        "ref": "16 §2; 17 §5,8; 35; 40; autorización lote 3 30/11/2026 14:27 Lima",
        "solicitante": "DUENO via Claude"
      },
      "condicion": {
        "op": "y",
        "izq": {
          "op": "=",
          "izq": {
            "hecho": "onb_l3_tratamiento_error_tarjeta"
          },
          "der": {
            "lit": true
          }
        },
        "der": {
          "op": "o",
          "izq": {
            "op": "o",
            "izq": {
              "op": "o",
              "izq": {
                "op": "o",
                "izq": {
                  "op": "o",
                  "izq": {
                    "op": "=",
                    "izq": {
                      "hecho": "onb_l3_error_tarjeta_catalogo_seguro"
                    },
                    "der": {
                      "lit": false
                    }
                  },
                  "der": {
                    "op": "=",
                    "izq": {
                      "hecho": "onb_l3_guia_emisor_correcta"
                    },
                    "der": {
                      "lit": false
                    }
                  }
                },
                "der": {
                  "op": "y",
                  "izq": {
                    "op": "=",
                    "izq": {
                      "hecho": "onb_l3_reintento_tarjeta_solicitado"
                    },
                    "der": {
                      "lit": true
                    }
                  },
                  "der": {
                    "op": "=",
                    "izq": {
                      "hecho": "onb_l3_reintento_tarjeta_autorizado"
                    },
                    "der": {
                      "lit": false
                    }
                  }
                }
              },
              "der": {
                "op": "=",
                "izq": {
                  "hecho": "onb_l3_resultado_incierto_borrado"
                },
                "der": {
                  "lit": true
                }
              }
            },
            "der": {
              "op": "y",
              "izq": {
                "op": "=",
                "izq": {
                  "hecho": "onb_l3_continuidad_sin_tarjeta"
                },
                "der": {
                  "lit": true
                }
              },
              "der": {
                "op": "o",
                "izq": {
                  "op": "y",
                  "izq": {
                    "op": "=",
                    "izq": {
                      "param": "ONBOARDING.CARD_SKIP_ON_ERROR_ALLOWED"
                    },
                    "der": {
                      "lit": "false"
                    }
                  },
                  "der": {
                    "op": "=",
                    "izq": {
                      "hecho": "onb_l3_error_red_no_admitida_confirmada"
                    },
                    "der": {
                      "lit": false
                    }
                  }
                },
                "der": {
                  "op": "=",
                  "izq": {
                    "hecho": "onb_l3_omision_error_trazable"
                  },
                  "der": {
                    "lit": false
                  }
                }
              }
            }
          },
          "der": {
            "op": "y",
            "izq": {
              "op": "o",
              "izq": {
                "op": "=",
                "izq": {
                  "param": "ONBOARDING.CARD_SKIP_ON_ERROR_ALLOWED"
                },
                "der": {
                  "lit": "true"
                }
              },
              "der": {
                "op": "=",
                "izq": {
                  "hecho": "onb_l3_error_red_no_admitida_confirmada"
                },
                "der": {
                  "lit": true
                }
              }
            },
            "der": {
              "op": "=",
              "izq": {
                "hecho": "onb_l3_continuidad_autorizada_disponible"
              },
              "der": {
                "lit": false
              }
            }
          }
        }
      },
      "pruebas": [
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l3_tratamiento_error_tarjeta": true,
            "onb_l3_error_tarjeta_catalogo_seguro": true,
            "onb_l3_guia_emisor_correcta": true,
            "onb_l3_reintento_tarjeta_solicitado": false,
            "onb_l3_reintento_tarjeta_autorizado": true,
            "onb_l3_continuidad_sin_tarjeta": true,
            "onb_l3_continuidad_autorizada_disponible": true,
            "onb_l3_omision_error_trazable": true,
            "onb_l3_resultado_incierto_borrado": false,
            "onb_l3_error_red_no_admitida_confirmada": false
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_tratamiento_error_tarjeta": true,
            "onb_l3_error_tarjeta_catalogo_seguro": false,
            "onb_l3_guia_emisor_correcta": true,
            "onb_l3_reintento_tarjeta_solicitado": false,
            "onb_l3_reintento_tarjeta_autorizado": true,
            "onb_l3_continuidad_sin_tarjeta": true,
            "onb_l3_continuidad_autorizada_disponible": true,
            "onb_l3_omision_error_trazable": true,
            "onb_l3_resultado_incierto_borrado": false,
            "onb_l3_error_red_no_admitida_confirmada": false
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_tratamiento_error_tarjeta": true,
            "onb_l3_error_tarjeta_catalogo_seguro": true,
            "onb_l3_guia_emisor_correcta": false,
            "onb_l3_reintento_tarjeta_solicitado": false,
            "onb_l3_reintento_tarjeta_autorizado": true,
            "onb_l3_continuidad_sin_tarjeta": true,
            "onb_l3_continuidad_autorizada_disponible": true,
            "onb_l3_omision_error_trazable": true,
            "onb_l3_resultado_incierto_borrado": false,
            "onb_l3_error_red_no_admitida_confirmada": false
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_tratamiento_error_tarjeta": true,
            "onb_l3_error_tarjeta_catalogo_seguro": true,
            "onb_l3_guia_emisor_correcta": true,
            "onb_l3_reintento_tarjeta_solicitado": true,
            "onb_l3_reintento_tarjeta_autorizado": false,
            "onb_l3_continuidad_sin_tarjeta": true,
            "onb_l3_continuidad_autorizada_disponible": true,
            "onb_l3_omision_error_trazable": true,
            "onb_l3_resultado_incierto_borrado": false,
            "onb_l3_error_red_no_admitida_confirmada": false
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l3_tratamiento_error_tarjeta": true,
            "onb_l3_error_tarjeta_catalogo_seguro": true,
            "onb_l3_guia_emisor_correcta": true,
            "onb_l3_reintento_tarjeta_solicitado": true,
            "onb_l3_reintento_tarjeta_autorizado": true,
            "onb_l3_continuidad_sin_tarjeta": true,
            "onb_l3_continuidad_autorizada_disponible": true,
            "onb_l3_omision_error_trazable": true,
            "onb_l3_resultado_incierto_borrado": false,
            "onb_l3_error_red_no_admitida_confirmada": false
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_tratamiento_error_tarjeta": true,
            "onb_l3_error_tarjeta_catalogo_seguro": true,
            "onb_l3_guia_emisor_correcta": true,
            "onb_l3_reintento_tarjeta_solicitado": false,
            "onb_l3_reintento_tarjeta_autorizado": true,
            "onb_l3_continuidad_sin_tarjeta": true,
            "onb_l3_continuidad_autorizada_disponible": true,
            "onb_l3_omision_error_trazable": false,
            "onb_l3_resultado_incierto_borrado": false,
            "onb_l3_error_red_no_admitida_confirmada": false
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_tratamiento_error_tarjeta": true,
            "onb_l3_error_tarjeta_catalogo_seguro": true,
            "onb_l3_guia_emisor_correcta": true,
            "onb_l3_reintento_tarjeta_solicitado": false,
            "onb_l3_reintento_tarjeta_autorizado": true,
            "onb_l3_continuidad_sin_tarjeta": true,
            "onb_l3_continuidad_autorizada_disponible": true,
            "onb_l3_omision_error_trazable": true,
            "onb_l3_resultado_incierto_borrado": true,
            "onb_l3_error_red_no_admitida_confirmada": false
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l3_tratamiento_error_tarjeta": true,
            "onb_l3_error_tarjeta_catalogo_seguro": true,
            "onb_l3_guia_emisor_correcta": true,
            "onb_l3_reintento_tarjeta_solicitado": false,
            "onb_l3_reintento_tarjeta_autorizado": true,
            "onb_l3_continuidad_sin_tarjeta": true,
            "onb_l3_continuidad_autorizada_disponible": false,
            "onb_l3_omision_error_trazable": true,
            "onb_l3_resultado_incierto_borrado": false,
            "onb_l3_error_red_no_admitida_confirmada": false
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l3_tratamiento_error_tarjeta": true,
            "onb_l3_error_tarjeta_catalogo_seguro": true,
            "onb_l3_guia_emisor_correcta": true,
            "onb_l3_reintento_tarjeta_solicitado": false,
            "onb_l3_reintento_tarjeta_autorizado": true,
            "onb_l3_continuidad_sin_tarjeta": true,
            "onb_l3_continuidad_autorizada_disponible": true,
            "onb_l3_omision_error_trazable": true,
            "onb_l3_resultado_incierto_borrado": false,
            "onb_l3_error_red_no_admitida_confirmada": true
          },
          "esperado": false
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l3_tratamiento_error_tarjeta": true,
            "onb_l3_error_tarjeta_catalogo_seguro": true,
            "onb_l3_guia_emisor_correcta": true,
            "onb_l3_reintento_tarjeta_solicitado": false,
            "onb_l3_reintento_tarjeta_autorizado": true,
            "onb_l3_continuidad_sin_tarjeta": false,
            "onb_l3_continuidad_autorizada_disponible": true,
            "onb_l3_omision_error_trazable": true,
            "onb_l3_resultado_incierto_borrado": false,
            "onb_l3_error_red_no_admitida_confirmada": false
          },
          "esperado": false
        }
      ]
    }
  }
]$pack$::jsonb; p jsonb; a jsonb; ans jsonb; cd text; t record; n int:=0; vectors int:=0;
BEGIN
 FOR p IN SELECT value FROM jsonb_array_elements(packs) LOOP
  a:=p->'paquete'; cd:=p->>'codigo';
  ans:=saly.nucleo_regla_proponer_v1(a,true);
  IF ans->>'resultado' IS DISTINCT FROM 'CANDIDATA' OR (ans->>'version')::int IS DISTINCT FROM 1 THEN RAISE EXCEPTION 'ONB_L3_PROPOSAL_FAIL % %',cd,ans; END IF;
  IF NOT EXISTS(SELECT 1 FROM saly.nucleo_regla_versiones WHERE regla=cd AND version=1 AND estado='CANDIDATA' AND condicion=a->'condicion' AND efecto=a->>'efecto') THEN RAISE EXCEPTION 'ONB_L3_STATE_FAIL %',cd; END IF;
  FOR t IN SELECT entrada,esperado FROM saly.nucleo_regla_pruebas WHERE regla=cd AND version=1 LOOP
   IF saly.nucleo_eval_v1(a->'condicion',t.entrada) IS DISTINCT FROM t.esperado THEN RAISE EXCEPTION 'ONB_L3_VECTOR_FAIL %',cd; END IF;
   vectors:=vectors+1;
  END LOOP;
  IF NOT EXISTS(SELECT 1 FROM saly.nucleo_aplicaciones WHERE regla=cd AND nodo='ONBOARDING' AND modo='SOLO_AQUI') THEN RAISE EXCEPTION 'ONB_L3_APPLICATION_FAIL %',cd; END IF;
  n:=n+1;
 END LOOP;
 IF n<>6 OR vectors<>62 THEN RAISE EXCEPTION 'ONB_L3_COUNT_FAIL % %',n,vectors; END IF;
 RAISE NOTICE 'ONB_L3_CANDIDATAS % VECTORES %',n,vectors;
END $onb$;
COMMIT;
