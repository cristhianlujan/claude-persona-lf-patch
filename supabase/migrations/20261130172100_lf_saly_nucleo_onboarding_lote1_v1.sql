-- SALY ONB lote 1: 5 NUEVA, 2 REVISION; JSON y vectores incorporados.
-- Sin DDL, cambios de config_global, publicación, juicios ni activación runtime.
BEGIN;
DO $pre$ DECLARE k text; BEGIN
 IF NOT EXISTS(SELECT 1 FROM saly.nucleo_nodos WHERE codigo='ONBOARDING' AND padre='EMPRESAS' AND nivel='MODULO') OR NOT EXISTS(SELECT 1 FROM saly.nucleo_familias WHERE codigo='ONBOARDING') THEN RAISE EXCEPTION 'ONB_L1_PRECONDITION'; END IF;
 FOREACH k IN ARRAY ARRAY['VALIDACION.CE_MIN_LENGTH','VALIDACION.CE_MAX_LENGTH','VALIDACION.PASSPORT_MIN_LENGTH','VALIDACION.PASSPORT_MAX_LENGTH','VALIDACION.EMAIL_MAX_LENGTH','AUTH.ONBOARDING_DEVICE_MAX_QUERIES','AUTH.ONBOARDING_DEVICE_WINDOW_MINUTES','AUTH.ONBOARDING_DEVICE_BLOCK_DURATION_MINUTES'] LOOP
  IF NOT EXISTS(SELECT 1 FROM (SELECT value_type,value_status,config_value FROM saly.config_global WHERE scope||'.'||config_key=k AND valid_from<=now() ORDER BY valid_from DESC LIMIT 1) g WHERE value_type='INTEGER' AND value_status='REAL' AND config_value ~ '^[1-9][0-9]*$') THEN RAISE EXCEPTION 'ONB_L1_PARAM_INVALID %',k; END IF;
 END LOOP;
END $pre$;
INSERT INTO saly.nucleo_autoridades(codigo,tipo,descripcion) VALUES('ONB-20261130-L1','DECISION_DUENO','Conformidades documentales 03, 12, 27, 28, 29; orden lote 1 30/11/2026 12:06 Lima');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_datos_continuar','boolean','ninguna','Se solicita Continuar en Datos personales; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_datos_continuar','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_ruta_nacional','boolean','ninguna','Ruta nacional ordinaria; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_ruta_nacional','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_dni_empresa_cargado','boolean','ninguna','DNI nacional cargado por la empresa; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_dni_empresa_cargado','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_documento_digitado','boolean','ninguna','Documento seleccionado digitado por colaborador; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_documento_digitado','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_consulta_elegibilidad_realizada','boolean','ninguna','Consulta de elegibilidad realizada en base de colaboradores antes del avance, tras controles previos 039/057; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_consulta_elegibilidad_realizada','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_avance_datos_personales','boolean','ninguna','Se intenta autorizar avance desde Datos personales; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_avance_datos_personales','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_colaborador_activo_elegible','boolean','ninguna','Documento corresponde a colaborador previamente cargado y ACTIVO elegible; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_colaborador_activo_elegible','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_respuesta_no_reveladora','boolean','ninguna','Respuesta de inelegibilidad genérica no revela existencia ni causa; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_respuesta_no_reveladora','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_consulta_causa_baja','boolean','ninguna','La mera consulta de elegibilidad genera baja laboral; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_consulta_causa_baja','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_operacion_dato','boolean','ninguna','Captura, lectura de precarga o edición de campo de onboarding; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_operacion_dato','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_fuente_campo_autorizada','boolean','ninguna','Procedencia conforme matriz 28: empresa/colaborador para documento, fuente identidad para nombres y nacimiento, colaborador para contacto y cuenta, RRHH para laboral; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_fuente_campo_autorizada','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_edicion_campo_autorizada','boolean','ninguna','Campo editable por actor autorizado según matriz 28; contacto requiere revalidación y cuenta consume 044; no edición libre de identidad o laboral; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_edicion_campo_autorizada','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_exposicion_preautorizacion','boolean','ninguna','Se exponen datos precargados de RRHH o identidad antes de acreditar acceso autorizado; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_exposicion_preautorizacion','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_validacion_campo_solicitada','boolean','ninguna','Se solicita aceptar datos o avanzar tras validar campo aplicable; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_validacion_campo_solicitada','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_validaciones_vigentes_ok','boolean','ninguna','Backend verifica obligatoriedad, formato, catálogo y demás validaciones aplicables centralizadas, coherentes con frontend; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_validaciones_vigentes_ok','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_campo_ce','boolean','ninguna','Campo documento CE aplicable; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_campo_ce','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_campo_pasaporte','boolean','ninguna','Campo documento pasaporte aplicable; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_campo_pasaporte','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_campo_correo','boolean','ninguna','Campo correo aplicable; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_campo_correo','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_respuesta_validacion_segura','boolean','ninguna','Respuesta de validación conforme catálogo, inline accesible si campo inválido, sin revelar secretos; conserva datos válidos cuando seguro; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_respuesta_validacion_segura','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_operacion_contacto','boolean','ninguna','Validación o cambio de contacto o presentación de selector de país; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_operacion_contacto','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_celular_aplicable','boolean','ninguna','Se valida celular o se prepara emisión OTP celular; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_celular_aplicable','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_pais_catalogo_habilitado','boolean','ninguna','País seleccionado habilitado en catálogo SALY vigente, configuración completa; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_pais_catalogo_habilitado','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_celular_formato_catalogo_ok','boolean','ninguna','Celular obligatorio, formato y normalización según prefijo, longitud y patrón de catálogo vigente, no país por defecto; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_celular_formato_catalogo_ok','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_selector_pais_coherente','boolean','ninguna','Cuando se muestra selector, bandera ISO2, prefijo y etiqueta accesible coherentes con catálogo; prioridad vigente; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_selector_pais_coherente','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_contacto_cambiado','boolean','ninguna','Cambio de país/número celular o correo; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_contacto_cambiado','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_canal_cambiado_revalidacion','boolean','ninguna','Se invalida evidencia del canal modificado y exige OTP nuevo; conserva evidencia vigente del otro y límites globales; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_canal_cambiado_revalidacion','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_control_dispositivo_obligatorio','boolean','ninguna','El diseño aplica control de frecuencia de elegibilidad por dispositivo como principal y señales IP/documento complementarias, sin bloquear individualmente por IP sola; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_control_dispositivo_obligatorio','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_dispositivo_confiable','boolean','ninguna','Identidad de dispositivo comprobada de forma confiable; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_dispositivo_confiable','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_consultas_dispositivo_ventana','integer','veces','Solicitudes lógicas nuevas admitidas del dispositivo en ventana vigente, deduplicadas independientemente de documento o resultado; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_consultas_dispositivo_ventana','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_ventana_dispositivo_aplicada','integer','minutos','Ventana móvil aplicada al contador de consultas por dispositivo; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_ventana_dispositivo_aplicada','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_bloqueo_dispositivo_iniciado','boolean','ninguna','Existe bloqueo por umbral iniciado previamente para el dispositivo; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_bloqueo_dispositivo_iniciado','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_bloqueo_dispositivo_edad','integer','minutos','Minutos transcurridos desde inicio del bloqueo de dispositivo, cero si no existe; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_bloqueo_dispositivo_edad','CURADO');
INSERT INTO saly.nucleo_hechos(codigo,tipo_dato,unidad,descripcion) VALUES('onb_l1_control_dispositivo_integro','boolean','ninguna','Contador atómico, no reset por documento/reinicio/reinstalación, no extensión por solicitudes rechazadas; reevaluación de seguridad y ventana tras vencimiento, respuesta genérica sin baja ni consumo OTP/match; hecho lógico, binding runtime pendiente.');
INSERT INTO saly.nucleo_familia_vocabulario(familia,hecho,origen) VALUES('ONBOARDING','onb_l1_control_dispositivo_integro','CURADO');
INSERT INTO saly.nucleo_parametros(scope,config_key,hecho,minimo,maximo,dueno) VALUES('AUTH','ONBOARDING_DEVICE_MAX_QUERIES','onb_l1_consultas_dispositivo_ventana',NULL,NULL,'PRODUCTO');
INSERT INTO saly.nucleo_parametros(scope,config_key,hecho,minimo,maximo,dueno) VALUES('AUTH','ONBOARDING_DEVICE_WINDOW_MINUTES','onb_l1_ventana_dispositivo_aplicada',NULL,NULL,'PRODUCTO');
INSERT INTO saly.nucleo_parametros(scope,config_key,hecho,minimo,maximo,dueno) VALUES('AUTH','ONBOARDING_DEVICE_BLOCK_DURATION_MINUTES','onb_l1_bloqueo_dispositivo_edad',NULL,NULL,'PRODUCTO');
DO $onb$
DECLARE packs jsonb := $pack$[
  {
    "codigo": "SALY-ONB-002",
    "paquete": {
      "tipo": "REVISION",
      "codigo": "SALY-ONB-002",
      "clave": "onb_carga_dni",
      "familia": "ONBOARDING",
      "naturaleza": "CONDUCTA",
      "clase": "BACKEND",
      "alcance": "ONBOARDING",
      "modo": "SOLO_AQUI",
      "dueno": "PRODUCTO",
      "titulo": "Carga de DNI y consulta inicial",
      "descripcion": "Empresa carga previamente DNI nacional; colaborador digita documento y al Continuar se consulta elegibilidad en base de colaboradores, tras 039/057. No autorizar avance sin digitación y consulta; no equivale a RENIEC ni decide resultado (010).",
      "efecto": "BLOQUEAR",
      "autoridad": "ONB-20261130-L1",
      "impacto": "REVISAR",
      "origen": {
        "tipo": "CHAT",
        "ref": "03_Reglas_CERRADAS; aclaración posterior D-30; doc.28; autorización lote 1 2026-11-30 12:06 Lima",
        "solicitante": "DUENO via Claude"
      },
      "condicion": {
        "op": "y",
        "izq": {
          "op": "=",
          "izq": {
            "hecho": "onb_l1_avance_datos_personales"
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
                "hecho": "onb_l1_documento_digitado"
              },
              "der": {
                "lit": false
              }
            },
            "der": {
              "op": "=",
              "izq": {
                "hecho": "onb_l1_consulta_elegibilidad_realizada"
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
                "hecho": "onb_l1_ruta_nacional"
              },
              "der": {
                "lit": true
              }
            },
            "der": {
              "op": "=",
              "izq": {
                "hecho": "onb_l1_dni_empresa_cargado"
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
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l1_datos_continuar": true,
            "onb_l1_ruta_nacional": true,
            "onb_l1_dni_empresa_cargado": true,
            "onb_l1_documento_digitado": true,
            "onb_l1_consulta_elegibilidad_realizada": false,
            "onb_l1_avance_datos_personales": true
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l1_datos_continuar": true,
            "onb_l1_ruta_nacional": true,
            "onb_l1_dni_empresa_cargado": true,
            "onb_l1_documento_digitado": true,
            "onb_l1_consulta_elegibilidad_realizada": true,
            "onb_l1_avance_datos_personales": true
          },
          "esperado": false
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l1_datos_continuar": true,
            "onb_l1_ruta_nacional": false,
            "onb_l1_dni_empresa_cargado": false,
            "onb_l1_documento_digitado": true,
            "onb_l1_consulta_elegibilidad_realizada": true,
            "onb_l1_avance_datos_personales": true
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l1_datos_continuar": true,
            "onb_l1_ruta_nacional": true,
            "onb_l1_dni_empresa_cargado": false,
            "onb_l1_documento_digitado": true,
            "onb_l1_consulta_elegibilidad_realizada": true,
            "onb_l1_avance_datos_personales": true
          },
          "esperado": true
        }
      ],
      "version_anterior": 1,
      "hash_anterior": "652a957f2314ad62971be49d8ca7df95205634dce90dd99613928dbd5fed9860",
      "motivo_revision": "D-33 y conformidad posterior D-30: separar consulta de carga, decisión de elegibilidad y respuesta genérica."
    },
    "fuente": "03_Reglas_CERRADAS; aclaración posterior D-30; doc.28"
  },
  {
    "codigo": "SALY-ONB-004",
    "paquete": {
      "tipo": "NUEVA",
      "codigo": "SALY-ONB-004",
      "clave": "onb_fuentes_datos",
      "familia": "ONBOARDING",
      "naturaleza": "CONDUCTA",
      "clase": "BACKEND",
      "alcance": "ONBOARDING",
      "modo": "SOLO_AQUI",
      "dueno": "PRODUCTO",
      "titulo": "Origen y autorización por campo",
      "descripcion": "Bloquear captura, exposición o edición fuera de matriz de fuentes y permisos: empresa carga documento nacional y colaborador lo digita; nombres/apellidos y nacimiento de fuente identidad autorizada, no editables; contacto y cuenta declarados por colaborador con revalidación OTP o 044; laboral solo RRHH. No exponer precarga antes de acreditar acceso ni inventar datos. Discrepancias consume 028.",
      "efecto": "BLOQUEAR",
      "autoridad": "ONB-20261130-L1",
      "impacto": "REVISAR",
      "origen": {
        "tipo": "CHAT",
        "ref": "28_Homologacion_Fuentes_Datos_y_Discrepancias_SALY §1; autorización lote 1 2026-11-30 12:06 Lima",
        "solicitante": "DUENO via Claude"
      },
      "condicion": {
        "op": "y",
        "izq": {
          "op": "=",
          "izq": {
            "hecho": "onb_l1_operacion_dato"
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
                "hecho": "onb_l1_fuente_campo_autorizada"
              },
              "der": {
                "lit": false
              }
            },
            "der": {
              "op": "=",
              "izq": {
                "hecho": "onb_l1_edicion_campo_autorizada"
              },
              "der": {
                "lit": false
              }
            }
          },
          "der": {
            "op": "=",
            "izq": {
              "hecho": "onb_l1_exposicion_preautorizacion"
            },
            "der": {
              "lit": true
            }
          }
        }
      },
      "pruebas": [
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l1_operacion_dato": true,
            "onb_l1_fuente_campo_autorizada": true,
            "onb_l1_edicion_campo_autorizada": true,
            "onb_l1_exposicion_preautorizacion": true
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l1_operacion_dato": true,
            "onb_l1_fuente_campo_autorizada": true,
            "onb_l1_edicion_campo_autorizada": true,
            "onb_l1_exposicion_preautorizacion": false
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l1_operacion_dato": true,
            "onb_l1_fuente_campo_autorizada": false,
            "onb_l1_edicion_campo_autorizada": true,
            "onb_l1_exposicion_preautorizacion": false
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l1_operacion_dato": true,
            "onb_l1_fuente_campo_autorizada": true,
            "onb_l1_edicion_campo_autorizada": false,
            "onb_l1_exposicion_preautorizacion": false
          },
          "esperado": true
        }
      ]
    },
    "fuente": "28_Homologacion_Fuentes_Datos_y_Discrepancias_SALY §1"
  },
  {
    "codigo": "SALY-ONB-010",
    "paquete": {
      "tipo": "REVISION",
      "codigo": "SALY-ONB-010",
      "clave": "onb_baja_no_enrolar",
      "familia": "ONBOARDING",
      "naturaleza": "CONDUCTA",
      "clase": "BACKEND",
      "alcance": "ONBOARDING",
      "modo": "SOLO_AQUI",
      "dueno": "PRODUCTO",
      "titulo": "Elegibilidad y respuesta genérica",
      "descripcion": "Después de consulta de elegibilidad al Continuar, solo un colaborador cargado y ACTIVO elegible puede avanzar. Si no cargado o no elegible, bloquear avance, respuesta genérica no reveladora; ninguna consulta causa baja. Reactivación autorizada por RRHH (031), no autoenrolamiento; 002 gobierna la consulta.",
      "efecto": "BLOQUEAR",
      "autoridad": "ONB-20261130-L1",
      "impacto": "REVISAR",
      "origen": {
        "tipo": "CHAT",
        "ref": "03_Reglas_CERRADAS; aclaración posterior D-30; doc.28 y 37; autorización lote 1 2026-11-30 12:06 Lima",
        "solicitante": "DUENO via Claude"
      },
      "condicion": {
        "op": "y",
        "izq": {
          "op": "=",
          "izq": {
            "hecho": "onb_l1_datos_continuar"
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
              "hecho": "onb_l1_consulta_causa_baja"
            },
            "der": {
              "lit": true
            }
          },
          "der": {
            "op": "y",
            "izq": {
              "op": "y",
              "izq": {
                "op": "=",
                "izq": {
                  "hecho": "onb_l1_consulta_elegibilidad_realizada"
                },
                "der": {
                  "lit": true
                }
              },
              "der": {
                "op": "=",
                "izq": {
                  "hecho": "onb_l1_colaborador_activo_elegible"
                },
                "der": {
                  "lit": false
                }
              }
            },
            "der": {
              "op": "o",
              "izq": {
                "op": "=",
                "izq": {
                  "hecho": "onb_l1_avance_datos_personales"
                },
                "der": {
                  "lit": true
                }
              },
              "der": {
                "op": "=",
                "izq": {
                  "hecho": "onb_l1_respuesta_no_reveladora"
                },
                "der": {
                  "lit": false
                }
              }
            }
          }
        }
      },
      "pruebas": [
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l1_datos_continuar": true,
            "onb_l1_consulta_elegibilidad_realizada": true,
            "onb_l1_colaborador_activo_elegible": false,
            "onb_l1_avance_datos_personales": true,
            "onb_l1_respuesta_no_reveladora": true,
            "onb_l1_consulta_causa_baja": false
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l1_datos_continuar": true,
            "onb_l1_consulta_elegibilidad_realizada": true,
            "onb_l1_colaborador_activo_elegible": false,
            "onb_l1_avance_datos_personales": false,
            "onb_l1_respuesta_no_reveladora": true,
            "onb_l1_consulta_causa_baja": false
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l1_datos_continuar": true,
            "onb_l1_consulta_elegibilidad_realizada": true,
            "onb_l1_colaborador_activo_elegible": false,
            "onb_l1_avance_datos_personales": false,
            "onb_l1_respuesta_no_reveladora": false,
            "onb_l1_consulta_causa_baja": false
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l1_datos_continuar": true,
            "onb_l1_consulta_elegibilidad_realizada": true,
            "onb_l1_colaborador_activo_elegible": true,
            "onb_l1_avance_datos_personales": false,
            "onb_l1_respuesta_no_reveladora": true,
            "onb_l1_consulta_causa_baja": true
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l1_datos_continuar": true,
            "onb_l1_consulta_elegibilidad_realizada": true,
            "onb_l1_colaborador_activo_elegible": true,
            "onb_l1_avance_datos_personales": true,
            "onb_l1_respuesta_no_reveladora": true,
            "onb_l1_consulta_causa_baja": false
          },
          "esperado": false
        }
      ],
      "version_anterior": 1,
      "hash_anterior": "340427a4c87ea2346e45e7c9fcd6971c8af74b3987630e771dc1ae0c45919f84",
      "motivo_revision": "D-33 y conformidad posterior D-30: separar consulta de carga, decisión de elegibilidad y respuesta genérica."
    },
    "fuente": "03_Reglas_CERRADAS; aclaración posterior D-30; doc.28 y 37"
  },
  {
    "codigo": "SALY-ONB-037",
    "paquete": {
      "tipo": "NUEVA",
      "codigo": "SALY-ONB-037",
      "clave": "onb_validaciones_centrales",
      "familia": "ONBOARDING",
      "naturaleza": "CONDUCTA",
      "clase": "BACKEND",
      "alcance": "ONBOARDING",
      "modo": "SOLO_AQUI",
      "dueno": "PRODUCTO",
      "titulo": "Validación central de campos y respuesta segura",
      "descripcion": "Backend decide aceptación/avance usando reglas, parámetros y catálogos SALY vigentes; frontend orienta con criterios centrales consistentes. Bloquear datos inválidos, CE/pasaporte fuera de límites o correo sobre máximo, respuesta contextual accesible y sin datos sensibles; conservar otros campos válidos cuando seguro. No duplicar validación de celular 038 ni titularidad 044.",
      "efecto": "BLOQUEAR",
      "autoridad": "ONB-20261130-L1",
      "impacto": "REVISAR",
      "origen": {
        "tipo": "CHAT",
        "ref": "29_Homologacion_Validaciones_y_Consultas_Dispositivo §1; doc.12 límites aprobados; autorización lote 1 2026-11-30 12:06 Lima",
        "solicitante": "DUENO via Claude"
      },
      "condicion": {
        "op": "y",
        "izq": {
          "op": "=",
          "izq": {
            "hecho": "onb_l1_validacion_campo_solicitada"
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
                    "hecho": "onb_l1_validaciones_vigentes_ok"
                  },
                  "der": {
                    "lit": false
                  }
                },
                "der": {
                  "op": "=",
                  "izq": {
                    "hecho": "onb_l1_respuesta_validacion_segura"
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
                    "hecho": "onb_l1_campo_ce"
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
                      "hecho": "ce_longitud_min_evaluada"
                    },
                    "der": {
                      "param": "VALIDACION.CE_MIN_LENGTH"
                    }
                  },
                  "der": {
                    "op": ">",
                    "izq": {
                      "hecho": "ce_longitud_max_evaluada"
                    },
                    "der": {
                      "param": "VALIDACION.CE_MAX_LENGTH"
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
                  "hecho": "onb_l1_campo_pasaporte"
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
                    "hecho": "pasaporte_longitud_min_evaluada"
                  },
                  "der": {
                    "param": "VALIDACION.PASSPORT_MIN_LENGTH"
                  }
                },
                "der": {
                  "op": ">",
                  "izq": {
                    "hecho": "pasaporte_longitud_max_evaluada"
                  },
                  "der": {
                    "param": "VALIDACION.PASSPORT_MAX_LENGTH"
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
                "hecho": "onb_l1_campo_correo"
              },
              "der": {
                "lit": true
              }
            },
            "der": {
              "op": ">",
              "izq": {
                "hecho": "correo_longitud"
              },
              "der": {
                "param": "VALIDACION.EMAIL_MAX_LENGTH"
              }
            }
          }
        }
      },
      "pruebas": [
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l1_validacion_campo_solicitada": true,
            "onb_l1_validaciones_vigentes_ok": false,
            "onb_l1_respuesta_validacion_segura": true,
            "onb_l1_campo_ce": false,
            "onb_l1_campo_pasaporte": false,
            "onb_l1_campo_correo": false,
            "ce_longitud_min_evaluada": {
              "param": "VALIDACION.CE_MIN_LENGTH",
              "mas": 0
            },
            "ce_longitud_max_evaluada": {
              "param": "VALIDACION.CE_MAX_LENGTH",
              "mas": 0
            },
            "pasaporte_longitud_min_evaluada": {
              "param": "VALIDACION.PASSPORT_MIN_LENGTH",
              "mas": 0
            },
            "pasaporte_longitud_max_evaluada": {
              "param": "VALIDACION.PASSPORT_MAX_LENGTH",
              "mas": 0
            },
            "correo_longitud": {
              "param": "VALIDACION.EMAIL_MAX_LENGTH",
              "mas": 0
            }
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l1_validacion_campo_solicitada": true,
            "onb_l1_validaciones_vigentes_ok": true,
            "onb_l1_respuesta_validacion_segura": true,
            "onb_l1_campo_ce": false,
            "onb_l1_campo_pasaporte": false,
            "onb_l1_campo_correo": false,
            "ce_longitud_min_evaluada": {
              "param": "VALIDACION.CE_MIN_LENGTH",
              "mas": 0
            },
            "ce_longitud_max_evaluada": {
              "param": "VALIDACION.CE_MAX_LENGTH",
              "mas": 0
            },
            "pasaporte_longitud_min_evaluada": {
              "param": "VALIDACION.PASSPORT_MIN_LENGTH",
              "mas": 0
            },
            "pasaporte_longitud_max_evaluada": {
              "param": "VALIDACION.PASSPORT_MAX_LENGTH",
              "mas": 0
            },
            "correo_longitud": {
              "param": "VALIDACION.EMAIL_MAX_LENGTH",
              "mas": 0
            }
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l1_validacion_campo_solicitada": true,
            "onb_l1_validaciones_vigentes_ok": true,
            "onb_l1_respuesta_validacion_segura": true,
            "onb_l1_campo_ce": true,
            "onb_l1_campo_pasaporte": false,
            "onb_l1_campo_correo": false,
            "ce_longitud_min_evaluada": {
              "param": "VALIDACION.CE_MIN_LENGTH",
              "mas": -1
            },
            "ce_longitud_max_evaluada": {
              "param": "VALIDACION.CE_MAX_LENGTH",
              "mas": 0
            },
            "pasaporte_longitud_min_evaluada": {
              "param": "VALIDACION.PASSPORT_MIN_LENGTH",
              "mas": 0
            },
            "pasaporte_longitud_max_evaluada": {
              "param": "VALIDACION.PASSPORT_MAX_LENGTH",
              "mas": 0
            },
            "correo_longitud": {
              "param": "VALIDACION.EMAIL_MAX_LENGTH",
              "mas": 0
            }
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l1_validacion_campo_solicitada": true,
            "onb_l1_validaciones_vigentes_ok": true,
            "onb_l1_respuesta_validacion_segura": true,
            "onb_l1_campo_ce": true,
            "onb_l1_campo_pasaporte": false,
            "onb_l1_campo_correo": false,
            "ce_longitud_min_evaluada": {
              "param": "VALIDACION.CE_MIN_LENGTH",
              "mas": 0
            },
            "ce_longitud_max_evaluada": {
              "param": "VALIDACION.CE_MAX_LENGTH",
              "mas": 0
            },
            "pasaporte_longitud_min_evaluada": {
              "param": "VALIDACION.PASSPORT_MIN_LENGTH",
              "mas": 0
            },
            "pasaporte_longitud_max_evaluada": {
              "param": "VALIDACION.PASSPORT_MAX_LENGTH",
              "mas": 0
            },
            "correo_longitud": {
              "param": "VALIDACION.EMAIL_MAX_LENGTH",
              "mas": 0
            }
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l1_validacion_campo_solicitada": true,
            "onb_l1_validaciones_vigentes_ok": true,
            "onb_l1_respuesta_validacion_segura": true,
            "onb_l1_campo_ce": false,
            "onb_l1_campo_pasaporte": true,
            "onb_l1_campo_correo": false,
            "ce_longitud_min_evaluada": {
              "param": "VALIDACION.CE_MIN_LENGTH",
              "mas": 0
            },
            "ce_longitud_max_evaluada": {
              "param": "VALIDACION.CE_MAX_LENGTH",
              "mas": 0
            },
            "pasaporte_longitud_min_evaluada": {
              "param": "VALIDACION.PASSPORT_MIN_LENGTH",
              "mas": 0
            },
            "pasaporte_longitud_max_evaluada": {
              "param": "VALIDACION.PASSPORT_MAX_LENGTH",
              "mas": 1
            },
            "correo_longitud": {
              "param": "VALIDACION.EMAIL_MAX_LENGTH",
              "mas": 0
            }
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l1_validacion_campo_solicitada": true,
            "onb_l1_validaciones_vigentes_ok": true,
            "onb_l1_respuesta_validacion_segura": true,
            "onb_l1_campo_ce": false,
            "onb_l1_campo_pasaporte": true,
            "onb_l1_campo_correo": false,
            "ce_longitud_min_evaluada": {
              "param": "VALIDACION.CE_MIN_LENGTH",
              "mas": 0
            },
            "ce_longitud_max_evaluada": {
              "param": "VALIDACION.CE_MAX_LENGTH",
              "mas": 0
            },
            "pasaporte_longitud_min_evaluada": {
              "param": "VALIDACION.PASSPORT_MIN_LENGTH",
              "mas": 0
            },
            "pasaporte_longitud_max_evaluada": {
              "param": "VALIDACION.PASSPORT_MAX_LENGTH",
              "mas": 0
            },
            "correo_longitud": {
              "param": "VALIDACION.EMAIL_MAX_LENGTH",
              "mas": 0
            }
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l1_validacion_campo_solicitada": true,
            "onb_l1_validaciones_vigentes_ok": true,
            "onb_l1_respuesta_validacion_segura": true,
            "onb_l1_campo_ce": false,
            "onb_l1_campo_pasaporte": false,
            "onb_l1_campo_correo": true,
            "ce_longitud_min_evaluada": {
              "param": "VALIDACION.CE_MIN_LENGTH",
              "mas": 0
            },
            "ce_longitud_max_evaluada": {
              "param": "VALIDACION.CE_MAX_LENGTH",
              "mas": 0
            },
            "pasaporte_longitud_min_evaluada": {
              "param": "VALIDACION.PASSPORT_MIN_LENGTH",
              "mas": 0
            },
            "pasaporte_longitud_max_evaluada": {
              "param": "VALIDACION.PASSPORT_MAX_LENGTH",
              "mas": 0
            },
            "correo_longitud": {
              "param": "VALIDACION.EMAIL_MAX_LENGTH",
              "mas": 1
            }
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l1_validacion_campo_solicitada": true,
            "onb_l1_validaciones_vigentes_ok": true,
            "onb_l1_respuesta_validacion_segura": true,
            "onb_l1_campo_ce": false,
            "onb_l1_campo_pasaporte": false,
            "onb_l1_campo_correo": true,
            "ce_longitud_min_evaluada": {
              "param": "VALIDACION.CE_MIN_LENGTH",
              "mas": 0
            },
            "ce_longitud_max_evaluada": {
              "param": "VALIDACION.CE_MAX_LENGTH",
              "mas": 0
            },
            "pasaporte_longitud_min_evaluada": {
              "param": "VALIDACION.PASSPORT_MIN_LENGTH",
              "mas": 0
            },
            "pasaporte_longitud_max_evaluada": {
              "param": "VALIDACION.PASSPORT_MAX_LENGTH",
              "mas": 0
            },
            "correo_longitud": {
              "param": "VALIDACION.EMAIL_MAX_LENGTH",
              "mas": 0
            }
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l1_validacion_campo_solicitada": true,
            "onb_l1_validaciones_vigentes_ok": true,
            "onb_l1_respuesta_validacion_segura": false,
            "onb_l1_campo_ce": false,
            "onb_l1_campo_pasaporte": false,
            "onb_l1_campo_correo": false,
            "ce_longitud_min_evaluada": {
              "param": "VALIDACION.CE_MIN_LENGTH",
              "mas": 0
            },
            "ce_longitud_max_evaluada": {
              "param": "VALIDACION.CE_MAX_LENGTH",
              "mas": 0
            },
            "pasaporte_longitud_min_evaluada": {
              "param": "VALIDACION.PASSPORT_MIN_LENGTH",
              "mas": 0
            },
            "pasaporte_longitud_max_evaluada": {
              "param": "VALIDACION.PASSPORT_MAX_LENGTH",
              "mas": 0
            },
            "correo_longitud": {
              "param": "VALIDACION.EMAIL_MAX_LENGTH",
              "mas": 0
            }
          },
          "esperado": true
        }
      ]
    },
    "fuente": "29_Homologacion_Validaciones_y_Consultas_Dispositivo §1; doc.12 límites aprobados"
  },
  {
    "codigo": "SALY-ONB-038",
    "paquete": {
      "tipo": "NUEVA",
      "codigo": "SALY-ONB-038",
      "clave": "onb_contacto_catalogo_paises",
      "familia": "ONBOARDING",
      "naturaleza": "CONDUCTA",
      "clase": "BACKEND",
      "alcance": "ONBOARDING",
      "modo": "SOLO_AQUI",
      "dueno": "PRODUCTO",
      "titulo": "Contacto y catálogo de países",
      "descripcion": "Validar celular obligatorio por país habilitado, prefijo, longitud y patrón del catálogo SALY vigente; selector con bandera ISO2, prefijo, nombre accesible y prioridad del catálogo. No aplicar formato peruano por defecto ni inferir nacionalidad; si falta catálogo impedir uso. Normalizar según país; cambio de celular/país o correo invalida evidencia de ese canal y exige revalidar sin afectar otro canal vigente ni reiniciar límites globales (041). Correo formato/límite consume 037.",
      "efecto": "BLOQUEAR",
      "autoridad": "ONB-20261130-L1",
      "impacto": "REVISAR",
      "origen": {
        "tipo": "CHAT",
        "ref": "27_Homologacion_Catalogo_Paises_Celular_SALY; conformidad 29/11; autorización lote 1 2026-11-30 12:06 Lima",
        "solicitante": "DUENO via Claude"
      },
      "condicion": {
        "op": "y",
        "izq": {
          "op": "=",
          "izq": {
            "hecho": "onb_l1_operacion_contacto"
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
                "hecho": "onb_l1_selector_pais_coherente"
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
                  "hecho": "onb_l1_celular_aplicable"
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
                    "hecho": "onb_l1_pais_catalogo_habilitado"
                  },
                  "der": {
                    "lit": false
                  }
                },
                "der": {
                  "op": "=",
                  "izq": {
                    "hecho": "onb_l1_celular_formato_catalogo_ok"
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
                "hecho": "onb_l1_contacto_cambiado"
              },
              "der": {
                "lit": true
              }
            },
            "der": {
              "op": "=",
              "izq": {
                "hecho": "onb_l1_canal_cambiado_revalidacion"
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
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l1_operacion_contacto": true,
            "onb_l1_celular_aplicable": true,
            "onb_l1_pais_catalogo_habilitado": false,
            "onb_l1_celular_formato_catalogo_ok": true,
            "onb_l1_selector_pais_coherente": true,
            "onb_l1_contacto_cambiado": false,
            "onb_l1_canal_cambiado_revalidacion": true
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l1_operacion_contacto": true,
            "onb_l1_celular_aplicable": true,
            "onb_l1_pais_catalogo_habilitado": true,
            "onb_l1_celular_formato_catalogo_ok": true,
            "onb_l1_selector_pais_coherente": true,
            "onb_l1_contacto_cambiado": false,
            "onb_l1_canal_cambiado_revalidacion": true
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l1_operacion_contacto": true,
            "onb_l1_celular_aplicable": true,
            "onb_l1_pais_catalogo_habilitado": true,
            "onb_l1_celular_formato_catalogo_ok": true,
            "onb_l1_selector_pais_coherente": false,
            "onb_l1_contacto_cambiado": false,
            "onb_l1_canal_cambiado_revalidacion": true
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l1_operacion_contacto": true,
            "onb_l1_celular_aplicable": true,
            "onb_l1_pais_catalogo_habilitado": true,
            "onb_l1_celular_formato_catalogo_ok": true,
            "onb_l1_selector_pais_coherente": true,
            "onb_l1_contacto_cambiado": true,
            "onb_l1_canal_cambiado_revalidacion": false
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l1_operacion_contacto": true,
            "onb_l1_celular_aplicable": true,
            "onb_l1_pais_catalogo_habilitado": true,
            "onb_l1_celular_formato_catalogo_ok": false,
            "onb_l1_selector_pais_coherente": true,
            "onb_l1_contacto_cambiado": false,
            "onb_l1_canal_cambiado_revalidacion": true
          },
          "esperado": true
        }
      ]
    },
    "fuente": "27_Homologacion_Catalogo_Paises_Celular_SALY; conformidad 29/11"
  },
  {
    "codigo": "SALY-ONB-039",
    "paquete": {
      "tipo": "NUEVA",
      "codigo": "SALY-ONB-039",
      "clave": "onb_control_dispositivo",
      "familia": "ONBOARDING",
      "naturaleza": "DEFINICION",
      "clase": "BACKEND",
      "alcance": "ONBOARDING",
      "modo": "SOLO_AQUI",
      "dueno": "PRODUCTO",
      "titulo": "Política de control de consultas por dispositivo",
      "descripcion": "Definir dispositivo como control principal obligatorio de frecuencia de consultas de elegibilidad; IP y documento solo señales complementarias, IP sola no justifica bloqueo individual. ONB-057 gobierna umbral, ventana, bloqueo y ejecución; no duplicar ese control ni definir umbrales complementarios.",
      "efecto": "DEFINIR",
      "autoridad": "ONB-20261130-L1",
      "impacto": "REVISAR",
      "origen": {
        "tipo": "CHAT",
        "ref": "03_Reglas_CERRADAS; doc.29 §4-5; autorización lote 1 2026-11-30 12:06 Lima",
        "solicitante": "DUENO via Claude"
      },
      "condicion": {
        "op": "=",
        "izq": {
          "hecho": "onb_l1_control_dispositivo_obligatorio"
        },
        "der": {
          "lit": true
        }
      },
      "pruebas": [
        {
          "casuistica": "VALOR_TIPICO",
          "entrada": {
            "onb_l1_control_dispositivo_obligatorio": true
          },
          "esperado": true
        },
        {
          "casuistica": "VALOR_BORDE",
          "entrada": {
            "onb_l1_control_dispositivo_obligatorio": false
          },
          "esperado": false
        }
      ]
    },
    "fuente": "03_Reglas_CERRADAS; doc.29 §4-5"
  },
  {
    "codigo": "SALY-ONB-057",
    "paquete": {
      "tipo": "NUEVA",
      "codigo": "SALY-ONB-057",
      "clave": "onb_limite_consultas_dispositivo",
      "familia": "ONBOARDING",
      "naturaleza": "CONDUCTA",
      "clase": "BACKEND",
      "alcance": "ONBOARDING",
      "modo": "SOLO_AQUI",
      "dueno": "PRODUCTO",
      "titulo": "Bloqueo parametrizado de consultas por dispositivo",
      "descripcion": "Antes de consultar elegibilidad al Continuar, controlar dispositivo confiable, solicitudes lógicas admitidas deduplicadas en ventana vigente; bloquear la siguiente consulta al alcanzar máximo o mientras bloqueo vigente; reevaluar al vencer duración. No reset por documento/reinicio/reinstalación; no extender por rechazos, operación atómica, respuesta genérica, sin baja ni consumo OTP/match. Sin configuración válida no autorizar bypass. IP/documento complementarios según 039.",
      "efecto": "BLOQUEAR",
      "autoridad": "ONB-20261130-L1",
      "impacto": "REVISAR",
      "origen": {
        "tipo": "CHAT",
        "ref": "29_Homologacion_Validaciones_y_Consultas_Dispositivo §4-5; autorización lote 1 2026-11-30 12:06 Lima",
        "solicitante": "DUENO via Claude"
      },
      "condicion": {
        "op": "y",
        "izq": {
          "op": "=",
          "izq": {
            "hecho": "onb_l1_datos_continuar"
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
                    "hecho": "onb_l1_dispositivo_confiable"
                  },
                  "der": {
                    "lit": false
                  }
                },
                "der": {
                  "op": "=",
                  "izq": {
                    "hecho": "onb_l1_control_dispositivo_integro"
                  },
                  "der": {
                    "lit": false
                  }
                }
              },
              "der": {
                "op": "!=",
                "izq": {
                  "hecho": "onb_l1_ventana_dispositivo_aplicada"
                },
                "der": {
                  "param": "AUTH.ONBOARDING_DEVICE_WINDOW_MINUTES"
                }
              }
            },
            "der": {
              "op": ">=",
              "izq": {
                "hecho": "onb_l1_consultas_dispositivo_ventana"
              },
              "der": {
                "param": "AUTH.ONBOARDING_DEVICE_MAX_QUERIES"
              }
            }
          },
          "der": {
            "op": "y",
            "izq": {
              "op": "=",
              "izq": {
                "hecho": "onb_l1_bloqueo_dispositivo_iniciado"
              },
              "der": {
                "lit": true
              }
            },
            "der": {
              "op": "<",
              "izq": {
                "hecho": "onb_l1_bloqueo_dispositivo_edad"
              },
              "der": {
                "param": "AUTH.ONBOARDING_DEVICE_BLOCK_DURATION_MINUTES"
              }
            }
          }
        }
      },
      "pruebas": [
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l1_datos_continuar": true,
            "onb_l1_dispositivo_confiable": true,
            "onb_l1_consultas_dispositivo_ventana": {
              "param": "AUTH.ONBOARDING_DEVICE_MAX_QUERIES",
              "mas": 0
            },
            "onb_l1_ventana_dispositivo_aplicada": {
              "param": "AUTH.ONBOARDING_DEVICE_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l1_bloqueo_dispositivo_iniciado": false,
            "onb_l1_bloqueo_dispositivo_edad": {
              "param": "AUTH.ONBOARDING_DEVICE_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "onb_l1_control_dispositivo_integro": true
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l1_datos_continuar": true,
            "onb_l1_dispositivo_confiable": true,
            "onb_l1_consultas_dispositivo_ventana": {
              "param": "AUTH.ONBOARDING_DEVICE_MAX_QUERIES",
              "mas": -1
            },
            "onb_l1_ventana_dispositivo_aplicada": {
              "param": "AUTH.ONBOARDING_DEVICE_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l1_bloqueo_dispositivo_iniciado": false,
            "onb_l1_bloqueo_dispositivo_edad": {
              "param": "AUTH.ONBOARDING_DEVICE_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "onb_l1_control_dispositivo_integro": true
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l1_datos_continuar": true,
            "onb_l1_dispositivo_confiable": true,
            "onb_l1_consultas_dispositivo_ventana": {
              "param": "AUTH.ONBOARDING_DEVICE_MAX_QUERIES",
              "mas": 1
            },
            "onb_l1_ventana_dispositivo_aplicada": {
              "param": "AUTH.ONBOARDING_DEVICE_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l1_bloqueo_dispositivo_iniciado": false,
            "onb_l1_bloqueo_dispositivo_edad": {
              "param": "AUTH.ONBOARDING_DEVICE_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "onb_l1_control_dispositivo_integro": true
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l1_datos_continuar": true,
            "onb_l1_dispositivo_confiable": true,
            "onb_l1_consultas_dispositivo_ventana": {
              "param": "AUTH.ONBOARDING_DEVICE_MAX_QUERIES",
              "mas": -1
            },
            "onb_l1_ventana_dispositivo_aplicada": {
              "param": "AUTH.ONBOARDING_DEVICE_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l1_bloqueo_dispositivo_iniciado": true,
            "onb_l1_bloqueo_dispositivo_edad": {
              "param": "AUTH.ONBOARDING_DEVICE_BLOCK_DURATION_MINUTES",
              "mas": -1
            },
            "onb_l1_control_dispositivo_integro": true
          },
          "esperado": true
        },
        {
          "casuistica": "NO_SE_CUMPLE",
          "entrada": {
            "onb_l1_datos_continuar": true,
            "onb_l1_dispositivo_confiable": true,
            "onb_l1_consultas_dispositivo_ventana": {
              "param": "AUTH.ONBOARDING_DEVICE_MAX_QUERIES",
              "mas": -1
            },
            "onb_l1_ventana_dispositivo_aplicada": {
              "param": "AUTH.ONBOARDING_DEVICE_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l1_bloqueo_dispositivo_iniciado": true,
            "onb_l1_bloqueo_dispositivo_edad": {
              "param": "AUTH.ONBOARDING_DEVICE_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "onb_l1_control_dispositivo_integro": true
          },
          "esperado": false
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l1_datos_continuar": true,
            "onb_l1_dispositivo_confiable": true,
            "onb_l1_consultas_dispositivo_ventana": {
              "param": "AUTH.ONBOARDING_DEVICE_MAX_QUERIES",
              "mas": -1
            },
            "onb_l1_ventana_dispositivo_aplicada": {
              "param": "AUTH.ONBOARDING_DEVICE_WINDOW_MINUTES",
              "mas": -1
            },
            "onb_l1_bloqueo_dispositivo_iniciado": false,
            "onb_l1_bloqueo_dispositivo_edad": {
              "param": "AUTH.ONBOARDING_DEVICE_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "onb_l1_control_dispositivo_integro": true
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l1_datos_continuar": true,
            "onb_l1_dispositivo_confiable": false,
            "onb_l1_consultas_dispositivo_ventana": {
              "param": "AUTH.ONBOARDING_DEVICE_MAX_QUERIES",
              "mas": -1
            },
            "onb_l1_ventana_dispositivo_aplicada": {
              "param": "AUTH.ONBOARDING_DEVICE_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l1_bloqueo_dispositivo_iniciado": false,
            "onb_l1_bloqueo_dispositivo_edad": {
              "param": "AUTH.ONBOARDING_DEVICE_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "onb_l1_control_dispositivo_integro": true
          },
          "esperado": true
        },
        {
          "casuistica": "SE_CUMPLE",
          "entrada": {
            "onb_l1_datos_continuar": true,
            "onb_l1_dispositivo_confiable": true,
            "onb_l1_consultas_dispositivo_ventana": {
              "param": "AUTH.ONBOARDING_DEVICE_MAX_QUERIES",
              "mas": -1
            },
            "onb_l1_ventana_dispositivo_aplicada": {
              "param": "AUTH.ONBOARDING_DEVICE_WINDOW_MINUTES",
              "mas": 0
            },
            "onb_l1_bloqueo_dispositivo_iniciado": false,
            "onb_l1_bloqueo_dispositivo_edad": {
              "param": "AUTH.ONBOARDING_DEVICE_BLOCK_DURATION_MINUTES",
              "mas": 0
            },
            "onb_l1_control_dispositivo_integro": false
          },
          "esperado": true
        }
      ]
    },
    "fuente": "29_Homologacion_Validaciones_y_Consultas_Dispositivo §4-5"
  }
]$pack$::jsonb; p jsonb; a jsonb; ans jsonb; cd text; ver int; t record; n int:=0; vectors int:=0;
BEGIN
 FOR p IN SELECT value FROM jsonb_array_elements(packs) LOOP
  a:=p->'paquete'; cd:=p->>'codigo'; ver:=CASE WHEN a->>'tipo'='REVISION' THEN 2 ELSE 1 END;
  ans:=saly.nucleo_regla_proponer_v1(a,true);
  IF ans->>'resultado' IS DISTINCT FROM 'CANDIDATA' OR (ans->>'version')::int IS DISTINCT FROM ver THEN RAISE EXCEPTION 'ONB_L1_PROPOSAL_FAIL % %',cd,ans; END IF;
  IF NOT EXISTS(SELECT 1 FROM saly.nucleo_regla_versiones WHERE regla=cd AND version=ver AND estado='CANDIDATA' AND condicion=a->'condicion' AND efecto=a->>'efecto') THEN RAISE EXCEPTION 'ONB_L1_STATE_FAIL %',cd; END IF;
  IF ver=2 AND NOT EXISTS(SELECT 1 FROM saly.nucleo_regla_versiones WHERE regla=cd AND version=1 AND estado='DESCARTADA' AND hash=a->>'hash_anterior') THEN RAISE EXCEPTION 'ONB_L1_PRIOR_FAIL %',cd; END IF;
  FOR t IN SELECT entrada,esperado FROM saly.nucleo_regla_pruebas WHERE regla=cd AND version=ver LOOP
   IF saly.nucleo_eval_v1(a->'condicion',t.entrada) IS DISTINCT FROM t.esperado THEN RAISE EXCEPTION 'ONB_L1_VECTOR_FAIL %',cd; END IF;
   vectors:=vectors+1;
  END LOOP;
  IF NOT EXISTS(SELECT 1 FROM saly.nucleo_aplicaciones WHERE regla=cd AND nodo='ONBOARDING' AND modo='SOLO_AQUI') THEN RAISE EXCEPTION 'ONB_L1_APPLICATION_FAIL %',cd; END IF;
  n:=n+1;
 END LOOP;
 IF n<>7 OR vectors<>37 THEN RAISE EXCEPTION 'ONB_L1_COUNT_FAIL % %',n,vectors; END IF;
 RAISE NOTICE 'ONB_L1_CANDIDATAS % VECTORES %',n,vectors;
END $onb$;
COMMIT;
