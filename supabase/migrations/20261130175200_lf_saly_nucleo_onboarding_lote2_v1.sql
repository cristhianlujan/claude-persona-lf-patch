-- SALY ONB lote 2: 040/041 NUEVA, 14 parámetros aprobados, vectores JSON incorporados.
-- Sin OTP_PHONE_FALLBACK_WAIT_SECONDS: sin valor, no crear ni simular. Sin DDL, cambios de configuración, juicio, publicación o runtime.
-- El evaluador devuelve BOOLEAN de configuración como texto; comparar con 'true'.
BEGIN;
DO $pre$ DECLARE p record; BEGIN
 IF NOT EXISTS(SELECT 1 FROM saly.nucleo_nodos WHERE codigo='ONBOARDING' AND padre='EMPRESAS' AND nivel='MODULO') OR NOT EXISTS(SELECT 1 FROM saly.nucleo_familias WHERE codigo='ONBOARDING') THEN RAISE EXCEPTION 'ONB_L2_PRECONDITION'; END IF;
 FOR p IN SELECT * FROM (VALUES ('AUTH.OTP_LENGTH','INTEGER'),
('AUTH.OTP_EXPIRATION_MINUTES','INTEGER'),
('AUTH.OTP_MAX_ATTEMPTS','INTEGER'),
('AUTH.OTP_MAX_RESENDS','INTEGER'),
('AUTH.OTP_RESEND_WAIT_SECONDS','INTEGER'),
('AUTH.OTP_COOLDOWN_SECONDS','INTEGER'),
('AUTH.OTP_GLOBAL_BLOCK_ENABLED','BOOLEAN'),
('AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS','INTEGER'),
('AUTH.OTP_GLOBAL_WINDOW_MINUTES','INTEGER'),
('AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES','INTEGER'),
('AUTH.OTP_PHONE_PRIMARY_DELIVERY_METHOD','TEXT'),
('AUTH.OTP_PHONE_FALLBACK_DELIVERY_METHOD','TEXT'),
('AUTH.OTP_PHONE_FALLBACK_ENABLED','BOOLEAN'),
('AUTH.OTP_EMAIL_DELIVERY_METHOD','TEXT')) v(ref,tipo) LOOP
  IF NOT EXISTS(SELECT 1 FROM (SELECT value_type,value_status,config_value FROM saly.config_global WHERE scope||'.'||config_key=p.ref AND valid_from<=now() ORDER BY valid_from DESC LIMIT 1) g WHERE value_type=p.tipo AND value_status='REAL' AND ((p.tipo='INTEGER' AND config_value ~ '^[1-9][0-9]*$') OR (p.tipo='BOOLEAN' AND config_value IN ('true','false')) OR (p.tipo='TEXT' AND length(btrim(config_value))>0))) THEN RAISE EXCEPTION 'ONB_L2_PARAM_INVALID %',p.ref; END IF;
 END LOOP;
END $pre$;
INSERT INTO saly.nucleo_autoridades(codigo,tipo,descripcion) VALUES('ONB-20261130-L2','DECISION_DUENO','Conformidades docs.12,23,25,26 y 40; orden lote 2 30/11/2026 12:55 Lima');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_envio_solicitado','boolean','ninguna','Se solicita emitir o reenviar desafío OTP; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_envio_solicitado','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_canal_celular','boolean','ninguna','Operación en canal CELULAR; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_canal_celular','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_canal_correo','boolean','ninguna','Operación en canal CORREO ELECTRONICO; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_canal_correo','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_medio_entrega','text','ninguna','Código medio seleccionado del catálogo SALY; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_medio_entrega','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_usa_alternativa','boolean','ninguna','Se solicita alternativa celular; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_usa_alternativa','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_principal_disponible_autorizado','boolean','ninguna','Principal disponible y autorizado según contrato y política; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_principal_disponible_autorizado','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_alternativa_autorizada','boolean','ninguna','Alternativa disponible y autorizada; criterio de disparo homologado y satisfecho; si falta política o espera aplicable no se acredita; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_alternativa_autorizada','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_medio_proveedor_autorizado','boolean','ninguna','Medio y proveedor habilitados, disponibles y autorizados; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_medio_proveedor_autorizado','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_desafio_vinculado','boolean','ninguna','Desafío vinculado a sujeto estable, canal y contacto correcto; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_desafio_vinculado','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_desafios_simultaneos','boolean','ninguna','Se generarían dos desafíos válidos simultáneos en el mismo canal; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_desafios_simultaneos','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_envio_indeterminado_sin_conciliar','boolean','ninguna','Envío previo indeterminado pendiente de reconciliación; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_envio_indeterminado_sin_conciliar','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_verificado_solo_por_envio','boolean','ninguna','Se intenta confirmar contacto por mero envío o entrega; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_verificado_solo_por_envio','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_fallo_entrega_contado_incorrecto','boolean','ninguna','Fallo técnico de entrega contado como código incorrecto; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_fallo_entrega_contado_incorrecto','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_cambio_medio_reinicia_limites','boolean','ninguna','Cambio de medio reinicia límites ordinarios o globales; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_cambio_medio_reinicia_limites','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_verificacion_solicitada','boolean','ninguna','Se solicita verificar código del canal afectado; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_verificacion_solicitada','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_reenvio_solicitado','boolean','ninguna','Se solicita reenvío ordinario en desafío/canal afectado; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_reenvio_solicitado','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_nueva_emision_solicitada','boolean','ninguna','Se solicita nueva emisión del canal afectado; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_nueva_emision_solicitada','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_ciclo_agotado','boolean','ninguna','Ciclo del desafío agotado e invalidado; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_ciclo_agotado','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_avance_etapa_otp','boolean','ninguna','Se intenta completar etapa OTP; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_avance_etapa_otp','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_celular_verificado_vigente','boolean','ninguna','Celular verificado y evidencia vigente para contacto actual; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_celular_verificado_vigente','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_correo_verificado_vigente','boolean','ninguna','Correo verificado y evidencia vigente para contacto actual; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_correo_verificado_vigente','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_aislamiento_canales','boolean','ninguna','Desafíos, contadores y bloqueos ordinarios separados; se preserva evidencia vigente del otro canal; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_aislamiento_canales','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_integridad_contador_global','boolean','ninguna','Fallos confirmados deduplicados por sujeto estable; excluye técnicos, expiraciones, reenvíos y no reset por cambio contacto, medio o reinicio; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_integridad_contador_global','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_integridad_contacto_cambiado','boolean','ninguna','Cambio de contacto invalida desafío y evidencia del canal modificado y exige nueva verificación, preserva otro canal; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_integridad_contacto_cambiado','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_controles_seguridad_otp_ok','boolean','ninguna','Controles seguridad y vigencia reevaluados sin bypass; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_controles_seguridad_otp_ok','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_fallidos_celular_ventana','integer','veces','Fallos confirmados CELULAR en ventana vigente por sujeto estable; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_fallidos_celular_ventana','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_fallidos_correo_ventana','integer','veces','Fallos confirmados CORREO ELECTRONICO en ventana vigente por sujeto estable; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_fallidos_correo_ventana','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_fallidos_globales','integer','veces','Suma fallos confirmados de CELULAR y CORREO ELECTRONICO en ventana vigente por sujeto estable; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_fallidos_globales','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_ventana_global_aplicada','integer','minutos','Ventana móvil efectivamente usada en contador global; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_ventana_global_aplicada','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_bloqueo_global_iniciado','boolean','ninguna','Bloqueo global por umbral previamente iniciado; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_bloqueo_global_iniciado','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_edad_bloqueo_global','integer','minutos','Minutos desde inicio de bloqueo global previo; cero si no existe; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_edad_bloqueo_global','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_global_flag_config','boolean','ninguna','Valor booleano gobernado de habilitación bloqueo global; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_global_flag_config','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l2_fallback_flag_config','boolean','ninguna','Valor booleano gobernado de habilitación alternativa celular; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l2_fallback_flag_config','CURADO');
INSERT INTO saly.nucleo_parametros(scope,config_key,hecho,minimo,maximo,dueno) VALUES('AUTH','OTP_GLOBAL_BLOCK_ENABLED','onb_l2_global_flag_config',NULL,NULL,'PRODUCTO');
INSERT INTO saly.nucleo_parametros(scope,config_key,hecho,minimo,maximo,dueno) VALUES('AUTH','OTP_GLOBAL_MAX_FAILED_ATTEMPTS','onb_l2_fallidos_globales',NULL,NULL,'PRODUCTO');
INSERT INTO saly.nucleo_parametros(scope,config_key,hecho,minimo,maximo,dueno) VALUES('AUTH','OTP_GLOBAL_WINDOW_MINUTES','onb_l2_ventana_global_aplicada',NULL,NULL,'PRODUCTO');
INSERT INTO saly.nucleo_parametros(scope,config_key,hecho,minimo,maximo,dueno) VALUES('AUTH','OTP_GLOBAL_BLOCK_DURATION_MINUTES','onb_l2_edad_bloqueo_global',NULL,NULL,'PRODUCTO');
INSERT INTO saly.nucleo_parametros(scope,config_key,hecho,minimo,maximo,dueno) VALUES('AUTH','OTP_PHONE_PRIMARY_DELIVERY_METHOD','onb_l2_medio_entrega',NULL,NULL,'PRODUCTO');
INSERT INTO saly.nucleo_parametros(scope,config_key,hecho,minimo,maximo,dueno) VALUES('AUTH','OTP_PHONE_FALLBACK_DELIVERY_METHOD','onb_l2_medio_entrega',NULL,NULL,'PRODUCTO');
INSERT INTO saly.nucleo_parametros(scope,config_key,hecho,minimo,maximo,dueno) VALUES('AUTH','OTP_PHONE_FALLBACK_ENABLED','onb_l2_fallback_flag_config',NULL,NULL,'PRODUCTO');
INSERT INTO saly.nucleo_parametros(scope,config_key,hecho,minimo,maximo,dueno) VALUES('AUTH','OTP_EMAIL_DELIVERY_METHOD','onb_l2_medio_entrega',NULL,NULL,'PRODUCTO');
DO $onb$
DECLARE packs jsonb := $pack$[
  {
    "codigo": "SALY-ONB-040",
    "fuente": "26_Homologacion_Medios_Entrega_OTP_SALY § decisión vigente; 12; 40",
    "paquete": {
      "tipo": "NUEVA",
      "codigo": "SALY-ONB-040",
      "clave": "onb_canales_entrega_otp",
      "familia": "ONBOARDING",
      "naturaleza": "CONDUCTA",
      "clase": "BACKEND",
      "alcance": "ONBOARDING",
      "modo": "SOLO_AQUI",
      "dueno": "PRODUCTO",
      "titulo": "Medios de entrega OTP por canal",
      "descripcion": "CELULAR y CORREO ELECTRONICO son canales independientes y obligatorios (avance en 041). Resolver medio principal, alternativa celular, habilitación de alternativa y medio correo por AUTH.OTP_* vigentes y catálogo SALY. Bloquear envío por medio no autorizado, alternativa sin política homologada y disparador satisfecho, proveedor no habilitado, desafío mal vinculado o simultáneo, envío previo indeterminado sin conciliar, confirmación por mero envío, conteo de fallo técnico como código incorrecto o reset de límites por cambio de medio. WhatsApp/SMS son medios del celular, no canales adicionales. No fijar ni registrar espera de fallback; OTP_PHONE_FALLBACK_WAIT_SECONDS carece de valor. No sustituir por espera ordinaria ni activar envío; dependencia 040-T01.",
      "efecto": "BLOQUEAR",
      "autoridad": "ONB-20261130-L2",
      "impacto": "REVISAR",
      "origen": {
        "tipo": "CHAT",
        "ref": "26_Homologacion_Medios_Entrega_OTP_SALY § decisión vigente; 12; 40; autorización lote 2 30/11/2026 12:55 Lima",
        "solicitante": "DUENO via Claude"
      },
      "condicion": {
        "op": "y",
        "izq": {
          "op": "=",
          "izq": {
            "hecho": "onb_l2_envio_solicitado"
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
                              "op": "y",
                              "izq": {
                                "op": "=",
                                "izq": {
                                  "hecho": "onb_l2_canal_celular"
                                },
                                "der": {
                                  "lit": false
                                }
                              },
                              "der": {
                                "op": "=",
                                "izq": {
                                  "hecho": "onb_l2_canal_correo"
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
                                  "hecho": "onb_l2_canal_celular"
                                },
                                "der": {
                                  "lit": true
                                }
                              },
                              "der": {
                                "op": "=",
                                "izq": {
                                  "hecho": "onb_l2_canal_correo"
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
                              "hecho": "onb_l2_medio_proveedor_autorizado"
                            },
                            "der": {
                              "lit": false
                            }
                          }
                        },
                        "der": {
                          "op": "=",
                          "izq": {
                            "hecho": "onb_l2_desafio_vinculado"
                          },
                          "der": {
                            "lit": false
                          }
                        }
                      },
                      "der": {
                        "op": "=",
                        "izq": {
                          "hecho": "onb_l2_desafios_simultaneos"
                        },
                        "der": {
                          "lit": true
                        }
                      }
                    },
                    "der": {
                      "op": "=",
                      "izq": {
                        "hecho": "onb_l2_envio_indeterminado_sin_conciliar"
                      },
                      "der": {
                        "lit": true
                      }
                    }
                  },
                  "der": {
                    "op": "=",
                    "izq": {
                      "hecho": "onb_l2_verificado_solo_por_envio"
                    },
                    "der": {
                      "lit": true
                    }
                  }
                },
                "der": {
                  "op": "=",
                  "izq": {
                    "hecho": "onb_l2_fallo_entrega_contado_incorrecto"
                  },
                  "der": {
                    "lit": true
                  }
                }
              },
              "der": {
                "op": "=",
                "izq": {
                  "hecho": "onb_l2_cambio_medio_reinicia_limites"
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
                  "hecho": "onb_l2_canal_celular"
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
                      "hecho": "onb_l2_usa_alternativa"
                    },
                    "der": {
                      "lit": false
                    }
                  },
                  "der": {
                    "op": "o",
                    "izq": {
                      "op": "!=",
                      "izq": {
                        "hecho": "onb_l2_medio_entrega"
                      },
                      "der": {
                        "param": "AUTH.OTP_PHONE_PRIMARY_DELIVERY_METHOD"
                      }
                    },
                    "der": {
                      "op": "=",
                      "izq": {
                        "hecho": "onb_l2_principal_disponible_autorizado"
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
                      "hecho": "onb_l2_usa_alternativa"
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
                          "op": "!=",
                          "izq": {
                            "param": "AUTH.OTP_PHONE_FALLBACK_ENABLED"
                          },
                          "der": {
                            "lit": "true"
                          }
                        },
                        "der": {
                          "op": "!=",
                          "izq": {
                            "hecho": "onb_l2_medio_entrega"
                          },
                          "der": {
                            "param": "AUTH.OTP_PHONE_FALLBACK_DELIVERY_METHOD"
                          }
                        }
                      },
                      "der": {
                        "op": "=",
                        "izq": {
                          "hecho": "onb_l2_principal_disponible_autorizado"
                        },
                        "der": {
                          "lit": true
                        }
                      }
                    },
                    "der": {
                      "op": "=",
                      "izq": {
                        "hecho": "onb_l2_alternativa_autorizada"
                      },
                      "der": {
                        "lit": false
                      }
                    }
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
                "hecho": "onb_l2_canal_correo"
              },
              "der": {
                "lit": true
              }
            },
            "der": {
              "op": "o",
              "izq": {
                "op": "=",
                "izq": {
                  "hecho": "onb_l2_usa_alternativa"
                },
                "der": {
                  "lit": true
                }
              },
              "der": {
                "op": "!=",
                "izq": {
                  "hecho": "onb_l2_medio_entrega"
                },
                "der": {
                  "param": "AUTH.OTP_EMAIL_DELIVERY_METHOD"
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
            "onb_l2_envio_solicitado": true,
            "onb_l2_canal_celular": true,
            "onb_l2_canal_correo": false,
            "onb_l2_medio_entrega": "WHATSAPP",
            "onb_l2_usa_alternativa": false,
            "onb_l2_principal_disponible_autorizado": true,
            "onb_l2_alternativa_autorizada": false,
            "onb_l2_medio_proveedor_autorizado": true,
            "onb_l2_desafio_vinculado": true,
            "onb_l2_desafios_simultaneos": false,
            "onb_l2_envio_indeterminado_sin_conciliar": false,
            "onb_l2_verificado_solo_por_envio": false,
            "onb_l2_fallo_entrega_contado_incorrecto": false,
            "onb_l2_cambio_medio_reinicia_limites": false
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_envio_solicitado": true,
            "onb_l2_canal_celular": true,
            "onb_l2_canal_correo": false,
            "onb_l2_medio_entrega": "SMS",
            "onb_l2_usa_alternativa": false,
            "onb_l2_principal_disponible_autorizado": true,
            "onb_l2_alternativa_autorizada": false,
            "onb_l2_medio_proveedor_autorizado": true,
            "onb_l2_desafio_vinculado": true,
            "onb_l2_desafios_simultaneos": false,
            "onb_l2_envio_indeterminado_sin_conciliar": false,
            "onb_l2_verificado_solo_por_envio": false,
            "onb_l2_fallo_entrega_contado_incorrecto": false,
            "onb_l2_cambio_medio_reinicia_limites": false
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l2_envio_solicitado": true,
            "onb_l2_canal_celular": true,
            "onb_l2_canal_correo": false,
            "onb_l2_medio_entrega": "SMS",
            "onb_l2_usa_alternativa": true,
            "onb_l2_principal_disponible_autorizado": false,
            "onb_l2_alternativa_autorizada": true,
            "onb_l2_medio_proveedor_autorizado": true,
            "onb_l2_desafio_vinculado": true,
            "onb_l2_desafios_simultaneos": false,
            "onb_l2_envio_indeterminado_sin_conciliar": false,
            "onb_l2_verificado_solo_por_envio": false,
            "onb_l2_fallo_entrega_contado_incorrecto": false,
            "onb_l2_cambio_medio_reinicia_limites": false
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_envio_solicitado": true,
            "onb_l2_canal_celular": true,
            "onb_l2_canal_correo": false,
            "onb_l2_medio_entrega": "SMS",
            "onb_l2_usa_alternativa": true,
            "onb_l2_principal_disponible_autorizado": false,
            "onb_l2_alternativa_autorizada": false,
            "onb_l2_medio_proveedor_autorizado": true,
            "onb_l2_desafio_vinculado": true,
            "onb_l2_desafios_simultaneos": false,
            "onb_l2_envio_indeterminado_sin_conciliar": false,
            "onb_l2_verificado_solo_por_envio": false,
            "onb_l2_fallo_entrega_contado_incorrecto": false,
            "onb_l2_cambio_medio_reinicia_limites": false
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_envio_solicitado": true,
            "onb_l2_canal_celular": true,
            "onb_l2_canal_correo": false,
            "onb_l2_medio_entrega": "SMS",
            "onb_l2_usa_alternativa": true,
            "onb_l2_principal_disponible_autorizado": true,
            "onb_l2_alternativa_autorizada": true,
            "onb_l2_medio_proveedor_autorizado": true,
            "onb_l2_desafio_vinculado": true,
            "onb_l2_desafios_simultaneos": false,
            "onb_l2_envio_indeterminado_sin_conciliar": false,
            "onb_l2_verificado_solo_por_envio": false,
            "onb_l2_fallo_entrega_contado_incorrecto": false,
            "onb_l2_cambio_medio_reinicia_limites": false
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l2_envio_solicitado": true,
            "onb_l2_canal_celular": false,
            "onb_l2_canal_correo": true,
            "onb_l2_medio_entrega": "EMAIL",
            "onb_l2_usa_alternativa": false,
            "onb_l2_principal_disponible_autorizado": true,
            "onb_l2_alternativa_autorizada": false,
            "onb_l2_medio_proveedor_autorizado": true,
            "onb_l2_desafio_vinculado": true,
            "onb_l2_desafios_simultaneos": false,
            "onb_l2_envio_indeterminado_sin_conciliar": false,
            "onb_l2_verificado_solo_por_envio": false,
            "onb_l2_fallo_entrega_contado_incorrecto": false,
            "onb_l2_cambio_medio_reinicia_limites": false
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_envio_solicitado": true,
            "onb_l2_canal_celular": false,
            "onb_l2_canal_correo": true,
            "onb_l2_medio_entrega": "WHATSAPP",
            "onb_l2_usa_alternativa": false,
            "onb_l2_principal_disponible_autorizado": true,
            "onb_l2_alternativa_autorizada": false,
            "onb_l2_medio_proveedor_autorizado": true,
            "onb_l2_desafio_vinculado": true,
            "onb_l2_desafios_simultaneos": false,
            "onb_l2_envio_indeterminado_sin_conciliar": false,
            "onb_l2_verificado_solo_por_envio": false,
            "onb_l2_fallo_entrega_contado_incorrecto": false,
            "onb_l2_cambio_medio_reinicia_limites": false
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_envio_solicitado": true,
            "onb_l2_canal_celular": false,
            "onb_l2_canal_correo": true,
            "onb_l2_medio_entrega": "EMAIL",
            "onb_l2_usa_alternativa": true,
            "onb_l2_principal_disponible_autorizado": true,
            "onb_l2_alternativa_autorizada": false,
            "onb_l2_medio_proveedor_autorizado": true,
            "onb_l2_desafio_vinculado": true,
            "onb_l2_desafios_simultaneos": false,
            "onb_l2_envio_indeterminado_sin_conciliar": false,
            "onb_l2_verificado_solo_por_envio": false,
            "onb_l2_fallo_entrega_contado_incorrecto": false,
            "onb_l2_cambio_medio_reinicia_limites": false
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_envio_solicitado": true,
            "onb_l2_canal_celular": true,
            "onb_l2_canal_correo": false,
            "onb_l2_medio_entrega": "WHATSAPP",
            "onb_l2_usa_alternativa": false,
            "onb_l2_principal_disponible_autorizado": true,
            "onb_l2_alternativa_autorizada": false,
            "onb_l2_medio_proveedor_autorizado": false,
            "onb_l2_desafio_vinculado": true,
            "onb_l2_desafios_simultaneos": false,
            "onb_l2_envio_indeterminado_sin_conciliar": false,
            "onb_l2_verificado_solo_por_envio": false,
            "onb_l2_fallo_entrega_contado_incorrecto": false,
            "onb_l2_cambio_medio_reinicia_limites": false
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_envio_solicitado": true,
            "onb_l2_canal_celular": true,
            "onb_l2_canal_correo": false,
            "onb_l2_medio_entrega": "WHATSAPP",
            "onb_l2_usa_alternativa": false,
            "onb_l2_principal_disponible_autorizado": true,
            "onb_l2_alternativa_autorizada": false,
            "onb_l2_medio_proveedor_autorizado": true,
            "onb_l2_desafio_vinculado": true,
            "onb_l2_desafios_simultaneos": true,
            "onb_l2_envio_indeterminado_sin_conciliar": false,
            "onb_l2_verificado_solo_por_envio": false,
            "onb_l2_fallo_entrega_contado_incorrecto": false,
            "onb_l2_cambio_medio_reinicia_limites": false
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_envio_solicitado": true,
            "onb_l2_canal_celular": true,
            "onb_l2_canal_correo": false,
            "onb_l2_medio_entrega": "WHATSAPP",
            "onb_l2_usa_alternativa": false,
            "onb_l2_principal_disponible_autorizado": true,
            "onb_l2_alternativa_autorizada": false,
            "onb_l2_medio_proveedor_autorizado": true,
            "onb_l2_desafio_vinculado": true,
            "onb_l2_desafios_simultaneos": false,
            "onb_l2_envio_indeterminado_sin_conciliar": true,
            "onb_l2_verificado_solo_por_envio": false,
            "onb_l2_fallo_entrega_contado_incorrecto": false,
            "onb_l2_cambio_medio_reinicia_limites": false
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_envio_solicitado": true,
            "onb_l2_canal_celular": true,
            "onb_l2_canal_correo": false,
            "onb_l2_medio_entrega": "WHATSAPP",
            "onb_l2_usa_alternativa": false,
            "onb_l2_principal_disponible_autorizado": true,
            "onb_l2_alternativa_autorizada": false,
            "onb_l2_medio_proveedor_autorizado": true,
            "onb_l2_desafio_vinculado": true,
            "onb_l2_desafios_simultaneos": false,
            "onb_l2_envio_indeterminado_sin_conciliar": false,
            "onb_l2_verificado_solo_por_envio": true,
            "onb_l2_fallo_entrega_contado_incorrecto": false,
            "onb_l2_cambio_medio_reinicia_limites": false
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_envio_solicitado": true,
            "onb_l2_canal_celular": true,
            "onb_l2_canal_correo": false,
            "onb_l2_medio_entrega": "WHATSAPP",
            "onb_l2_usa_alternativa": false,
            "onb_l2_principal_disponible_autorizado": true,
            "onb_l2_alternativa_autorizada": false,
            "onb_l2_medio_proveedor_autorizado": true,
            "onb_l2_desafio_vinculado": true,
            "onb_l2_desafios_simultaneos": false,
            "onb_l2_envio_indeterminado_sin_conciliar": false,
            "onb_l2_verificado_solo_por_envio": false,
            "onb_l2_fallo_entrega_contado_incorrecto": true,
            "onb_l2_cambio_medio_reinicia_limites": false
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_envio_solicitado": true,
            "onb_l2_canal_celular": true,
            "onb_l2_canal_correo": false,
            "onb_l2_medio_entrega": "WHATSAPP",
            "onb_l2_usa_alternativa": false,
            "onb_l2_principal_disponible_autorizado": true,
            "onb_l2_alternativa_autorizada": false,
            "onb_l2_medio_proveedor_autorizado": true,
            "onb_l2_desafio_vinculado": true,
            "onb_l2_desafios_simultaneos": false,
            "onb_l2_envio_indeterminado_sin_conciliar": false,
            "onb_l2_verificado_solo_por_envio": false,
            "onb_l2_fallo_entrega_contado_incorrecto": false,
            "onb_l2_cambio_medio_reinicia_limites": true
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_envio_solicitado": true,
            "onb_l2_canal_celular": true,
            "onb_l2_canal_correo": false,
            "onb_l2_medio_entrega": "WHATSAPP",
            "onb_l2_usa_alternativa": false,
            "onb_l2_principal_disponible_autorizado": true,
            "onb_l2_alternativa_autorizada": false,
            "onb_l2_medio_proveedor_autorizado": true,
            "onb_l2_desafio_vinculado": false,
            "onb_l2_desafios_simultaneos": false,
            "onb_l2_envio_indeterminado_sin_conciliar": false,
            "onb_l2_verificado_solo_por_envio": false,
            "onb_l2_fallo_entrega_contado_incorrecto": false,
            "onb_l2_cambio_medio_reinicia_limites": false
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_envio_solicitado": true,
            "onb_l2_canal_celular": false,
            "onb_l2_canal_correo": false,
            "onb_l2_medio_entrega": "WHATSAPP",
            "onb_l2_usa_alternativa": false,
            "onb_l2_principal_disponible_autorizado": true,
            "onb_l2_alternativa_autorizada": false,
            "onb_l2_medio_proveedor_autorizado": true,
            "onb_l2_desafio_vinculado": true,
            "onb_l2_desafios_simultaneos": false,
            "onb_l2_envio_indeterminado_sin_conciliar": false,
            "onb_l2_verificado_solo_por_envio": false,
            "onb_l2_fallo_entrega_contado_incorrecto": false,
            "onb_l2_cambio_medio_reinicia_limites": false
          },
          "esperado": true
        }
      ]
    }
  },
  {
    "codigo": "SALY-ONB-041",
    "fuente": "12_Homologacion_Parametros; 23_Homologacion_Bloqueos_OTP; 25_Conformidad_Regla_OTP_Global; 40",
    "paquete": {
      "tipo": "NUEVA",
      "codigo": "SALY-ONB-041",
      "clave": "onb_controles_otp_independientes_global",
      "familia": "ONBOARDING",
      "naturaleza": "CONDUCTA",
      "clase": "BACKEND",
      "alcance": "ONBOARDING",
      "modo": "SOLO_AQUI",
      "dueno": "PRODUCTO",
      "titulo": "Controles independientes y bloqueo global OTP",
      "descripcion": "Antes de verificar, reenviar, emitir nuevo desafío o completar etapa, bloquear incumplimientos de aislamiento por desafío/canal, preservación de evidencia vigente del otro, cambio de contacto con revalidación del canal modificado y sin reset global, seguridad y vigencia. Exigir ambos canales vigentes al completar. Validar longitud y vigencia del código, límite de fallos confirmados por código, límite/espera de reenvío ordinario y pausa por agotamiento antes de nueva emisión; todo por AUTH.OTP_* vigente. Si flag global habilitado sumar fallos confirmados de CELULAR y CORREO ELECTRONICO del mismo sujeto estable en ventana configurada; exigir coherencia del total, bloquear operaciones OTP y avance al alcanzar máximo o mientras bloqueo vigente; al vencer reevaluar ventana, seguridad y evidencias sin reset. No contar técnicos, expiraciones, reenvíos ni duplicados. No confundir medios, dispositivo ni biometría; configuración ausente/inválida no autoriza bypass. Sin activación.",
      "efecto": "BLOQUEAR",
      "autoridad": "ONB-20261130-L2",
      "impacto": "REVISAR",
      "origen": {
        "tipo": "CHAT",
        "ref": "12_Homologacion_Parametros; 23_Homologacion_Bloqueos_OTP; 25_Conformidad_Regla_OTP_Global; 40; autorización lote 2 30/11/2026 12:55 Lima",
        "solicitante": "DUENO via Claude"
      },
      "condicion": {
        "op": "y",
        "izq": {
          "op": "o",
          "izq": {
            "op": "o",
            "izq": {
              "op": "o",
              "izq": {
                "op": "=",
                "izq": {
                  "hecho": "onb_l2_verificacion_solicitada"
                },
                "der": {
                  "lit": true
                }
              },
              "der": {
                "op": "=",
                "izq": {
                  "hecho": "onb_l2_reenvio_solicitado"
                },
                "der": {
                  "lit": true
                }
              }
            },
            "der": {
              "op": "=",
              "izq": {
                "hecho": "onb_l2_nueva_emision_solicitada"
              },
              "der": {
                "lit": true
              }
            }
          },
          "der": {
            "op": "=",
            "izq": {
              "hecho": "onb_l2_avance_etapa_otp"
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
                            "hecho": "onb_l2_aislamiento_canales"
                          },
                          "der": {
                            "lit": false
                          }
                        },
                        "der": {
                          "op": "=",
                          "izq": {
                            "hecho": "onb_l2_integridad_contador_global"
                          },
                          "der": {
                            "lit": false
                          }
                        }
                      },
                      "der": {
                        "op": "=",
                        "izq": {
                          "hecho": "onb_l2_integridad_contacto_cambiado"
                        },
                        "der": {
                          "lit": false
                        }
                      }
                    },
                    "der": {
                      "op": "=",
                      "izq": {
                        "hecho": "onb_l2_controles_seguridad_otp_ok"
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
                        "hecho": "onb_l2_avance_etapa_otp"
                      },
                      "der": {
                        "lit": true
                      }
                    },
                    "der": {
                      "op": "o",
                      "izq": {
                        "op": "=",
                        "izq": {
                          "hecho": "onb_l2_celular_verificado_vigente"
                        },
                        "der": {
                          "lit": false
                        }
                      },
                      "der": {
                        "op": "=",
                        "izq": {
                          "hecho": "onb_l2_correo_verificado_vigente"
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
                    "op": "=",
                    "izq": {
                      "hecho": "onb_l2_verificacion_solicitada"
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
                          "op": "!=",
                          "izq": {
                            "hecho": "otp_longitud_ingresada"
                          },
                          "der": {
                            "param": "AUTH.OTP_LENGTH"
                          }
                        },
                        "der": {
                          "op": ">=",
                          "izq": {
                            "hecho": "otp_edad_minutos"
                          },
                          "der": {
                            "param": "AUTH.OTP_EXPIRATION_MINUTES"
                          }
                        }
                      },
                      "der": {
                        "op": ">=",
                        "izq": {
                          "hecho": "otp_intentos_fallidos"
                        },
                        "der": {
                          "param": "AUTH.OTP_MAX_ATTEMPTS"
                        }
                      }
                    },
                    "der": {
                      "op": "=",
                      "izq": {
                        "hecho": "onb_l2_ciclo_agotado"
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
                    "hecho": "onb_l2_reenvio_solicitado"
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
                      "op": ">=",
                      "izq": {
                        "hecho": "otp_reenvios_confirmados"
                      },
                      "der": {
                        "param": "AUTH.OTP_MAX_RESENDS"
                      }
                    },
                    "der": {
                      "op": "<",
                      "izq": {
                        "hecho": "otp_segundos_desde_envio"
                      },
                      "der": {
                        "param": "AUTH.OTP_RESEND_WAIT_SECONDS"
                      }
                    }
                  },
                  "der": {
                    "op": "=",
                    "izq": {
                      "hecho": "onb_l2_ciclo_agotado"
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
                  "op": "=",
                  "izq": {
                    "hecho": "onb_l2_nueva_emision_solicitada"
                  },
                  "der": {
                    "lit": true
                  }
                },
                "der": {
                  "op": "=",
                  "izq": {
                    "hecho": "onb_l2_ciclo_agotado"
                  },
                  "der": {
                    "lit": true
                  }
                }
              },
              "der": {
                "op": "<",
                "izq": {
                  "hecho": "otp_segundos_desde_agotamiento"
                },
                "der": {
                  "param": "AUTH.OTP_COOLDOWN_SECONDS"
                }
              }
            }
          },
          "der": {
            "op": "y",
            "izq": {
              "op": "=",
              "izq": {
                "param": "AUTH.OTP_GLOBAL_BLOCK_ENABLED"
              },
              "der": {
                "lit": "true"
              }
            },
            "der": {
              "op": "o",
              "izq": {
                "op": "o",
                "izq": {
                  "op": "o",
                  "izq": {
                    "op": "!=",
                    "izq": {
                      "hecho": "onb_l2_ventana_global_aplicada"
                    },
                    "der": {
                      "param": "AUTH.OTP_GLOBAL_WINDOW_MINUTES"
                    }
                  },
                  "der": {
                    "op": "!=",
                    "izq": {
                      "hecho": "onb_l2_fallidos_globales"
                    },
                    "der": {
                      "op": "+",
                      "izq": {
                        "hecho": "onb_l2_fallidos_celular_ventana"
                      },
                      "der": {
                        "hecho": "onb_l2_fallidos_correo_ventana"
                      }
                    }
                  }
                },
                "der": {
                  "op": ">=",
                  "izq": {
                    "op": "+",
                    "izq": {
                      "hecho": "onb_l2_fallidos_celular_ventana"
                    },
                    "der": {
                      "hecho": "onb_l2_fallidos_correo_ventana"
                    }
                  },
                  "der": {
                    "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS"
                  }
                }
              },
              "der": {
                "op": "y",
                "izq": {
                  "op": "=",
                  "izq": {
                    "hecho": "onb_l2_bloqueo_global_iniciado"
                  },
                  "der": {
                    "lit": true
                  }
                },
                "der": {
                  "op": "<",
                  "izq": {
                    "hecho": "onb_l2_edad_bloqueo_global"
                  },
                  "der": {
                    "param": "AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES"
                  }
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
            "onb_l2_verificacion_solicitada": true,
            "onb_l2_reenvio_solicitado": false,
            "onb_l2_nueva_emision_solicitada": false,
            "onb_l2_ciclo_agotado": false,
            "onb_l2_avance_etapa_otp": false,
            "onb_l2_celular_verificado_vigente": true,
            "onb_l2_correo_verificado_vigente": true,
            "onb_l2_aislamiento_canales": true,
            "onb_l2_integridad_contador_global": true,
            "onb_l2_integridad_contacto_cambiado": true,
            "onb_l2_controles_seguridad_otp_ok": true,
            "onb_l2_fallidos_celular_ventana": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_fallidos_correo_ventana": 0,
            "onb_l2_fallidos_globales": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_ventana_global_aplicada": {
              "param": "AUTH.OTP_GLOBAL_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l2_bloqueo_global_iniciado": false,
            "onb_l2_edad_bloqueo_global": {
              "param": "AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "otp_longitud_ingresada": {
              "param": "AUTH.OTP_LENGTH",
              "mas": 0
            },
            "otp_edad_minutos": {
              "param": "AUTH.OTP_EXPIRATION_MINUTES",
              "mas": -1
            },
            "otp_intentos_fallidos": {
              "param": "AUTH.OTP_MAX_ATTEMPTS",
              "mas": -1
            },
            "otp_reenvios_confirmados": {
              "param": "AUTH.OTP_MAX_RESENDS",
              "mas": -1
            },
            "otp_segundos_desde_envio": {
              "param": "AUTH.OTP_RESEND_WAIT_SECONDS",
              "mas": 0
            },
            "otp_segundos_desde_agotamiento": {
              "param": "AUTH.OTP_COOLDOWN_SECONDS",
              "mas": 0
            }
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_verificacion_solicitada": true,
            "onb_l2_reenvio_solicitado": false,
            "onb_l2_nueva_emision_solicitada": false,
            "onb_l2_ciclo_agotado": false,
            "onb_l2_avance_etapa_otp": false,
            "onb_l2_celular_verificado_vigente": true,
            "onb_l2_correo_verificado_vigente": true,
            "onb_l2_aislamiento_canales": true,
            "onb_l2_integridad_contador_global": true,
            "onb_l2_integridad_contacto_cambiado": true,
            "onb_l2_controles_seguridad_otp_ok": true,
            "onb_l2_fallidos_celular_ventana": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_fallidos_correo_ventana": 0,
            "onb_l2_fallidos_globales": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_ventana_global_aplicada": {
              "param": "AUTH.OTP_GLOBAL_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l2_bloqueo_global_iniciado": false,
            "onb_l2_edad_bloqueo_global": {
              "param": "AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "otp_longitud_ingresada": {
              "param": "AUTH.OTP_LENGTH",
              "mas": -1
            },
            "otp_edad_minutos": {
              "param": "AUTH.OTP_EXPIRATION_MINUTES",
              "mas": -1
            },
            "otp_intentos_fallidos": {
              "param": "AUTH.OTP_MAX_ATTEMPTS",
              "mas": -1
            },
            "otp_reenvios_confirmados": {
              "param": "AUTH.OTP_MAX_RESENDS",
              "mas": -1
            },
            "otp_segundos_desde_envio": {
              "param": "AUTH.OTP_RESEND_WAIT_SECONDS",
              "mas": 0
            },
            "otp_segundos_desde_agotamiento": {
              "param": "AUTH.OTP_COOLDOWN_SECONDS",
              "mas": 0
            }
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_verificacion_solicitada": true,
            "onb_l2_reenvio_solicitado": false,
            "onb_l2_nueva_emision_solicitada": false,
            "onb_l2_ciclo_agotado": false,
            "onb_l2_avance_etapa_otp": false,
            "onb_l2_celular_verificado_vigente": true,
            "onb_l2_correo_verificado_vigente": true,
            "onb_l2_aislamiento_canales": true,
            "onb_l2_integridad_contador_global": true,
            "onb_l2_integridad_contacto_cambiado": true,
            "onb_l2_controles_seguridad_otp_ok": true,
            "onb_l2_fallidos_celular_ventana": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_fallidos_correo_ventana": 0,
            "onb_l2_fallidos_globales": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_ventana_global_aplicada": {
              "param": "AUTH.OTP_GLOBAL_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l2_bloqueo_global_iniciado": false,
            "onb_l2_edad_bloqueo_global": {
              "param": "AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "otp_longitud_ingresada": {
              "param": "AUTH.OTP_LENGTH",
              "mas": 1
            },
            "otp_edad_minutos": {
              "param": "AUTH.OTP_EXPIRATION_MINUTES",
              "mas": -1
            },
            "otp_intentos_fallidos": {
              "param": "AUTH.OTP_MAX_ATTEMPTS",
              "mas": -1
            },
            "otp_reenvios_confirmados": {
              "param": "AUTH.OTP_MAX_RESENDS",
              "mas": -1
            },
            "otp_segundos_desde_envio": {
              "param": "AUTH.OTP_RESEND_WAIT_SECONDS",
              "mas": 0
            },
            "otp_segundos_desde_agotamiento": {
              "param": "AUTH.OTP_COOLDOWN_SECONDS",
              "mas": 0
            }
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_verificacion_solicitada": true,
            "onb_l2_reenvio_solicitado": false,
            "onb_l2_nueva_emision_solicitada": false,
            "onb_l2_ciclo_agotado": false,
            "onb_l2_avance_etapa_otp": false,
            "onb_l2_celular_verificado_vigente": true,
            "onb_l2_correo_verificado_vigente": true,
            "onb_l2_aislamiento_canales": true,
            "onb_l2_integridad_contador_global": true,
            "onb_l2_integridad_contacto_cambiado": true,
            "onb_l2_controles_seguridad_otp_ok": true,
            "onb_l2_fallidos_celular_ventana": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_fallidos_correo_ventana": 0,
            "onb_l2_fallidos_globales": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_ventana_global_aplicada": {
              "param": "AUTH.OTP_GLOBAL_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l2_bloqueo_global_iniciado": false,
            "onb_l2_edad_bloqueo_global": {
              "param": "AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "otp_longitud_ingresada": {
              "param": "AUTH.OTP_LENGTH",
              "mas": 0
            },
            "otp_edad_minutos": {
              "param": "AUTH.OTP_EXPIRATION_MINUTES",
              "mas": 0
            },
            "otp_intentos_fallidos": {
              "param": "AUTH.OTP_MAX_ATTEMPTS",
              "mas": -1
            },
            "otp_reenvios_confirmados": {
              "param": "AUTH.OTP_MAX_RESENDS",
              "mas": -1
            },
            "otp_segundos_desde_envio": {
              "param": "AUTH.OTP_RESEND_WAIT_SECONDS",
              "mas": 0
            },
            "otp_segundos_desde_agotamiento": {
              "param": "AUTH.OTP_COOLDOWN_SECONDS",
              "mas": 0
            }
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_verificacion_solicitada": true,
            "onb_l2_reenvio_solicitado": false,
            "onb_l2_nueva_emision_solicitada": false,
            "onb_l2_ciclo_agotado": false,
            "onb_l2_avance_etapa_otp": false,
            "onb_l2_celular_verificado_vigente": true,
            "onb_l2_correo_verificado_vigente": true,
            "onb_l2_aislamiento_canales": true,
            "onb_l2_integridad_contador_global": true,
            "onb_l2_integridad_contacto_cambiado": true,
            "onb_l2_controles_seguridad_otp_ok": true,
            "onb_l2_fallidos_celular_ventana": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_fallidos_correo_ventana": 0,
            "onb_l2_fallidos_globales": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_ventana_global_aplicada": {
              "param": "AUTH.OTP_GLOBAL_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l2_bloqueo_global_iniciado": false,
            "onb_l2_edad_bloqueo_global": {
              "param": "AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "otp_longitud_ingresada": {
              "param": "AUTH.OTP_LENGTH",
              "mas": 0
            },
            "otp_edad_minutos": {
              "param": "AUTH.OTP_EXPIRATION_MINUTES",
              "mas": -1
            },
            "otp_intentos_fallidos": {
              "param": "AUTH.OTP_MAX_ATTEMPTS",
              "mas": 0
            },
            "otp_reenvios_confirmados": {
              "param": "AUTH.OTP_MAX_RESENDS",
              "mas": -1
            },
            "otp_segundos_desde_envio": {
              "param": "AUTH.OTP_RESEND_WAIT_SECONDS",
              "mas": 0
            },
            "otp_segundos_desde_agotamiento": {
              "param": "AUTH.OTP_COOLDOWN_SECONDS",
              "mas": 0
            }
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_verificacion_solicitada": true,
            "onb_l2_reenvio_solicitado": false,
            "onb_l2_nueva_emision_solicitada": false,
            "onb_l2_ciclo_agotado": true,
            "onb_l2_avance_etapa_otp": false,
            "onb_l2_celular_verificado_vigente": true,
            "onb_l2_correo_verificado_vigente": true,
            "onb_l2_aislamiento_canales": true,
            "onb_l2_integridad_contador_global": true,
            "onb_l2_integridad_contacto_cambiado": true,
            "onb_l2_controles_seguridad_otp_ok": true,
            "onb_l2_fallidos_celular_ventana": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_fallidos_correo_ventana": 0,
            "onb_l2_fallidos_globales": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_ventana_global_aplicada": {
              "param": "AUTH.OTP_GLOBAL_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l2_bloqueo_global_iniciado": false,
            "onb_l2_edad_bloqueo_global": {
              "param": "AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "otp_longitud_ingresada": {
              "param": "AUTH.OTP_LENGTH",
              "mas": 0
            },
            "otp_edad_minutos": {
              "param": "AUTH.OTP_EXPIRATION_MINUTES",
              "mas": -1
            },
            "otp_intentos_fallidos": {
              "param": "AUTH.OTP_MAX_ATTEMPTS",
              "mas": -1
            },
            "otp_reenvios_confirmados": {
              "param": "AUTH.OTP_MAX_RESENDS",
              "mas": -1
            },
            "otp_segundos_desde_envio": {
              "param": "AUTH.OTP_RESEND_WAIT_SECONDS",
              "mas": 0
            },
            "otp_segundos_desde_agotamiento": {
              "param": "AUTH.OTP_COOLDOWN_SECONDS",
              "mas": 0
            }
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l2_verificacion_solicitada": false,
            "onb_l2_reenvio_solicitado": true,
            "onb_l2_nueva_emision_solicitada": false,
            "onb_l2_ciclo_agotado": false,
            "onb_l2_avance_etapa_otp": false,
            "onb_l2_celular_verificado_vigente": true,
            "onb_l2_correo_verificado_vigente": true,
            "onb_l2_aislamiento_canales": true,
            "onb_l2_integridad_contador_global": true,
            "onb_l2_integridad_contacto_cambiado": true,
            "onb_l2_controles_seguridad_otp_ok": true,
            "onb_l2_fallidos_celular_ventana": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_fallidos_correo_ventana": 0,
            "onb_l2_fallidos_globales": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_ventana_global_aplicada": {
              "param": "AUTH.OTP_GLOBAL_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l2_bloqueo_global_iniciado": false,
            "onb_l2_edad_bloqueo_global": {
              "param": "AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "otp_longitud_ingresada": {
              "param": "AUTH.OTP_LENGTH",
              "mas": 0
            },
            "otp_edad_minutos": {
              "param": "AUTH.OTP_EXPIRATION_MINUTES",
              "mas": -1
            },
            "otp_intentos_fallidos": {
              "param": "AUTH.OTP_MAX_ATTEMPTS",
              "mas": -1
            },
            "otp_reenvios_confirmados": {
              "param": "AUTH.OTP_MAX_RESENDS",
              "mas": -1
            },
            "otp_segundos_desde_envio": {
              "param": "AUTH.OTP_RESEND_WAIT_SECONDS",
              "mas": 0
            },
            "otp_segundos_desde_agotamiento": {
              "param": "AUTH.OTP_COOLDOWN_SECONDS",
              "mas": 0
            }
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_verificacion_solicitada": false,
            "onb_l2_reenvio_solicitado": true,
            "onb_l2_nueva_emision_solicitada": false,
            "onb_l2_ciclo_agotado": false,
            "onb_l2_avance_etapa_otp": false,
            "onb_l2_celular_verificado_vigente": true,
            "onb_l2_correo_verificado_vigente": true,
            "onb_l2_aislamiento_canales": true,
            "onb_l2_integridad_contador_global": true,
            "onb_l2_integridad_contacto_cambiado": true,
            "onb_l2_controles_seguridad_otp_ok": true,
            "onb_l2_fallidos_celular_ventana": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_fallidos_correo_ventana": 0,
            "onb_l2_fallidos_globales": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_ventana_global_aplicada": {
              "param": "AUTH.OTP_GLOBAL_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l2_bloqueo_global_iniciado": false,
            "onb_l2_edad_bloqueo_global": {
              "param": "AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "otp_longitud_ingresada": {
              "param": "AUTH.OTP_LENGTH",
              "mas": 0
            },
            "otp_edad_minutos": {
              "param": "AUTH.OTP_EXPIRATION_MINUTES",
              "mas": -1
            },
            "otp_intentos_fallidos": {
              "param": "AUTH.OTP_MAX_ATTEMPTS",
              "mas": -1
            },
            "otp_reenvios_confirmados": {
              "param": "AUTH.OTP_MAX_RESENDS",
              "mas": 0
            },
            "otp_segundos_desde_envio": {
              "param": "AUTH.OTP_RESEND_WAIT_SECONDS",
              "mas": 0
            },
            "otp_segundos_desde_agotamiento": {
              "param": "AUTH.OTP_COOLDOWN_SECONDS",
              "mas": 0
            }
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_verificacion_solicitada": false,
            "onb_l2_reenvio_solicitado": true,
            "onb_l2_nueva_emision_solicitada": false,
            "onb_l2_ciclo_agotado": false,
            "onb_l2_avance_etapa_otp": false,
            "onb_l2_celular_verificado_vigente": true,
            "onb_l2_correo_verificado_vigente": true,
            "onb_l2_aislamiento_canales": true,
            "onb_l2_integridad_contador_global": true,
            "onb_l2_integridad_contacto_cambiado": true,
            "onb_l2_controles_seguridad_otp_ok": true,
            "onb_l2_fallidos_celular_ventana": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_fallidos_correo_ventana": 0,
            "onb_l2_fallidos_globales": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_ventana_global_aplicada": {
              "param": "AUTH.OTP_GLOBAL_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l2_bloqueo_global_iniciado": false,
            "onb_l2_edad_bloqueo_global": {
              "param": "AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "otp_longitud_ingresada": {
              "param": "AUTH.OTP_LENGTH",
              "mas": 0
            },
            "otp_edad_minutos": {
              "param": "AUTH.OTP_EXPIRATION_MINUTES",
              "mas": -1
            },
            "otp_intentos_fallidos": {
              "param": "AUTH.OTP_MAX_ATTEMPTS",
              "mas": -1
            },
            "otp_reenvios_confirmados": {
              "param": "AUTH.OTP_MAX_RESENDS",
              "mas": -1
            },
            "otp_segundos_desde_envio": {
              "param": "AUTH.OTP_RESEND_WAIT_SECONDS",
              "mas": -1
            },
            "otp_segundos_desde_agotamiento": {
              "param": "AUTH.OTP_COOLDOWN_SECONDS",
              "mas": 0
            }
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l2_verificacion_solicitada": false,
            "onb_l2_reenvio_solicitado": false,
            "onb_l2_nueva_emision_solicitada": true,
            "onb_l2_ciclo_agotado": true,
            "onb_l2_avance_etapa_otp": false,
            "onb_l2_celular_verificado_vigente": true,
            "onb_l2_correo_verificado_vigente": true,
            "onb_l2_aislamiento_canales": true,
            "onb_l2_integridad_contador_global": true,
            "onb_l2_integridad_contacto_cambiado": true,
            "onb_l2_controles_seguridad_otp_ok": true,
            "onb_l2_fallidos_celular_ventana": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_fallidos_correo_ventana": 0,
            "onb_l2_fallidos_globales": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_ventana_global_aplicada": {
              "param": "AUTH.OTP_GLOBAL_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l2_bloqueo_global_iniciado": false,
            "onb_l2_edad_bloqueo_global": {
              "param": "AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "otp_longitud_ingresada": {
              "param": "AUTH.OTP_LENGTH",
              "mas": 0
            },
            "otp_edad_minutos": {
              "param": "AUTH.OTP_EXPIRATION_MINUTES",
              "mas": -1
            },
            "otp_intentos_fallidos": {
              "param": "AUTH.OTP_MAX_ATTEMPTS",
              "mas": -1
            },
            "otp_reenvios_confirmados": {
              "param": "AUTH.OTP_MAX_RESENDS",
              "mas": -1
            },
            "otp_segundos_desde_envio": {
              "param": "AUTH.OTP_RESEND_WAIT_SECONDS",
              "mas": 0
            },
            "otp_segundos_desde_agotamiento": {
              "param": "AUTH.OTP_COOLDOWN_SECONDS",
              "mas": 0
            }
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_verificacion_solicitada": false,
            "onb_l2_reenvio_solicitado": false,
            "onb_l2_nueva_emision_solicitada": true,
            "onb_l2_ciclo_agotado": true,
            "onb_l2_avance_etapa_otp": false,
            "onb_l2_celular_verificado_vigente": true,
            "onb_l2_correo_verificado_vigente": true,
            "onb_l2_aislamiento_canales": true,
            "onb_l2_integridad_contador_global": true,
            "onb_l2_integridad_contacto_cambiado": true,
            "onb_l2_controles_seguridad_otp_ok": true,
            "onb_l2_fallidos_celular_ventana": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_fallidos_correo_ventana": 0,
            "onb_l2_fallidos_globales": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_ventana_global_aplicada": {
              "param": "AUTH.OTP_GLOBAL_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l2_bloqueo_global_iniciado": false,
            "onb_l2_edad_bloqueo_global": {
              "param": "AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "otp_longitud_ingresada": {
              "param": "AUTH.OTP_LENGTH",
              "mas": 0
            },
            "otp_edad_minutos": {
              "param": "AUTH.OTP_EXPIRATION_MINUTES",
              "mas": -1
            },
            "otp_intentos_fallidos": {
              "param": "AUTH.OTP_MAX_ATTEMPTS",
              "mas": -1
            },
            "otp_reenvios_confirmados": {
              "param": "AUTH.OTP_MAX_RESENDS",
              "mas": -1
            },
            "otp_segundos_desde_envio": {
              "param": "AUTH.OTP_RESEND_WAIT_SECONDS",
              "mas": 0
            },
            "otp_segundos_desde_agotamiento": {
              "param": "AUTH.OTP_COOLDOWN_SECONDS",
              "mas": -1
            }
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l2_verificacion_solicitada": false,
            "onb_l2_reenvio_solicitado": false,
            "onb_l2_nueva_emision_solicitada": false,
            "onb_l2_ciclo_agotado": false,
            "onb_l2_avance_etapa_otp": true,
            "onb_l2_celular_verificado_vigente": true,
            "onb_l2_correo_verificado_vigente": true,
            "onb_l2_aislamiento_canales": true,
            "onb_l2_integridad_contador_global": true,
            "onb_l2_integridad_contacto_cambiado": true,
            "onb_l2_controles_seguridad_otp_ok": true,
            "onb_l2_fallidos_celular_ventana": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_fallidos_correo_ventana": 0,
            "onb_l2_fallidos_globales": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_ventana_global_aplicada": {
              "param": "AUTH.OTP_GLOBAL_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l2_bloqueo_global_iniciado": false,
            "onb_l2_edad_bloqueo_global": {
              "param": "AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "otp_longitud_ingresada": {
              "param": "AUTH.OTP_LENGTH",
              "mas": 0
            },
            "otp_edad_minutos": {
              "param": "AUTH.OTP_EXPIRATION_MINUTES",
              "mas": -1
            },
            "otp_intentos_fallidos": {
              "param": "AUTH.OTP_MAX_ATTEMPTS",
              "mas": -1
            },
            "otp_reenvios_confirmados": {
              "param": "AUTH.OTP_MAX_RESENDS",
              "mas": -1
            },
            "otp_segundos_desde_envio": {
              "param": "AUTH.OTP_RESEND_WAIT_SECONDS",
              "mas": 0
            },
            "otp_segundos_desde_agotamiento": {
              "param": "AUTH.OTP_COOLDOWN_SECONDS",
              "mas": 0
            }
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_verificacion_solicitada": false,
            "onb_l2_reenvio_solicitado": false,
            "onb_l2_nueva_emision_solicitada": false,
            "onb_l2_ciclo_agotado": false,
            "onb_l2_avance_etapa_otp": true,
            "onb_l2_celular_verificado_vigente": true,
            "onb_l2_correo_verificado_vigente": false,
            "onb_l2_aislamiento_canales": true,
            "onb_l2_integridad_contador_global": true,
            "onb_l2_integridad_contacto_cambiado": true,
            "onb_l2_controles_seguridad_otp_ok": true,
            "onb_l2_fallidos_celular_ventana": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_fallidos_correo_ventana": 0,
            "onb_l2_fallidos_globales": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_ventana_global_aplicada": {
              "param": "AUTH.OTP_GLOBAL_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l2_bloqueo_global_iniciado": false,
            "onb_l2_edad_bloqueo_global": {
              "param": "AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "otp_longitud_ingresada": {
              "param": "AUTH.OTP_LENGTH",
              "mas": 0
            },
            "otp_edad_minutos": {
              "param": "AUTH.OTP_EXPIRATION_MINUTES",
              "mas": -1
            },
            "otp_intentos_fallidos": {
              "param": "AUTH.OTP_MAX_ATTEMPTS",
              "mas": -1
            },
            "otp_reenvios_confirmados": {
              "param": "AUTH.OTP_MAX_RESENDS",
              "mas": -1
            },
            "otp_segundos_desde_envio": {
              "param": "AUTH.OTP_RESEND_WAIT_SECONDS",
              "mas": 0
            },
            "otp_segundos_desde_agotamiento": {
              "param": "AUTH.OTP_COOLDOWN_SECONDS",
              "mas": 0
            }
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_verificacion_solicitada": false,
            "onb_l2_reenvio_solicitado": false,
            "onb_l2_nueva_emision_solicitada": false,
            "onb_l2_ciclo_agotado": false,
            "onb_l2_avance_etapa_otp": true,
            "onb_l2_celular_verificado_vigente": false,
            "onb_l2_correo_verificado_vigente": true,
            "onb_l2_aislamiento_canales": true,
            "onb_l2_integridad_contador_global": true,
            "onb_l2_integridad_contacto_cambiado": true,
            "onb_l2_controles_seguridad_otp_ok": true,
            "onb_l2_fallidos_celular_ventana": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_fallidos_correo_ventana": 0,
            "onb_l2_fallidos_globales": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_ventana_global_aplicada": {
              "param": "AUTH.OTP_GLOBAL_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l2_bloqueo_global_iniciado": false,
            "onb_l2_edad_bloqueo_global": {
              "param": "AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "otp_longitud_ingresada": {
              "param": "AUTH.OTP_LENGTH",
              "mas": 0
            },
            "otp_edad_minutos": {
              "param": "AUTH.OTP_EXPIRATION_MINUTES",
              "mas": -1
            },
            "otp_intentos_fallidos": {
              "param": "AUTH.OTP_MAX_ATTEMPTS",
              "mas": -1
            },
            "otp_reenvios_confirmados": {
              "param": "AUTH.OTP_MAX_RESENDS",
              "mas": -1
            },
            "otp_segundos_desde_envio": {
              "param": "AUTH.OTP_RESEND_WAIT_SECONDS",
              "mas": 0
            },
            "otp_segundos_desde_agotamiento": {
              "param": "AUTH.OTP_COOLDOWN_SECONDS",
              "mas": 0
            }
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_verificacion_solicitada": true,
            "onb_l2_reenvio_solicitado": false,
            "onb_l2_nueva_emision_solicitada": false,
            "onb_l2_ciclo_agotado": false,
            "onb_l2_avance_etapa_otp": false,
            "onb_l2_celular_verificado_vigente": true,
            "onb_l2_correo_verificado_vigente": true,
            "onb_l2_aislamiento_canales": false,
            "onb_l2_integridad_contador_global": true,
            "onb_l2_integridad_contacto_cambiado": true,
            "onb_l2_controles_seguridad_otp_ok": true,
            "onb_l2_fallidos_celular_ventana": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_fallidos_correo_ventana": 0,
            "onb_l2_fallidos_globales": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_ventana_global_aplicada": {
              "param": "AUTH.OTP_GLOBAL_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l2_bloqueo_global_iniciado": false,
            "onb_l2_edad_bloqueo_global": {
              "param": "AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "otp_longitud_ingresada": {
              "param": "AUTH.OTP_LENGTH",
              "mas": 0
            },
            "otp_edad_minutos": {
              "param": "AUTH.OTP_EXPIRATION_MINUTES",
              "mas": -1
            },
            "otp_intentos_fallidos": {
              "param": "AUTH.OTP_MAX_ATTEMPTS",
              "mas": -1
            },
            "otp_reenvios_confirmados": {
              "param": "AUTH.OTP_MAX_RESENDS",
              "mas": -1
            },
            "otp_segundos_desde_envio": {
              "param": "AUTH.OTP_RESEND_WAIT_SECONDS",
              "mas": 0
            },
            "otp_segundos_desde_agotamiento": {
              "param": "AUTH.OTP_COOLDOWN_SECONDS",
              "mas": 0
            }
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_verificacion_solicitada": true,
            "onb_l2_reenvio_solicitado": false,
            "onb_l2_nueva_emision_solicitada": false,
            "onb_l2_ciclo_agotado": false,
            "onb_l2_avance_etapa_otp": false,
            "onb_l2_celular_verificado_vigente": true,
            "onb_l2_correo_verificado_vigente": true,
            "onb_l2_aislamiento_canales": true,
            "onb_l2_integridad_contador_global": false,
            "onb_l2_integridad_contacto_cambiado": true,
            "onb_l2_controles_seguridad_otp_ok": true,
            "onb_l2_fallidos_celular_ventana": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_fallidos_correo_ventana": 0,
            "onb_l2_fallidos_globales": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_ventana_global_aplicada": {
              "param": "AUTH.OTP_GLOBAL_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l2_bloqueo_global_iniciado": false,
            "onb_l2_edad_bloqueo_global": {
              "param": "AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "otp_longitud_ingresada": {
              "param": "AUTH.OTP_LENGTH",
              "mas": 0
            },
            "otp_edad_minutos": {
              "param": "AUTH.OTP_EXPIRATION_MINUTES",
              "mas": -1
            },
            "otp_intentos_fallidos": {
              "param": "AUTH.OTP_MAX_ATTEMPTS",
              "mas": -1
            },
            "otp_reenvios_confirmados": {
              "param": "AUTH.OTP_MAX_RESENDS",
              "mas": -1
            },
            "otp_segundos_desde_envio": {
              "param": "AUTH.OTP_RESEND_WAIT_SECONDS",
              "mas": 0
            },
            "otp_segundos_desde_agotamiento": {
              "param": "AUTH.OTP_COOLDOWN_SECONDS",
              "mas": 0
            }
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_verificacion_solicitada": true,
            "onb_l2_reenvio_solicitado": false,
            "onb_l2_nueva_emision_solicitada": false,
            "onb_l2_ciclo_agotado": false,
            "onb_l2_avance_etapa_otp": false,
            "onb_l2_celular_verificado_vigente": true,
            "onb_l2_correo_verificado_vigente": true,
            "onb_l2_aislamiento_canales": true,
            "onb_l2_integridad_contador_global": true,
            "onb_l2_integridad_contacto_cambiado": false,
            "onb_l2_controles_seguridad_otp_ok": true,
            "onb_l2_fallidos_celular_ventana": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_fallidos_correo_ventana": 0,
            "onb_l2_fallidos_globales": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_ventana_global_aplicada": {
              "param": "AUTH.OTP_GLOBAL_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l2_bloqueo_global_iniciado": false,
            "onb_l2_edad_bloqueo_global": {
              "param": "AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "otp_longitud_ingresada": {
              "param": "AUTH.OTP_LENGTH",
              "mas": 0
            },
            "otp_edad_minutos": {
              "param": "AUTH.OTP_EXPIRATION_MINUTES",
              "mas": -1
            },
            "otp_intentos_fallidos": {
              "param": "AUTH.OTP_MAX_ATTEMPTS",
              "mas": -1
            },
            "otp_reenvios_confirmados": {
              "param": "AUTH.OTP_MAX_RESENDS",
              "mas": -1
            },
            "otp_segundos_desde_envio": {
              "param": "AUTH.OTP_RESEND_WAIT_SECONDS",
              "mas": 0
            },
            "otp_segundos_desde_agotamiento": {
              "param": "AUTH.OTP_COOLDOWN_SECONDS",
              "mas": 0
            }
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_verificacion_solicitada": true,
            "onb_l2_reenvio_solicitado": false,
            "onb_l2_nueva_emision_solicitada": false,
            "onb_l2_ciclo_agotado": false,
            "onb_l2_avance_etapa_otp": false,
            "onb_l2_celular_verificado_vigente": true,
            "onb_l2_correo_verificado_vigente": true,
            "onb_l2_aislamiento_canales": true,
            "onb_l2_integridad_contador_global": true,
            "onb_l2_integridad_contacto_cambiado": true,
            "onb_l2_controles_seguridad_otp_ok": false,
            "onb_l2_fallidos_celular_ventana": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_fallidos_correo_ventana": 0,
            "onb_l2_fallidos_globales": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_ventana_global_aplicada": {
              "param": "AUTH.OTP_GLOBAL_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l2_bloqueo_global_iniciado": false,
            "onb_l2_edad_bloqueo_global": {
              "param": "AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "otp_longitud_ingresada": {
              "param": "AUTH.OTP_LENGTH",
              "mas": 0
            },
            "otp_edad_minutos": {
              "param": "AUTH.OTP_EXPIRATION_MINUTES",
              "mas": -1
            },
            "otp_intentos_fallidos": {
              "param": "AUTH.OTP_MAX_ATTEMPTS",
              "mas": -1
            },
            "otp_reenvios_confirmados": {
              "param": "AUTH.OTP_MAX_RESENDS",
              "mas": -1
            },
            "otp_segundos_desde_envio": {
              "param": "AUTH.OTP_RESEND_WAIT_SECONDS",
              "mas": 0
            },
            "otp_segundos_desde_agotamiento": {
              "param": "AUTH.OTP_COOLDOWN_SECONDS",
              "mas": 0
            }
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_verificacion_solicitada": true,
            "onb_l2_reenvio_solicitado": false,
            "onb_l2_nueva_emision_solicitada": false,
            "onb_l2_ciclo_agotado": false,
            "onb_l2_avance_etapa_otp": false,
            "onb_l2_celular_verificado_vigente": true,
            "onb_l2_correo_verificado_vigente": true,
            "onb_l2_aislamiento_canales": true,
            "onb_l2_integridad_contador_global": true,
            "onb_l2_integridad_contacto_cambiado": true,
            "onb_l2_controles_seguridad_otp_ok": true,
            "onb_l2_fallidos_celular_ventana": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": 0
            },
            "onb_l2_fallidos_correo_ventana": 0,
            "onb_l2_fallidos_globales": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": 0
            },
            "onb_l2_ventana_global_aplicada": {
              "param": "AUTH.OTP_GLOBAL_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l2_bloqueo_global_iniciado": false,
            "onb_l2_edad_bloqueo_global": {
              "param": "AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "otp_longitud_ingresada": {
              "param": "AUTH.OTP_LENGTH",
              "mas": 0
            },
            "otp_edad_minutos": {
              "param": "AUTH.OTP_EXPIRATION_MINUTES",
              "mas": -1
            },
            "otp_intentos_fallidos": {
              "param": "AUTH.OTP_MAX_ATTEMPTS",
              "mas": -1
            },
            "otp_reenvios_confirmados": {
              "param": "AUTH.OTP_MAX_RESENDS",
              "mas": -1
            },
            "otp_segundos_desde_envio": {
              "param": "AUTH.OTP_RESEND_WAIT_SECONDS",
              "mas": 0
            },
            "otp_segundos_desde_agotamiento": {
              "param": "AUTH.OTP_COOLDOWN_SECONDS",
              "mas": 0
            }
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_verificacion_solicitada": true,
            "onb_l2_reenvio_solicitado": false,
            "onb_l2_nueva_emision_solicitada": false,
            "onb_l2_ciclo_agotado": false,
            "onb_l2_avance_etapa_otp": false,
            "onb_l2_celular_verificado_vigente": true,
            "onb_l2_correo_verificado_vigente": true,
            "onb_l2_aislamiento_canales": true,
            "onb_l2_integridad_contador_global": true,
            "onb_l2_integridad_contacto_cambiado": true,
            "onb_l2_controles_seguridad_otp_ok": true,
            "onb_l2_fallidos_celular_ventana": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": 1
            },
            "onb_l2_fallidos_correo_ventana": 0,
            "onb_l2_fallidos_globales": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": 1
            },
            "onb_l2_ventana_global_aplicada": {
              "param": "AUTH.OTP_GLOBAL_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l2_bloqueo_global_iniciado": false,
            "onb_l2_edad_bloqueo_global": {
              "param": "AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "otp_longitud_ingresada": {
              "param": "AUTH.OTP_LENGTH",
              "mas": 0
            },
            "otp_edad_minutos": {
              "param": "AUTH.OTP_EXPIRATION_MINUTES",
              "mas": -1
            },
            "otp_intentos_fallidos": {
              "param": "AUTH.OTP_MAX_ATTEMPTS",
              "mas": -1
            },
            "otp_reenvios_confirmados": {
              "param": "AUTH.OTP_MAX_RESENDS",
              "mas": -1
            },
            "otp_segundos_desde_envio": {
              "param": "AUTH.OTP_RESEND_WAIT_SECONDS",
              "mas": 0
            },
            "otp_segundos_desde_agotamiento": {
              "param": "AUTH.OTP_COOLDOWN_SECONDS",
              "mas": 0
            }
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_verificacion_solicitada": true,
            "onb_l2_reenvio_solicitado": false,
            "onb_l2_nueva_emision_solicitada": false,
            "onb_l2_ciclo_agotado": false,
            "onb_l2_avance_etapa_otp": false,
            "onb_l2_celular_verificado_vigente": true,
            "onb_l2_correo_verificado_vigente": true,
            "onb_l2_aislamiento_canales": true,
            "onb_l2_integridad_contador_global": true,
            "onb_l2_integridad_contacto_cambiado": true,
            "onb_l2_controles_seguridad_otp_ok": true,
            "onb_l2_fallidos_celular_ventana": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -5
            },
            "onb_l2_fallidos_correo_ventana": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -5
            },
            "onb_l2_fallidos_globales": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": 0
            },
            "onb_l2_ventana_global_aplicada": {
              "param": "AUTH.OTP_GLOBAL_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l2_bloqueo_global_iniciado": false,
            "onb_l2_edad_bloqueo_global": {
              "param": "AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "otp_longitud_ingresada": {
              "param": "AUTH.OTP_LENGTH",
              "mas": 0
            },
            "otp_edad_minutos": {
              "param": "AUTH.OTP_EXPIRATION_MINUTES",
              "mas": -1
            },
            "otp_intentos_fallidos": {
              "param": "AUTH.OTP_MAX_ATTEMPTS",
              "mas": -1
            },
            "otp_reenvios_confirmados": {
              "param": "AUTH.OTP_MAX_RESENDS",
              "mas": -1
            },
            "otp_segundos_desde_envio": {
              "param": "AUTH.OTP_RESEND_WAIT_SECONDS",
              "mas": 0
            },
            "otp_segundos_desde_agotamiento": {
              "param": "AUTH.OTP_COOLDOWN_SECONDS",
              "mas": 0
            }
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_verificacion_solicitada": true,
            "onb_l2_reenvio_solicitado": false,
            "onb_l2_nueva_emision_solicitada": false,
            "onb_l2_ciclo_agotado": false,
            "onb_l2_avance_etapa_otp": false,
            "onb_l2_celular_verificado_vigente": true,
            "onb_l2_correo_verificado_vigente": true,
            "onb_l2_aislamiento_canales": true,
            "onb_l2_integridad_contador_global": true,
            "onb_l2_integridad_contacto_cambiado": true,
            "onb_l2_controles_seguridad_otp_ok": true,
            "onb_l2_fallidos_celular_ventana": 0,
            "onb_l2_fallidos_correo_ventana": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": 0
            },
            "onb_l2_fallidos_globales": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": 0
            },
            "onb_l2_ventana_global_aplicada": {
              "param": "AUTH.OTP_GLOBAL_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l2_bloqueo_global_iniciado": false,
            "onb_l2_edad_bloqueo_global": {
              "param": "AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "otp_longitud_ingresada": {
              "param": "AUTH.OTP_LENGTH",
              "mas": 0
            },
            "otp_edad_minutos": {
              "param": "AUTH.OTP_EXPIRATION_MINUTES",
              "mas": -1
            },
            "otp_intentos_fallidos": {
              "param": "AUTH.OTP_MAX_ATTEMPTS",
              "mas": -1
            },
            "otp_reenvios_confirmados": {
              "param": "AUTH.OTP_MAX_RESENDS",
              "mas": -1
            },
            "otp_segundos_desde_envio": {
              "param": "AUTH.OTP_RESEND_WAIT_SECONDS",
              "mas": 0
            },
            "otp_segundos_desde_agotamiento": {
              "param": "AUTH.OTP_COOLDOWN_SECONDS",
              "mas": 0
            }
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_verificacion_solicitada": true,
            "onb_l2_reenvio_solicitado": false,
            "onb_l2_nueva_emision_solicitada": false,
            "onb_l2_ciclo_agotado": false,
            "onb_l2_avance_etapa_otp": false,
            "onb_l2_celular_verificado_vigente": true,
            "onb_l2_correo_verificado_vigente": true,
            "onb_l2_aislamiento_canales": true,
            "onb_l2_integridad_contador_global": true,
            "onb_l2_integridad_contacto_cambiado": true,
            "onb_l2_controles_seguridad_otp_ok": true,
            "onb_l2_fallidos_celular_ventana": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_fallidos_correo_ventana": 0,
            "onb_l2_fallidos_globales": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_ventana_global_aplicada": {
              "param": "AUTH.OTP_GLOBAL_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l2_bloqueo_global_iniciado": true,
            "onb_l2_edad_bloqueo_global": {
              "param": "AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES",
              "mas": -1
            },
            "otp_longitud_ingresada": {
              "param": "AUTH.OTP_LENGTH",
              "mas": 0
            },
            "otp_edad_minutos": {
              "param": "AUTH.OTP_EXPIRATION_MINUTES",
              "mas": -1
            },
            "otp_intentos_fallidos": {
              "param": "AUTH.OTP_MAX_ATTEMPTS",
              "mas": -1
            },
            "otp_reenvios_confirmados": {
              "param": "AUTH.OTP_MAX_RESENDS",
              "mas": -1
            },
            "otp_segundos_desde_envio": {
              "param": "AUTH.OTP_RESEND_WAIT_SECONDS",
              "mas": 0
            },
            "otp_segundos_desde_agotamiento": {
              "param": "AUTH.OTP_COOLDOWN_SECONDS",
              "mas": 0
            }
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l2_verificacion_solicitada": true,
            "onb_l2_reenvio_solicitado": false,
            "onb_l2_nueva_emision_solicitada": false,
            "onb_l2_ciclo_agotado": false,
            "onb_l2_avance_etapa_otp": false,
            "onb_l2_celular_verificado_vigente": true,
            "onb_l2_correo_verificado_vigente": true,
            "onb_l2_aislamiento_canales": true,
            "onb_l2_integridad_contador_global": true,
            "onb_l2_integridad_contacto_cambiado": true,
            "onb_l2_controles_seguridad_otp_ok": true,
            "onb_l2_fallidos_celular_ventana": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_fallidos_correo_ventana": 0,
            "onb_l2_fallidos_globales": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_ventana_global_aplicada": {
              "param": "AUTH.OTP_GLOBAL_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l2_bloqueo_global_iniciado": true,
            "onb_l2_edad_bloqueo_global": {
              "param": "AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "otp_longitud_ingresada": {
              "param": "AUTH.OTP_LENGTH",
              "mas": 0
            },
            "otp_edad_minutos": {
              "param": "AUTH.OTP_EXPIRATION_MINUTES",
              "mas": -1
            },
            "otp_intentos_fallidos": {
              "param": "AUTH.OTP_MAX_ATTEMPTS",
              "mas": -1
            },
            "otp_reenvios_confirmados": {
              "param": "AUTH.OTP_MAX_RESENDS",
              "mas": -1
            },
            "otp_segundos_desde_envio": {
              "param": "AUTH.OTP_RESEND_WAIT_SECONDS",
              "mas": 0
            },
            "otp_segundos_desde_agotamiento": {
              "param": "AUTH.OTP_COOLDOWN_SECONDS",
              "mas": 0
            }
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_verificacion_solicitada": true,
            "onb_l2_reenvio_solicitado": false,
            "onb_l2_nueva_emision_solicitada": false,
            "onb_l2_ciclo_agotado": false,
            "onb_l2_avance_etapa_otp": false,
            "onb_l2_celular_verificado_vigente": true,
            "onb_l2_correo_verificado_vigente": true,
            "onb_l2_aislamiento_canales": true,
            "onb_l2_integridad_contador_global": true,
            "onb_l2_integridad_contacto_cambiado": true,
            "onb_l2_controles_seguridad_otp_ok": true,
            "onb_l2_fallidos_celular_ventana": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_fallidos_correo_ventana": 0,
            "onb_l2_fallidos_globales": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_ventana_global_aplicada": {
              "param": "AUTH.OTP_GLOBAL_WINDOW_MINUTES",
              "mas": -1
            },
            "onb_l2_bloqueo_global_iniciado": false,
            "onb_l2_edad_bloqueo_global": {
              "param": "AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "otp_longitud_ingresada": {
              "param": "AUTH.OTP_LENGTH",
              "mas": 0
            },
            "otp_edad_minutos": {
              "param": "AUTH.OTP_EXPIRATION_MINUTES",
              "mas": -1
            },
            "otp_intentos_fallidos": {
              "param": "AUTH.OTP_MAX_ATTEMPTS",
              "mas": -1
            },
            "otp_reenvios_confirmados": {
              "param": "AUTH.OTP_MAX_RESENDS",
              "mas": -1
            },
            "otp_segundos_desde_envio": {
              "param": "AUTH.OTP_RESEND_WAIT_SECONDS",
              "mas": 0
            },
            "otp_segundos_desde_agotamiento": {
              "param": "AUTH.OTP_COOLDOWN_SECONDS",
              "mas": 0
            }
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l2_verificacion_solicitada": true,
            "onb_l2_reenvio_solicitado": false,
            "onb_l2_nueva_emision_solicitada": false,
            "onb_l2_ciclo_agotado": false,
            "onb_l2_avance_etapa_otp": false,
            "onb_l2_celular_verificado_vigente": true,
            "onb_l2_correo_verificado_vigente": true,
            "onb_l2_aislamiento_canales": true,
            "onb_l2_integridad_contador_global": true,
            "onb_l2_integridad_contacto_cambiado": true,
            "onb_l2_controles_seguridad_otp_ok": true,
            "onb_l2_fallidos_celular_ventana": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": -1
            },
            "onb_l2_fallidos_correo_ventana": 0,
            "onb_l2_fallidos_globales": {
              "param": "AUTH.OTP_GLOBAL_MAX_FAILED_ATTEMPTS",
              "mas": 0
            },
            "onb_l2_ventana_global_aplicada": {
              "param": "AUTH.OTP_GLOBAL_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l2_bloqueo_global_iniciado": false,
            "onb_l2_edad_bloqueo_global": {
              "param": "AUTH.OTP_GLOBAL_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "otp_longitud_ingresada": {
              "param": "AUTH.OTP_LENGTH",
              "mas": 0
            },
            "otp_edad_minutos": {
              "param": "AUTH.OTP_EXPIRATION_MINUTES",
              "mas": -1
            },
            "otp_intentos_fallidos": {
              "param": "AUTH.OTP_MAX_ATTEMPTS",
              "mas": -1
            },
            "otp_reenvios_confirmados": {
              "param": "AUTH.OTP_MAX_RESENDS",
              "mas": -1
            },
            "otp_segundos_desde_envio": {
              "param": "AUTH.OTP_RESEND_WAIT_SECONDS",
              "mas": 0
            },
            "otp_segundos_desde_agotamiento": {
              "param": "AUTH.OTP_COOLDOWN_SECONDS",
              "mas": 0
            }
          },
          "esperado": true
        }
      ]
    }
  }
]$pack$::jsonb; p jsonb; a jsonb; ans jsonb; cd text; t record; n int:=0; vectors int:=0;
BEGIN
 FOR p IN SELECT value FROM jsonb_array_elements(packs) LOOP
  a:=p->'paquete'; cd:=p->>'codigo';
  ans:=saly.nucleo_regla_proponer_v1(a,true);
  IF ans->>'resultado' IS DISTINCT FROM 'CANDIDATA' OR (ans->>'version')::int IS DISTINCT FROM 1 THEN RAISE EXCEPTION 'ONB_L2_PROPOSAL_FAIL % %',cd,ans; END IF;
  IF NOT EXISTS(SELECT 1 FROM saly.nucleo_regla_versiones WHERE regla=cd AND version=1 AND estado='CANDIDATA' AND condicion=a->'condicion' AND efecto=a->>'efecto') THEN RAISE EXCEPTION 'ONB_L2_STATE_FAIL %',cd; END IF;
  FOR t IN SELECT entrada,esperado FROM saly.nucleo_regla_pruebas WHERE regla=cd AND version=1 LOOP
   IF saly.nucleo_eval_v1(a->'condicion',t.entrada) IS DISTINCT FROM t.esperado THEN RAISE EXCEPTION 'ONB_L2_VECTOR_FAIL %',cd; END IF;
   vectors:=vectors+1;
  END LOOP;
  IF NOT EXISTS(SELECT 1 FROM saly.nucleo_aplicaciones WHERE regla=cd AND nodo='ONBOARDING' AND modo='SOLO_AQUI') THEN RAISE EXCEPTION 'ONB_L2_APPLICATION_FAIL %',cd; END IF;
  n:=n+1;
 END LOOP;
 IF n<>2 OR vectors<>42 THEN RAISE EXCEPTION 'ONB_L2_COUNT_FAIL % %',n,vectors; END IF;
 RAISE NOTICE 'ONB_L2_CANDIDATAS % VECTORES %',n,vectors;
END $onb$;
COMMIT;
