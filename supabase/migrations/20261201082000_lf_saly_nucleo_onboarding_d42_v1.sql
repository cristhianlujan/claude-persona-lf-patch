-- D-42: dos candidatas nuevas y un parámetro inicial DECIMAL USD/validación.
-- Sin DDL, proveedores inventados, tarifas contractuales, juicio, publicación ni ejecución.
BEGIN;
DO $pre$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM saly.nucleo_nodos WHERE codigo='ONBOARDING' AND padre='EMPRESAS' AND nivel='MODULO') OR NOT EXISTS(SELECT 1 FROM saly.nucleo_familias WHERE codigo='ONBOARDING') THEN RAISE EXCEPTION 'ONB_D42_PRECONDITION'; END IF;
 IF NOT EXISTS(SELECT 1 FROM saly.nucleo_regla_versiones WHERE regla='SALY-ONB-020' AND estado='CANDIDATA' AND version=2) THEN RAISE EXCEPTION 'ONB_D42_GATE_PREDECESSOR_MISSING'; END IF;
 IF EXISTS(SELECT 1 FROM saly.config_global WHERE scope='BIOMETRIA' AND config_key='VALIDATION_COST_USD_DEFAULT') THEN RAISE EXCEPTION 'ONB_D42_CONFIG_COLLISION'; END IF;
END $pre$;
INSERT INTO saly.config_global(scope,config_key,config_value,value_type,value_status,description) VALUES('BIOMETRIA','VALIDATION_COST_USD_DEFAULT','1.01','DECIMAL','REAL','D-42: valor inicial USD por validación biométrica para estimación/alta de tarifa. Tarifa específica por proveedor en BIOMETRIA.VALIDATION_COST_USD_PROVIDER.<CODIGO_CANONICO>, con vigencia y evidencia contractual. No acredita tarifa de proveedor ni autoriza gasto.');
INSERT INTO saly.nucleo_autoridades(codigo,tipo,descripcion) VALUES('ONB-D42','DECISION_DUENO','D-42 de 2026-11-30, orden 01/12/2026 03:17 Lima: ONB-029 bloqueo producción/no desarrollo y ONB-049 orden existente y costo inicial USD por validación configurable por proveedor.');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_d42_consentimiento_texto_aprobado','boolean','ninguna','Existe texto definitivo de consentimiento obligatorio aplicable con capítulo biométrico, versión vigente y aprobación Legal acreditada; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_d42_consentimiento_texto_aprobado','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_d42_validacion_o_estimacion','boolean','ninguna','Se planifica o ejecuta validación biométrica o se calcula su costo; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_d42_validacion_o_estimacion','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_d42_orden_pasos_respetado','boolean','ninguna','Se respeta orden de pasos y ruta de identidad aprobados en 003/018/019/053, sin saltar controles ni resolver precedencia extranjera pendiente; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_d42_orden_pasos_respetado','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_d42_proveedor_configurado','boolean','ninguna','Existe proveedor identificado y tarifa específica vigente REAL, no negativa, USD por validación, homologada desde contrato autorizado; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_d42_proveedor_configurado','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_d42_estimacion_inicial','boolean','ninguna','Costo utilizado exclusivamente en estimación inicial sin compromiso contractual ni ejecución, si aún no hay tarifa específica homologada; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_d42_estimacion_inicial','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_d42_costo_aplicado_usd','numeric','cantidad','Importe aplicado o estimado en dólares estadounidenses por validación biométrica; cantidad decimal USD, nunca soles; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_d42_costo_aplicado_usd','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_d42_costo_proveedor_usd','numeric','cantidad','Tarifa específica resuelta de configuración por proveedor en USD por validación; cero auxiliar cuando no existe proveedor homologado; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_d42_costo_proveedor_usd','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_d42_ejecucion_autorizada','boolean','ninguna','Operación efectiva cuenta con proveedor, contrato, condiciones de cobro y autorización vigentes; verdadero auxiliar si solo estima; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_d42_ejecucion_autorizada','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_d42_validacion_efectiva','boolean','ninguna','Se pretende ejecutar una validación con cargo o comprometer gasto; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_d42_validacion_efectiva','CURADO');
INSERT INTO saly.nucleo_parametros(scope,config_key,hecho,minimo,maximo,dueno) VALUES('BIOMETRIA','VALIDATION_COST_USD_DEFAULT','onb_d42_costo_aplicado_usd',NULL,NULL,'PRODUCTO');
DO $onb$
DECLARE packs jsonb := $pack$[
  {
    "codigo": "SALY-ONB-029",
    "fuente": "31_Homologacion_Evidencia_Legal_SALY § ONB-029 y conformidad vigente; 13; D-42",
    "paquete": {
      "tipo": "NUEVA",
      "codigo": "SALY-ONB-029",
      "clave": "onb_estado_texto_legal_consentimiento",
      "familia": "ONBOARDING",
      "naturaleza": "DEFINICION",
      "clase": "BACKEND",
      "alcance": "ONBOARDING",
      "modo": "SOLO_AQUI",
      "dueno": "PRODUCTO",
      "titulo": "Estado de aprobación del texto legal de consentimiento",
      "descripcion": "Definir el estado PENDIENTE del texto legal obligatorio de consentimiento mientras no conste aprobación definitiva y vigente de Legal, incluida versión con capítulo biométrico. D-42 cierra la decisión funcional: pendiente bloquea producción, no desarrollo aislado; ONB-020 es el control ejecutable del bloqueo, sin duplicarlo. Mantener separación de consentimientos y documentos conforme 019/043/050 y distribución aprobada en doc.31. Dependencia Legal ONB-029-L01: textos y versiones definitivos, sin presumir aprobación jurídica ni habilitar producción. La admisión de esta definición no resuelve el texto pendiente.",
      "efecto": "DEFINIR",
      "autoridad": "ONB-D42",
      "impacto": "REVISAR",
      "origen": {
        "tipo": "CHAT",
        "ref": "31_Homologacion_Evidencia_Legal_SALY § ONB-029 y conformidad vigente; 13; D-42; D-42 dueño 2026-11-30, orden 2026-12-01 03:17 Lima",
        "solicitante": "DUENO via Claude"
      },
      "condicion": {
        "op": "=",
        "izq": {
          "hecho": "onb_d42_consentimiento_texto_aprobado"
        },
        "der": {
          "lit": false
        }
      },
      "pruebas": [
        {
          "casuistica": "VALOR_TIPICO",
          "entrada": {
            "onb_d42_consentimiento_texto_aprobado": false
          },
          "esperado": true
        },
        {
          "casuistica": "VALOR_BORDE",
          "entrada": {
            "onb_d42_consentimiento_texto_aprobado": true
          },
          "esperado": false
        }
      ]
    }
  },
  {
    "codigo": "SALY-ONB-049",
    "fuente": "34_Homologacion_Orden_Costo_Biometria; 13 paso 6; D-42",
    "paquete": {
      "tipo": "NUEVA",
      "codigo": "SALY-ONB-049",
      "clave": "onb_orden_costo_biometria",
      "familia": "ONBOARDING",
      "naturaleza": "CONDUCTA",
      "clase": "BACKEND",
      "alcance": "ONBOARDING",
      "modo": "SOLO_AQUI",
      "dueno": "PRODUCTO",
      "titulo": "Orden de validación biométrica y costo por proveedor",
      "descripcion": "D-42: respetar el orden ya aprobado de pasos de onboarding, incluida identidad paso 6, consentimiento previo y rutas 003/018/019/053; no reordenar por costo ni saltar controles. Costo por validación configurable por proveedor, en USD, sin fijar valores en regla. Referencia inicial BIOMETRIA.VALIDATION_COST_USD_DEFAULT para estimación y alta de tarifa, no tarifa contractual ni autorización de gasto; cada proveedor resuelve tarifa propia vigente REAL de config_global BIOMETRIA.VALIDATION_COST_USD_PROVIDER.<CODIGO_CANONICO>, con proveedor/contrato habilitados. Sin configuración específica verificada no ejecutar validación facturable; estimación inicial puede usar parámetro base. Bloquear costo no correspondiente, orden incorrecto, falta de contrato/autorización o valor inválido. Pendiente ONB-049-T01: catálogo/código de proveedor y binding de resolución de tarifa por proveedor, condiciones facturables, contratos y pruebas. No seleccionar proveedor, cambiar precedencia residual extranjera, autorizar gasto ni habilitar producción.",
      "efecto": "BLOQUEAR",
      "autoridad": "ONB-D42",
      "impacto": "REVISAR",
      "origen": {
        "tipo": "CHAT",
        "ref": "34_Homologacion_Orden_Costo_Biometria; 13 paso 6; D-42; D-42 dueño 2026-11-30, orden 2026-12-01 03:17 Lima",
        "solicitante": "DUENO via Claude"
      },
      "condicion": {
        "op": "y",
        "izq": {
          "op": "=",
          "izq": {
            "hecho": "onb_d42_validacion_o_estimacion"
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
                    "hecho": "onb_d42_orden_pasos_respetado"
                  },
                  "der": {
                    "lit": false
                  }
                },
                "der": {
                  "op": "<",
                  "izq": {
                    "hecho": "onb_d42_costo_aplicado_usd"
                  },
                  "der": {
                    "lit": 0
                  }
                }
              },
              "der": {
                "op": "y",
                "izq": {
                  "op": "=",
                  "izq": {
                    "hecho": "onb_d42_proveedor_configurado"
                  },
                  "der": {
                    "lit": true
                  }
                },
                "der": {
                  "op": "o",
                  "izq": {
                    "op": "<",
                    "izq": {
                      "hecho": "onb_d42_costo_proveedor_usd"
                    },
                    "der": {
                      "lit": 0
                    }
                  },
                  "der": {
                    "op": "!=",
                    "izq": {
                      "hecho": "onb_d42_costo_aplicado_usd"
                    },
                    "der": {
                      "hecho": "onb_d42_costo_proveedor_usd"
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
                  "hecho": "onb_d42_proveedor_configurado"
                },
                "der": {
                  "lit": false
                }
              },
              "der": {
                "op": "o",
                "izq": {
                  "op": "o",
                  "izq": {
                    "op": "=",
                    "izq": {
                      "hecho": "onb_d42_estimacion_inicial"
                    },
                    "der": {
                      "lit": false
                    }
                  },
                  "der": {
                    "op": "=",
                    "izq": {
                      "hecho": "onb_d42_validacion_efectiva"
                    },
                    "der": {
                      "lit": true
                    }
                  }
                },
                "der": {
                  "op": "!=",
                  "izq": {
                    "hecho": "onb_d42_costo_aplicado_usd"
                  },
                  "der": {
                    "param": "BIOMETRIA.VALIDATION_COST_USD_DEFAULT"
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
                "hecho": "onb_d42_validacion_efectiva"
              },
              "der": {
                "lit": true
              }
            },
            "der": {
              "op": "=",
              "izq": {
                "hecho": "onb_d42_ejecucion_autorizada"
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
            "onb_d42_validacion_o_estimacion": true,
            "onb_d42_orden_pasos_respetado": true,
            "onb_d42_proveedor_configurado": false,
            "onb_d42_estimacion_inicial": true,
            "onb_d42_costo_aplicado_usd": {
              "param": "BIOMETRIA.VALIDATION_COST_USD_DEFAULT",
              "mas": 0
            },
            "onb_d42_costo_proveedor_usd": 0,
            "onb_d42_ejecucion_autorizada": true,
            "onb_d42_validacion_efectiva": false
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_d42_validacion_o_estimacion": true,
            "onb_d42_orden_pasos_respetado": false,
            "onb_d42_proveedor_configurado": false,
            "onb_d42_estimacion_inicial": true,
            "onb_d42_costo_aplicado_usd": {
              "param": "BIOMETRIA.VALIDATION_COST_USD_DEFAULT",
              "mas": 0
            },
            "onb_d42_costo_proveedor_usd": 0,
            "onb_d42_ejecucion_autorizada": true,
            "onb_d42_validacion_efectiva": false
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_d42_validacion_o_estimacion": true,
            "onb_d42_orden_pasos_respetado": true,
            "onb_d42_proveedor_configurado": false,
            "onb_d42_estimacion_inicial": true,
            "onb_d42_costo_aplicado_usd": {
              "param": "BIOMETRIA.VALIDATION_COST_USD_DEFAULT",
              "mas": 0.01
            },
            "onb_d42_costo_proveedor_usd": 0,
            "onb_d42_ejecucion_autorizada": true,
            "onb_d42_validacion_efectiva": false
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_d42_validacion_o_estimacion": true,
            "onb_d42_orden_pasos_respetado": true,
            "onb_d42_proveedor_configurado": false,
            "onb_d42_estimacion_inicial": false,
            "onb_d42_costo_aplicado_usd": {
              "param": "BIOMETRIA.VALIDATION_COST_USD_DEFAULT",
              "mas": 0
            },
            "onb_d42_costo_proveedor_usd": 0,
            "onb_d42_ejecucion_autorizada": true,
            "onb_d42_validacion_efectiva": false
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_d42_validacion_o_estimacion": true,
            "onb_d42_orden_pasos_respetado": true,
            "onb_d42_proveedor_configurado": false,
            "onb_d42_estimacion_inicial": true,
            "onb_d42_costo_aplicado_usd": {
              "param": "BIOMETRIA.VALIDATION_COST_USD_DEFAULT",
              "mas": 0
            },
            "onb_d42_costo_proveedor_usd": 0,
            "onb_d42_ejecucion_autorizada": true,
            "onb_d42_validacion_efectiva": true
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_d42_validacion_o_estimacion": true,
            "onb_d42_orden_pasos_respetado": true,
            "onb_d42_proveedor_configurado": true,
            "onb_d42_estimacion_inicial": false,
            "onb_d42_costo_aplicado_usd": {
              "param": "BIOMETRIA.VALIDATION_COST_USD_DEFAULT",
              "mas": 0.25
            },
            "onb_d42_costo_proveedor_usd": {
              "param": "BIOMETRIA.VALIDATION_COST_USD_DEFAULT",
              "mas": 0.25
            },
            "onb_d42_ejecucion_autorizada": true,
            "onb_d42_validacion_efectiva": true
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_d42_validacion_o_estimacion": true,
            "onb_d42_orden_pasos_respetado": true,
            "onb_d42_proveedor_configurado": true,
            "onb_d42_estimacion_inicial": false,
            "onb_d42_costo_aplicado_usd": {
              "param": "BIOMETRIA.VALIDATION_COST_USD_DEFAULT",
              "mas": 0
            },
            "onb_d42_costo_proveedor_usd": {
              "param": "BIOMETRIA.VALIDATION_COST_USD_DEFAULT",
              "mas": 0.25
            },
            "onb_d42_ejecucion_autorizada": true,
            "onb_d42_validacion_efectiva": true
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_d42_validacion_o_estimacion": true,
            "onb_d42_orden_pasos_respetado": true,
            "onb_d42_proveedor_configurado": true,
            "onb_d42_estimacion_inicial": false,
            "onb_d42_costo_aplicado_usd": {
              "param": "BIOMETRIA.VALIDATION_COST_USD_DEFAULT",
              "mas": 0.25
            },
            "onb_d42_costo_proveedor_usd": {
              "param": "BIOMETRIA.VALIDATION_COST_USD_DEFAULT",
              "mas": 0.25
            },
            "onb_d42_ejecucion_autorizada": false,
            "onb_d42_validacion_efectiva": true
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_d42_validacion_o_estimacion": true,
            "onb_d42_orden_pasos_respetado": true,
            "onb_d42_proveedor_configurado": true,
            "onb_d42_estimacion_inicial": false,
            "onb_d42_costo_aplicado_usd": 0,
            "onb_d42_costo_proveedor_usd": 0,
            "onb_d42_ejecucion_autorizada": true,
            "onb_d42_validacion_efectiva": true
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_d42_validacion_o_estimacion": true,
            "onb_d42_orden_pasos_respetado": true,
            "onb_d42_proveedor_configurado": true,
            "onb_d42_estimacion_inicial": false,
            "onb_d42_costo_aplicado_usd": {
              "param": "BIOMETRIA.VALIDATION_COST_USD_DEFAULT",
              "mas": -2
            },
            "onb_d42_costo_proveedor_usd": {
              "param": "BIOMETRIA.VALIDATION_COST_USD_DEFAULT",
              "mas": -2
            },
            "onb_d42_ejecucion_autorizada": true,
            "onb_d42_validacion_efectiva": true
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_d42_validacion_o_estimacion": false,
            "onb_d42_orden_pasos_respetado": false,
            "onb_d42_proveedor_configurado": false,
            "onb_d42_estimacion_inicial": true,
            "onb_d42_costo_aplicado_usd": {
              "param": "BIOMETRIA.VALIDATION_COST_USD_DEFAULT",
              "mas": 0
            },
            "onb_d42_costo_proveedor_usd": 0,
            "onb_d42_ejecucion_autorizada": true,
            "onb_d42_validacion_efectiva": false
          },
          "esperado": false
        }
      ]
    }
  }
]$pack$::jsonb; p jsonb; a jsonb; ans jsonb; cd text; t record; n int:=0; vectors int:=0;
BEGIN
 IF saly.nucleo_param_valor_v1('BIOMETRIA.VALIDATION_COST_USD_DEFAULT') IS DISTINCT FROM '1.01' OR NOT EXISTS(SELECT 1 FROM saly.config_global WHERE scope='BIOMETRIA' AND config_key='VALIDATION_COST_USD_DEFAULT' AND value_type='DECIMAL' AND value_status='REAL' AND config_value='1.01') THEN RAISE EXCEPTION 'ONB_D42_PARAM_READBACK_FAIL'; END IF;
 FOR p IN SELECT value FROM jsonb_array_elements(packs) LOOP
  a:=p->'paquete'; cd:=p->>'codigo';
  ans:=saly.nucleo_regla_proponer_v1(a,true);
  IF ans->>'resultado' IS DISTINCT FROM 'CANDIDATA' OR (ans->>'version')::int IS DISTINCT FROM 1 THEN RAISE EXCEPTION 'ONB_D42_PROPOSAL_FAIL % %',cd,ans; END IF;
  IF NOT EXISTS(SELECT 1 FROM saly.nucleo_regla_versiones WHERE regla=cd AND version=1 AND estado='CANDIDATA' AND condicion=a->'condicion' AND efecto=a->>'efecto') THEN RAISE EXCEPTION 'ONB_D42_STATE_FAIL %',cd; END IF;
  FOR t IN SELECT entrada,esperado FROM saly.nucleo_regla_pruebas WHERE regla=cd AND version=1 LOOP
   IF saly.nucleo_eval_v1(a->'condicion',t.entrada) IS DISTINCT FROM t.esperado THEN RAISE EXCEPTION 'ONB_D42_VECTOR_FAIL %',cd; END IF;
   vectors:=vectors+1;
  END LOOP;
  IF NOT EXISTS(SELECT 1 FROM saly.nucleo_aplicaciones WHERE regla=cd AND nodo='ONBOARDING' AND modo='SOLO_AQUI') THEN RAISE EXCEPTION 'ONB_D42_APPLICATION_FAIL %',cd; END IF;
  RAISE NOTICE 'ONB_D42_HASH % %',cd,saly.nucleo_hash_paquete_v1(cd,1);
  n:=n+1;
 END LOOP;
 IF n<>2 OR vectors<>13 THEN RAISE EXCEPTION 'ONB_D42_COUNT_FAIL % %',n,vectors; END IF;
 RAISE NOTICE 'ONB_D42_CANDIDATAS % VECTORES % PARAM 1',n,vectors;
END $onb$;
COMMIT;
