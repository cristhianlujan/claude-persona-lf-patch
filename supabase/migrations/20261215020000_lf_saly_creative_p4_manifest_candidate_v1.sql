-- SALY P5: candidate metadata only; no activation or historical changes.
BEGIN;
DO $p5$
DECLARE tr public.lf_operation_execution%ROWTYPE; p bigint; st bigint; sv bigint; ctx bigint; d bigint; r record; eid bigint; v_manifest jsonb; v_sha text; v_successor jsonb; v_composition jsonb; v_successor_id bigint; v_successor_sha text; v_successor_ctx bigint; before_history jsonb; after_history jsonb;
BEGIN
 SELECT e.* INTO STRICT tr FROM public.lf_operation_execution e
 WHERE e.operation_code='ACTUALIZACION_DB_LF' AND e.target_type='MIGRATION' AND e.status='IN_PROGRESS'
 AND e.target_code ~ '^[0-9]{14}_lf_saly_creative_p4_manifest_candidate_v1$'
 AND e.target_path='supabase/migrations/'||e.target_code||'.sql'
 AND e.manifest->>'producer'='lf-migration-merge-train'
 AND e.execution_id=concat('EXEC-DB-TRAIN-PR',e.manifest->>'pr','-',left(e.target_code,14),'-R',e.manifest->>'train_run_id');
 IF public.lf_router_downstream_authority_validate_v1(tr.execution_id)->>'code' IS DISTINCT FROM 'ROUTER_DOWNSTREAM_AUTHORITY_VALID' THEN RAISE EXCEPTION 'P5_TRAIN_AUTHORITY_REQUIRED'; END IF;
 SELECT id INTO STRICT p FROM saly.proyecto WHERE codigo='SALY-001';
 SELECT jsonb_build_object('contexts',(SELECT jsonb_agg(to_jsonb(c) ORDER BY c.id) FROM saly.creative_context_sets c WHERE c.state='SEALED'),'links',(SELECT jsonb_agg(to_jsonb(t) ORDER BY t.context_set_id,t.identity_version_id) FROM saly.creative_context_tokens t JOIN saly.creative_context_sets c ON c.id=t.context_set_id WHERE c.state='SEALED'),'orders',(SELECT jsonb_agg(to_jsonb(o) ORDER BY o.id) FROM saly.creative_orders o),'activations',(SELECT jsonb_agg(to_jsonb(a) ORDER BY a.id) FROM visual.standard_activations a)) INTO before_history;
 v_manifest:='{
  "$description": "SALY v0.4.6 P4. DTCG color and dimension syntax; approved direction, candidate implementation.",
  "color": {
    "core": {
      "canvas": {
        "$type": "color",
        "$value": {
          "colorSpace": "srgb",
          "components": [
            1.0,
            1.0,
            1.0
          ],
          "alpha": 1,
          "hex": "#FFFFFF"
        }
      },
      "surface": {
        "$type": "color",
        "$value": {
          "colorSpace": "srgb",
          "components": [
            0.96470588,
            0.97254902,
            0.98039216
          ],
          "alpha": 1,
          "hex": "#F6F8FA"
        }
      },
      "border": {
        "$type": "color",
        "$value": {
          "colorSpace": "srgb",
          "components": [
            0.8627451,
            0.89411765,
            0.90980392
          ],
          "alpha": 1,
          "hex": "#DCE4E8"
        }
      },
      "ink": {
        "$type": "color",
        "$value": {
          "colorSpace": "srgb",
          "components": [
            0.05882353,
            0.11764706,
            0.18039216
          ],
          "alpha": 1,
          "hex": "#0F1E2E"
        }
      },
      "secondary": {
        "$type": "color",
        "$value": {
          "colorSpace": "srgb",
          "components": [
            0.27843137,
            0.33333333,
            0.41176471
          ],
          "alpha": 1,
          "hex": "#475569"
        }
      },
      "anchor": {
        "$type": "color",
        "$value": {
          "colorSpace": "srgb",
          "components": [
            0.0,
            0.78431373,
            0.3254902
          ],
          "alpha": 1,
          "hex": "#00C853"
        }
      },
      "cta": {
        "$type": "color",
        "$value": {
          "colorSpace": "srgb",
          "components": [
            0.0,
            0.50980392,
            0.0
          ],
          "alpha": 1,
          "hex": "#008200"
        }
      },
      "on_cta": {
        "$type": "color",
        "$value": {
          "colorSpace": "srgb",
          "components": [
            1.0,
            1.0,
            1.0
          ],
          "alpha": 1,
          "hex": "#FFFFFF"
        }
      }
    },
    "campaign": {
      "coral_humano": {
        "$type": "color",
        "$value": {
          "colorSpace": "srgb",
          "components": [
            0.94901961,
            0.41960784,
            0.32156863
          ],
          "alpha": 1,
          "hex": "#F26B52"
        }
      },
      "lima_electrico": {
        "$type": "color",
        "$value": {
          "colorSpace": "srgb",
          "components": [
            0.72156863,
            0.94901961,
            0.15294118
          ],
          "alpha": 1,
          "hex": "#B8F227"
        }
      }
    },
    "ecosystem": {
      "saly_plus": {
        "surface": {
          "$type": "color",
          "$value": {
            "colorSpace": "srgb",
            "components": [
              0.90980392,
              0.97254902,
              0.92941176
            ],
            "alpha": 1,
            "hex": "#E8F8ED"
          }
        },
        "icon": {
          "$type": "color",
          "$value": {
            "colorSpace": "srgb",
            "components": [
              0.0,
              0.65882353,
              0.2745098
            ],
            "alpha": 1,
            "hex": "#00A846"
          }
        }
      },
      "saly_rewards": {
        "surface": {
          "$type": "color",
          "$value": {
            "colorSpace": "srgb",
            "components": [
              0.99215686,
              0.96470588,
              0.88627451
            ],
            "alpha": 1,
            "hex": "#FDF6E2"
          }
        },
        "icon": {
          "$type": "color",
          "$value": {
            "colorSpace": "srgb",
            "components": [
              0.96078431,
              0.61960784,
              0.04313725
            ],
            "alpha": 1,
            "hex": "#F59E0B"
          }
        },
        "border": {
          "$type": "color",
          "$value": {
            "colorSpace": "srgb",
            "components": [
              0.96078431,
              0.89411765,
              0.70196078
            ],
            "alpha": 1,
            "hex": "#F5E4B3"
          }
        }
      },
      "beneficios": {
        "surface": {
          "$type": "color",
          "$value": {
            "colorSpace": "srgb",
            "components": [
              0.96078431,
              0.92941176,
              1.0
            ],
            "alpha": 1,
            "hex": "#F5EDFF"
          }
        },
        "icon": {
          "$type": "color",
          "$value": {
            "colorSpace": "srgb",
            "components": [
              0.48627451,
              0.22745098,
              0.92941176
            ],
            "alpha": 1,
            "hex": "#7C3AED"
          }
        }
      },
      "info": {
        "surface": {
          "$type": "color",
          "$value": {
            "colorSpace": "srgb",
            "components": [
              0.9372549,
              0.97254902,
              1.0
            ],
            "alpha": 1,
            "hex": "#EFF8FF"
          }
        },
        "icon": {
          "$type": "color",
          "$value": {
            "colorSpace": "srgb",
            "components": [
              0.00784314,
              0.51764706,
              0.78039216
            ],
            "alpha": 1,
            "hex": "#0284C7"
          }
        }
      }
    }
  },
  "font": {
    "family": {
      "$type": "fontFamily",
      "$value": "Inter"
    },
    "weight": {
      "400": {
        "$type": "fontWeight",
        "$value": 400
      },
      "500": {
        "$type": "fontWeight",
        "$value": 500
      },
      "600": {
        "$type": "fontWeight",
        "$value": 600
      },
      "700": {
        "$type": "fontWeight",
        "$value": 700
      }
    }
  },
  "space": {
    "base": {
      "$type": "dimension",
      "$value": {
        "value": 8,
        "unit": "px"
      }
    }
  },
  "radius": {
    "8": {
      "$type": "dimension",
      "$value": {
        "value": 8,
        "unit": "px"
      }
    },
    "12": {
      "$type": "dimension",
      "$value": {
        "value": 12,
        "unit": "px"
      }
    },
    "14": {
      "$type": "dimension",
      "$value": {
        "value": 14,
        "unit": "px"
      }
    },
    "9999": {
      "$type": "dimension",
      "$value": {
        "value": 9999,
        "unit": "px"
      }
    }
  },
  "$extensions": {
    "saly.governance": {
      "dark_surface_max": 0.0,
      "numeric_variant": "tabular-nums",
      "composition_target": {
        "light": 0.8,
        "ink": 0.15,
        "focal": 0.05,
        "focal_max": 0.1
      },
      "campaign_secondary_max": 1,
      "app_ecosystem_exception": true,
      "logo_sha256": "5573f0503ddb3dd1029221a9ee336d0e28155c392598286628dbf294da146995",
      "status": "OWNER_APPROVED_DIRECTION_SANDBOX_CANDIDATE",
      "scope": "PUBLIC_SOURCE_SANDBOX_NON_EFFECT"
    }
  }
}
'::jsonb;
 IF v_manifest#>>'{color,ecosystem,saly_rewards,surface,$value,hex}' IS DISTINCT FROM '#FDF6E2' THEN RAISE EXCEPTION 'P5_REWARDS_DRIFT'; END IF;
 IF NOT EXISTS(SELECT 1 FROM saly.brand_assets WHERE project_id=p AND code='logo.primary.transparent' AND approval_status='APPROVED' AND sha256=v_manifest#>>'{$extensions,saly.governance,logo_sha256}') THEN RAISE EXCEPTION 'P5_LOGO_AUTHORITY_MISSING'; END IF;
 INSERT INTO saly.decisiones(codigo,categoria,titulo,decision,estado,evidencia_nivel,vigente,metadata)
 VALUES('SALY_P4_V046_DIRECTION','IDENTIDAD','Confianza inteligente para tu progreso','Dirección aprobada; implementación candidata. Prohibida activación productiva.','VALIDADO','CHAT',true,jsonb_build_object('scope','PUBLIC_SOURCE_SANDBOX_NON_EFFECT','activation_authorized',false)) RETURNING id INTO d;
 FOR r IN SELECT * FROM (VALUES ('SALY_P4_saly_design_tokens.w3c.json','saly_design_tokens.w3c.json','application/json','{
  "$description": "SALY v0.4.6 P4. DTCG color and dimension syntax; approved direction, candidate implementation.",
  "color": {
    "core": {
      "canvas": {
        "$type": "color",
        "$value": {
          "colorSpace": "srgb",
          "components": [
            1.0,
            1.0,
            1.0
          ],
          "alpha": 1,
          "hex": "#FFFFFF"
        }
      },
      "surface": {
        "$type": "color",
        "$value": {
          "colorSpace": "srgb",
          "components": [
            0.96470588,
            0.97254902,
            0.98039216
          ],
          "alpha": 1,
          "hex": "#F6F8FA"
        }
      },
      "border": {
        "$type": "color",
        "$value": {
          "colorSpace": "srgb",
          "components": [
            0.8627451,
            0.89411765,
            0.90980392
          ],
          "alpha": 1,
          "hex": "#DCE4E8"
        }
      },
      "ink": {
        "$type": "color",
        "$value": {
          "colorSpace": "srgb",
          "components": [
            0.05882353,
            0.11764706,
            0.18039216
          ],
          "alpha": 1,
          "hex": "#0F1E2E"
        }
      },
      "secondary": {
        "$type": "color",
        "$value": {
          "colorSpace": "srgb",
          "components": [
            0.27843137,
            0.33333333,
            0.41176471
          ],
          "alpha": 1,
          "hex": "#475569"
        }
      },
      "anchor": {
        "$type": "color",
        "$value": {
          "colorSpace": "srgb",
          "components": [
            0.0,
            0.78431373,
            0.3254902
          ],
          "alpha": 1,
          "hex": "#00C853"
        }
      },
      "cta": {
        "$type": "color",
        "$value": {
          "colorSpace": "srgb",
          "components": [
            0.0,
            0.50980392,
            0.0
          ],
          "alpha": 1,
          "hex": "#008200"
        }
      },
      "on_cta": {
        "$type": "color",
        "$value": {
          "colorSpace": "srgb",
          "components": [
            1.0,
            1.0,
            1.0
          ],
          "alpha": 1,
          "hex": "#FFFFFF"
        }
      }
    },
    "campaign": {
      "coral_humano": {
        "$type": "color",
        "$value": {
          "colorSpace": "srgb",
          "components": [
            0.94901961,
            0.41960784,
            0.32156863
          ],
          "alpha": 1,
          "hex": "#F26B52"
        }
      },
      "lima_electrico": {
        "$type": "color",
        "$value": {
          "colorSpace": "srgb",
          "components": [
            0.72156863,
            0.94901961,
            0.15294118
          ],
          "alpha": 1,
          "hex": "#B8F227"
        }
      }
    },
    "ecosystem": {
      "saly_plus": {
        "surface": {
          "$type": "color",
          "$value": {
            "colorSpace": "srgb",
            "components": [
              0.90980392,
              0.97254902,
              0.92941176
            ],
            "alpha": 1,
            "hex": "#E8F8ED"
          }
        },
        "icon": {
          "$type": "color",
          "$value": {
            "colorSpace": "srgb",
            "components": [
              0.0,
              0.65882353,
              0.2745098
            ],
            "alpha": 1,
            "hex": "#00A846"
          }
        }
      },
      "saly_rewards": {
        "surface": {
          "$type": "color",
          "$value": {
            "colorSpace": "srgb",
            "components": [
              0.99215686,
              0.96470588,
              0.88627451
            ],
            "alpha": 1,
            "hex": "#FDF6E2"
          }
        },
        "icon": {
          "$type": "color",
          "$value": {
            "colorSpace": "srgb",
            "components": [
              0.96078431,
              0.61960784,
              0.04313725
            ],
            "alpha": 1,
            "hex": "#F59E0B"
          }
        },
        "border": {
          "$type": "color",
          "$value": {
            "colorSpace": "srgb",
            "components": [
              0.96078431,
              0.89411765,
              0.70196078
            ],
            "alpha": 1,
            "hex": "#F5E4B3"
          }
        }
      },
      "beneficios": {
        "surface": {
          "$type": "color",
          "$value": {
            "colorSpace": "srgb",
            "components": [
              0.96078431,
              0.92941176,
              1.0
            ],
            "alpha": 1,
            "hex": "#F5EDFF"
          }
        },
        "icon": {
          "$type": "color",
          "$value": {
            "colorSpace": "srgb",
            "components": [
              0.48627451,
              0.22745098,
              0.92941176
            ],
            "alpha": 1,
            "hex": "#7C3AED"
          }
        }
      },
      "info": {
        "surface": {
          "$type": "color",
          "$value": {
            "colorSpace": "srgb",
            "components": [
              0.9372549,
              0.97254902,
              1.0
            ],
            "alpha": 1,
            "hex": "#EFF8FF"
          }
        },
        "icon": {
          "$type": "color",
          "$value": {
            "colorSpace": "srgb",
            "components": [
              0.00784314,
              0.51764706,
              0.78039216
            ],
            "alpha": 1,
            "hex": "#0284C7"
          }
        }
      }
    }
  },
  "font": {
    "family": {
      "$type": "fontFamily",
      "$value": "Inter"
    },
    "weight": {
      "400": {
        "$type": "fontWeight",
        "$value": 400
      },
      "500": {
        "$type": "fontWeight",
        "$value": 500
      },
      "600": {
        "$type": "fontWeight",
        "$value": 600
      },
      "700": {
        "$type": "fontWeight",
        "$value": 700
      }
    }
  },
  "space": {
    "base": {
      "$type": "dimension",
      "$value": {
        "value": 8,
        "unit": "px"
      }
    }
  },
  "radius": {
    "8": {
      "$type": "dimension",
      "$value": {
        "value": 8,
        "unit": "px"
      }
    },
    "12": {
      "$type": "dimension",
      "$value": {
        "value": 12,
        "unit": "px"
      }
    },
    "14": {
      "$type": "dimension",
      "$value": {
        "value": 14,
        "unit": "px"
      }
    },
    "9999": {
      "$type": "dimension",
      "$value": {
        "value": 9999,
        "unit": "px"
      }
    }
  },
  "$extensions": {
    "saly.governance": {
      "dark_surface_max": 0.0,
      "numeric_variant": "tabular-nums",
      "composition_target": {
        "light": 0.8,
        "ink": 0.15,
        "focal": 0.05,
        "focal_max": 0.1
      },
      "campaign_secondary_max": 1,
      "app_ecosystem_exception": true,
      "logo_sha256": "5573f0503ddb3dd1029221a9ee336d0e28155c392598286628dbf294da146995",
      "status": "OWNER_APPROVED_DIRECTION_SANDBOX_CANDIDATE",
      "scope": "PUBLIC_SOURCE_SANDBOX_NON_EFFECT"
    }
  }
}
'),
('SALY_P4_SALY_BRANDBOOK_v1.md','SALY_BRANDBOOK_v1.md','text/markdown','# SALY — Manual operativo de identidad v1

**Dirección:** Confianza inteligente para tu progreso.

**Base aprobada:** v0.4.6 · 14/12/2026.

**Estado:** dirección aprobada por propietario; implementación P4 candidata de sandbox, sin activación productiva.

## 1. Posicionamiento
SALY conecta disponibilidad salarial, claridad y progreso personal. Para trabajadores: autonomía sin fricción; para Finanzas y RR. HH.: visibilidad, integración y trazabilidad. Tono claro, humano, concreto; no prometer beneficios financieros sin sustento contractual y medición.

## 2. Identidad fija
Activo obligatorio `01_SALY_PRINCIPAL_TRANSPARENTE.png`. SHA-256 `5573f0503ddb3dd1029221a9ee336d0e28155c392598286628dbf294da146995`. No redibujar, recolorear, deformar, recortar bytes ni generar el logo con IA. Mantener proporción y zona libre; usar escala CSS proporcional. Sin SVG maestro oficial acreditado; el Arco SALY es un recurso gráfico independiente, no un sustituto del logotipo.

## 3. Arquitectura cromática 80-15-5
| Rol | HEX | Uso |
|---|---|---|
| Lienzo | #FFFFFF | Dominante |
| Superficie técnica | #F6F8FA | Tarjetas |
| Borde | #DCE4E8 | 1 px |
| Tinta | #0F1E2E | Titulares y cifras, nunca fondos |
| Tinta secundaria | #475569 | Texto auxiliar |
| Ancla | #00C853 | Progreso e iconos |
| CTA | #008200 | Botón, texto #FFFFFF |
| Coral humano | #F26B52 | Foco B2C |
| Lima eléctrico | #B8F227 | Foco B2B |

Objetivo compositivo 80% superficies luminosas, 15% tinta, 5% foco; máximo 10% focal como tolerancia de diseño (no suma simultánea de porcentajes máximos). No se declara medición exacta de área. Máximo un acento secundario por campaña; verde core no cuenta como secundario. Cero fondos oscuros (`dark_surface_max=0.0`). Fotografías y logo quedan fuera del análisis de fondos CSS. Coral para texto grande, no texto pequeño sobre blanco; verde ancla/lima no usar para texto pequeño sobre blanco. Contraste de texto normal objetivo 4.5:1 y grande 3:1; no se afirma conformidad WCAG completa. CTA verde oscuro con blanco. Evitar grandes superficies pastel.

## 4. Tipografía y geometría
Inter 400/500/600/700; números tabulares, base 8 px, radios 8/12/14 px y 9999 px solo cápsulas. Los renders aprobados son referencias visuales, no una prueba de fuente Inter instalada ni de conformidad exacta con todos los tokens; validar migración antes de activar. No usar curvas de esquina decorativas fuera del recurso Arco SALY.

## 5. Gramática Arco SALY
Sonrisa abierta hacia arriba: extremos elevados y centro inferior en coordenadas SVG. Ejemplo `M 24 220 C 160 410, 342 440, 500 230`. Prohibido el puente invertido, rotación de 180°, deformación del logo y curvas ornamentales sin función. Trazo grueso de extremos redondeados, detrás del retrato; no tapar rostro ni texto. Social coral; Web lima con verde core; Slide verde core; móvil arco verde al 10% únicamente en saludo. No simular isotipo oficial con este trazo.

## 6. Contrato de canales
### App móvil — 390 × 844, sin fotografías
Orden congelado: logo izquierdo y campana derecha; «Hola, Cristhian» y «Tu control financiero, siempre claro»; arco sutil superior derecho; tarjeta blanca de liquidez con información, `S/ 1,200` y CTA de ancho completo; resumen en tres columnas (28 nov, S/ 350, cómo se calcula); «Descubre más en Saly» con Plus, Rewards y Beneficios; navegación Inicio, Historial, Explorar, Perfil. No alterar estructura por campañas. Plus #E8F8ED/#00A846; Rewards #FDF6E2 (superficie), #F5E4B3 (borde), #F59E0B (icono); Beneficios #F5EDFF/#7C3AED; Info #EFF8FF/#0284C7. Los tintes son exclusivos de microcomponentes de producto. La superficie y el icono Rewards coinciden con la App congelada. El borde tokenizado #F5E4B3 es el objetivo para la implementación; la maqueta congelada conserva el borde común #DCE4E8. No se modifica el PNG aprobado.

### Web B2B — 1440 × 900
Titular de liquidez integrada, «Progreso real» en CTA verde, tres métricas con borde, validación en tres pasos, foto en arco lima/core y CTA demo. Mantener espacio para tarjetas y texto. 100%, -48% y S/0 son datos de demostración hasta sustento comercial.

### Deck ejecutivo — 1600 × 900
Propuesta de liquidez inmediata para el equipo; tarjetas blancas, foco verde y retrato. La afirmación «sin impactar tu flujo de caja» requiere validar el modelo de fondeo y condiciones del cliente antes de publicación.

### Social — 1080 × 1350
Fondo blanco; énfasis «avanzar hoy.» coral, arco coral ascendente, comisión ilustrativa y CTA verde. Mantener texto separado del retrato; contraste del énfasis grande validable por pieza. No usar lima simultáneamente.

## 7. Fotografía y composición
Reutilizar `saly_workforce_daylight.png` (retrato sintético de estilo documental, no testimonio de persona real). Transparencia, luz neutra, anclaje CSS `bottom:0` dentro del contenedor en Web, Slide y Social. No alterar logo ni fotografía en este cierre. Evitar halos visibles, recortes de texto y superposición de tarjetas; confirmar visualmente a resolución nativa. Zero-Leak: el repositorio público admite exclusivamente código y declaraciones. Logo, retrato, PNG, HTML renderizados y recibos locales permanecen fuera del repositorio. El SDK exige rutas locales externas mediante SALY_LOGO_PATH, SALY_PHOTO_PATH, SALY_IDENTITY_LOCK_PATH y SALY_OUTPUT_DIR; el navegador sirve los activos desde memoria local sin acceso externo. Ejecutar renderer.py y luego qa_checks.py con las mismas variables. Chromium local en /usr/bin/chromium (opcional SALY_CHROMIUM_PATH).

## 8. QA, gobernanza y liberación
Reproducir HTML/CSS/SVG con Playwright local, comprobar identidad por SHA-256, resolución, activos, fondos, anclaje, recortes y readback de PNG. No confundir QA local con juicio independiente o autoridad del Harness. Conservar evidencia, hashes y manifiesto. El presupuesto 80-15-5 es una guía compositiva pendiente de medición objetiva, la auditoría actual comprueba un subconjunto DOM. P4 no modifica producción ni main. Acreditar publicación comercial, métricas, tipografía y contraste antes de despliegue. Cambios posteriores a la maqueta congelada requieren aprobación expresa.
'),
('SALY_P4_qa_final_p4.json','qa_final_p4.json','application/json','{
  "policy": "OFFICIAL_HASH_VERIFIED_ASSET",
  "dark_surface_area_max": 0.0,
  "logo_sha256": "5573f0503ddb3dd1029221a9ee336d0e28155c392598286628dbf294da146995",
  "photo_sha256": "9d0a2325a5a16f4a319136215d7b476811e40946c66ee938a889b82b67d65d62",
  "channels": [
    {
      "channel": "mobile",
      "png": "SALY_MASTER_MOBILE_390x844.png",
      "dimensions": [
        390,
        844
      ],
      "checks": {
        "dimensions": true,
        "official_logo": true,
        "photo_asset": true,
        "photo_bottom": true,
        "no_text_clipping": true,
        "allowed_backgrounds": true,
        "zero_dark_surface": true,
        "overflow_ok": true,
        "png_readback": true
      },
      "dark_surface_area": 0.0,
      "photo_bottom_gap_px": [],
      "clipped_text": [],
      "status": "PASS"
    },
    {
      "channel": "web",
      "png": "SALY_MASTER_WEB_B2B_1440x900.png",
      "dimensions": [
        1440,
        900
      ],
      "checks": {
        "dimensions": true,
        "official_logo": true,
        "photo_asset": true,
        "photo_bottom": true,
        "no_text_clipping": true,
        "allowed_backgrounds": true,
        "zero_dark_surface": true,
        "overflow_ok": true,
        "png_readback": true
      },
      "dark_surface_area": 0.0,
      "photo_bottom_gap_px": [
        1
      ],
      "clipped_text": [],
      "status": "PASS"
    },
    {
      "channel": "slide",
      "png": "SALY_MASTER_SLIDE_1600x900.png",
      "dimensions": [
        1600,
        900
      ],
      "checks": {
        "dimensions": true,
        "official_logo": true,
        "photo_asset": true,
        "photo_bottom": true,
        "no_text_clipping": true,
        "allowed_backgrounds": true,
        "zero_dark_surface": true,
        "overflow_ok": true,
        "png_readback": true
      },
      "dark_surface_area": 0.0,
      "photo_bottom_gap_px": [
        1
      ],
      "clipped_text": [],
      "status": "PASS"
    },
    {
      "channel": "social",
      "png": "SALY_MASTER_SOCIAL_1080x1350.png",
      "dimensions": [
        1080,
        1350
      ],
      "checks": {
        "dimensions": true,
        "official_logo": true,
        "photo_asset": true,
        "photo_bottom": true,
        "no_text_clipping": true,
        "allowed_backgrounds": true,
        "zero_dark_surface": true,
        "overflow_ok": true,
        "png_readback": true
      },
      "dark_surface_area": 0.0,
      "photo_bottom_gap_px": [
        1
      ],
      "clipped_text": [],
      "status": "PASS"
    }
  ],
  "passed": 4,
  "summary": {
    "pass": 4,
    "fail": 0
  },
  "scope": "Local candidate QA with DOM audit, bottom-anchor verification, clipping checks and pixel-identical rerender.",
  "version": "v0.4.6-P4",
  "social_arc_orientation": "OPEN_UPWARD_ALREADY_PRESENT",
  "unchanged_four_pngs": true,
  "color_ratio_exact_verified": false,
  "canonical_harness_verified": false,
  "commercial_claims_verified": false,
  "limitations": [
    "Local candidate QA, not canonical harness",
    "Existing renderer uses font fallback and weights beyond P4 token; no visual changes authorized",
    "DOM audit is bounded and not full accessibility certification",
    "Rewards surface and icon match frozen App; new border token #F5E4B3 is implementation target, frozen border #DCE4E8 unchanged",
    "External asset replay uses max one 8-bit channel level and max 0.01% changed pixels; approved files are hash-verified and not modified"
  ],
  "rewards_homologation": {
    "surface": "#FDF6E2",
    "border": "#F5E4B3",
    "icon": "#F59E0B",
    "frozen_border": "#DCE4E8",
    "frozen_png_modified": false
  },
  "external_asset_replay": {
    "passed": 4,
    "fail": 0,
    "channels": [
      {
        "channel": "mobile",
        "png": "SALY_MASTER_MOBILE_390x844.png",
        "status": "PASS",
        "png_sha256": "bcda324da7391518bc6d1b1353624bad6716541c0ad564762acb7e4fcb2a390c",
        "html_sha256": "71f51c0bfc6532c99299c9ebf4664e2922646b511fce05c98a37d91452a31891",
        "raster_replay": {
          "changed_pixels": 0,
          "max_channel_delta": 0,
          "pixel_identical": true,
          "limit_fraction": 0.0001,
          "limit_channel_delta": 1
        },
        "approved_png_comparison": {
          "changed_pixels": 0,
          "max_channel_delta": 0,
          "pixel_identical": true
        },
        "checks": {
          "dimensions": true,
          "official_logo": true,
          "photo_asset": true,
          "photo_bottom": true,
          "no_text_clipping": true,
          "allowed_backgrounds": true,
          "zero_dark_surface": true,
          "overflow_ok": true,
          "png_readback": true
        }
      },
      {
        "channel": "web",
        "png": "SALY_MASTER_WEB_B2B_1440x900.png",
        "status": "PASS",
        "png_sha256": "5d7e69988d0f43947b3b4e21a243eaa699a7bda7df57dc9a5e05949c2f8732f9",
        "html_sha256": "dc1f985a96f7ec4ac17abe3466db775191a5ad085ed5940c07a8d939259186e3",
        "raster_replay": {
          "changed_pixels": 0,
          "max_channel_delta": 0,
          "pixel_identical": true,
          "limit_fraction": 0.0001,
          "limit_channel_delta": 1
        },
        "approved_png_comparison": {
          "changed_pixels": 0,
          "max_channel_delta": 0,
          "pixel_identical": true
        },
        "checks": {
          "dimensions": true,
          "official_logo": true,
          "photo_asset": true,
          "photo_bottom": true,
          "no_text_clipping": true,
          "allowed_backgrounds": true,
          "zero_dark_surface": true,
          "overflow_ok": true,
          "png_readback": true
        }
      },
      {
        "channel": "slide",
        "png": "SALY_MASTER_SLIDE_1600x900.png",
        "status": "PASS",
        "png_sha256": "e5a7dbea55b1ec42fa0b5cbfea9e0c43ce2a9f4f5de1c9337cd2380af2c5aa74",
        "html_sha256": "3e5d334a38452304f0b0e1c65799d1e002280a8c8134c86d0376a08668bc96a6",
        "raster_replay": {
          "changed_pixels": 51,
          "max_channel_delta": 1,
          "pixel_identical": false,
          "limit_fraction": 0.0001,
          "limit_channel_delta": 1
        },
        "approved_png_comparison": {
          "changed_pixels": 0,
          "max_channel_delta": 0,
          "pixel_identical": true
        },
        "checks": {
          "dimensions": true,
          "official_logo": true,
          "photo_asset": true,
          "photo_bottom": true,
          "no_text_clipping": true,
          "allowed_backgrounds": true,
          "zero_dark_surface": true,
          "overflow_ok": true,
          "png_readback": true
        }
      },
      {
        "channel": "social",
        "png": "SALY_MASTER_SOCIAL_1080x1350.png",
        "status": "PASS",
        "png_sha256": "39054dd45109de3f2eea1c6e5e7656749006c13cfb9f3695a51114f2d3bd2540",
        "html_sha256": "c1fa226e203892da4bf1592df85b3616e6df9f7994df362a6add555f0c097b90",
        "raster_replay": {
          "changed_pixels": 0,
          "max_channel_delta": 0,
          "pixel_identical": true,
          "limit_fraction": 0.0001,
          "limit_channel_delta": 1
        },
        "approved_png_comparison": {
          "changed_pixels": 44,
          "max_channel_delta": 1,
          "pixel_identical": false
        },
        "checks": {
          "dimensions": true,
          "official_logo": true,
          "photo_asset": true,
          "photo_bottom": true,
          "no_text_clipping": true,
          "allowed_backgrounds": true,
          "zero_dark_surface": true,
          "overflow_ok": true,
          "png_readback": true
        }
      }
    ],
    "browser": "Chromium local --disable-gpu",
    "network": "all browser requests intercepted; only two local assets served",
    "private_binaries_committed": false
  },
  "manifest_sha256": {
    "approved_private_artifacts": {
      "SALY_MASTER_MOBILE_390x844.png": "bcda324da7391518bc6d1b1353624bad6716541c0ad564762acb7e4fcb2a390c",
      "SALY_MASTER_WEB_B2B_1440x900.png": "5d7e69988d0f43947b3b4e21a243eaa699a7bda7df57dc9a5e05949c2f8732f9",
      "SALY_MASTER_SLIDE_1600x900.png": "e5a7dbea55b1ec42fa0b5cbfea9e0c43ce2a9f4f5de1c9337cd2380af2c5aa74",
      "SALY_MASTER_SOCIAL_1080x1350.png": "c5f3c118f45431a65650b40643af00dd3e10265aaf0024954eb271a2529b11cc",
      "01_SALY_PRINCIPAL_TRANSPARENTE.png": "5573f0503ddb3dd1029221a9ee336d0e28155c392598286628dbf294da146995",
      "saly_workforce_daylight.png": "9d0a2325a5a16f4a319136215d7b476811e40946c66ee938a889b82b67d65d62"
    },
    "public_files": {
      "sandbox_runs/saly_v04_final/saly_design_tokens.w3c.json": "905ee28be9824b0e9a4f3d549ebd570dd0df77249027f1409440b59b2951cf43",
      "sandbox_runs/saly_v04_final/SALY_BRANDBOOK_v1.md": "24ec57c06692e848e9edea564dd2e33abcada470d95a1e7509aa0c68172879e4",
      "sandbox_runs/saly_v04_final/sdk/visual_engine/renderer.py": "891ab8a3e797591e9e150aeffae39d848a5a63807646f185282d5a9431022511",
      "sandbox_runs/saly_v04_final/sdk/visual_engine/qa_checks.py": "6ef63c6a9d5c9f74b152395ab23e629fc42ae88c3ba4d5170312e26a744dce32",
      "supabase/sandbox/saly_design_tokens.w3c.json": "905ee28be9824b0e9a4f3d549ebd570dd0df77249027f1409440b59b2951cf43"
    }
  },
  "persistence_scope": "PUBLIC_SOURCE_SANDBOX_NON_EFFECT; ZERO_COST_ONLY; no main merge; no production activation"
}
')) AS x(code,name,mime,body) LOOP
 INSERT INTO saly.documentos(codigo,nombre_archivo,mime_type,tamano_bytes,sha256,origen,tipo,contenido_extraido,binario_persistido,estado_persistencia,metadata)
 VALUES(r.code,r.name,r.mime,octet_length(convert_to(r.body,'UTF8')),encode(extensions.digest(convert_to(r.body,'UTF8'),'sha256'),'hex'),'SALY_P4_APPROVED_SOURCE','DERIVADO',jsonb_build_object('text',r.body),false,'CONTENIDO_LOGICO_COMPLETO',jsonb_build_object('decision_id',d));
 END LOOP;
 INSERT INTO visual.standards(brand_code,standard_code,kind) VALUES('SALY','SALY_P4_MASTER_V046','BRAND') RETURNING id INTO st;
 INSERT INTO visual.standard_versions(standard_id,brand_code,kind,version,manifest_json,state) VALUES(st,'SALY','BRAND','0.4.6',v_manifest,'CANDIDATE') RETURNING id INTO sv;
 SELECT manifest_sha256 INTO STRICT v_sha FROM visual.standard_versions WHERE id=sv;
 IF v_sha IS DISTINCT FROM encode(extensions.digest(v_manifest::text,'sha256'),'hex') THEN RAISE EXCEPTION 'P5_GENERATED_HASH_MISMATCH'; END IF;
 -- provenance is immutable text; typed JSON is validated by the reader, not by the legacy guard.
 INSERT INTO saly.creative_context_sets(project_id,code,version_label,mode,state,provenance)
 VALUES(p,'SALY_P4_CANDIDATE_CTX','0.4.6','EXPLORE','DRAFT',jsonb_build_object('standard_version_id',sv,'manifest_sha256',v_sha,'scope','PUBLIC_SOURCE_SANDBOX_NON_EFFECT')::text) RETURNING id INTO ctx;
 INSERT INTO saly.creative_context_tokens(context_set_id,identity_version_id,role,value_sha256)
 SELECT ctx,version_id,'OFFICIAL',encode(extensions.digest(value_json::text,'sha256'),'hex') FROM saly.v_identity_current
 WHERE project_code='SALY-001' AND channel_code='GLOBAL' AND audience_code='ALL' AND ((element_code='color.brand.primary' AND value_json->>'value'='#00C853') OR (element_code='color.action.primary.bg' AND value_json->>'value'='#008200'));
 IF (SELECT count(*) FROM saly.creative_context_tokens WHERE context_set_id=ctx AND role='OFFICIAL')<>2 THEN RAISE EXCEPTION 'P5_ANCHOR_COUNT_MISMATCH'; END IF;
 -- BEGIN SALY COMPOSITION SUCCESSOR
 v_composition:='{"schema":"saly.channel_composition.v1","version":"0.4.7","parent":"0.4.6","scope":"CANDIDATE_NON_EFFECT","effect_authority":false,"recipes":{"SOCIAL":{"variant":"01_editorial","arc_policy":"NO_LARGE_ARC","dimensions":[1080,1350]},"WEB_B2B":{"variant":"02_bento","arc_policy":"NO_LARGE_ARC","dimensions":[1440,900]},"SLIDE":{"variant":"03_lineal","arc_policy":"NO_LARGE_ARC","dimensions":[1600,900]},"MOBILE":{"variant":"FROZEN_BASELINE","arc_policy":"FROZEN_MOBILE_GREETING_ONLY","dimensions":[390,844]}}}'::jsonb;
 v_successor:=jsonb_set(v_manifest,ARRAY['$extensions','saly.composition'],v_composition,true);
 INSERT INTO visual.standard_versions(standard_id,brand_code,kind,version,parent_version_id,manifest_json,state)
 VALUES(st,'SALY','BRAND',v_composition->>'version',sv,v_successor,'CANDIDATE') RETURNING id INTO v_successor_id;
 SELECT manifest_sha256 INTO STRICT v_successor_sha FROM visual.standard_versions WHERE id=v_successor_id;
 IF v_successor_sha IS DISTINCT FROM encode(extensions.digest(v_successor::text,'sha256'),'hex') OR v_successor_sha=v_sha THEN RAISE EXCEPTION 'SALY_SUCCESSOR_HASH_MISMATCH'; END IF;
 INSERT INTO saly.creative_context_sets(project_id,code,version_label,mode,state,provenance)
 VALUES(p,'SALY_P4_CANDIDATE_CTX',v_composition->>'version','EXPLORE','DRAFT',jsonb_build_object('standard_version_id',v_successor_id,'manifest_sha256',v_successor_sha,'scope','PUBLIC_SOURCE_SANDBOX_NON_EFFECT')::text) RETURNING id INTO v_successor_ctx;
 INSERT INTO saly.creative_context_tokens(context_set_id,identity_version_id,role,value_sha256)
 SELECT v_successor_ctx,identity_version_id,role,value_sha256 FROM saly.creative_context_tokens WHERE context_set_id=ctx AND role='OFFICIAL';
 IF (SELECT count(*) FROM saly.creative_context_tokens WHERE context_set_id=v_successor_ctx AND role='OFFICIAL')<>2 THEN RAISE EXCEPTION 'SALY_SUCCESSOR_ANCHOR_COUNT_MISMATCH'; END IF;
 IF NOT EXISTS(SELECT 1 FROM visual.standard_versions WHERE id=v_successor_id AND parent_version_id=sv AND state='CANDIDATE' AND manifest_json=v_successor AND manifest_sha256=v_successor_sha) THEN RAISE EXCEPTION 'SALY_SUCCESSOR_READBACK_MISMATCH'; END IF;
 -- END SALY COMPOSITION SUCCESSOR
 -- Catalog candidate semantic leaves. Never replace previous active values or attach unapproved leaves to legacy context guard.
 FOR r IN WITH RECURSIVE nodes(path,node) AS (SELECT ARRAY[]::text[],v_manifest UNION ALL SELECT n.path||e.key,e.value FROM nodes n CROSS JOIN LATERAL jsonb_each(CASE WHEN jsonb_typeof(n.node)='object' AND NOT n.node?'$value' THEN n.node ELSE '{}'::jsonb END) e WHERE left(e.key,1)<>'$') SELECT array_to_string(path,'.') AS code,node->'$value' AS val,node->>'$type' AS typ FROM nodes WHERE node?'$value' LOOP
 INSERT INTO saly.identity_elements(project_id,code,family,value_type,name,status,decision_id,metadata)
 VALUES(p,'candidate.saly_p4_v046.'||r.code,CASE WHEN r.typ='color' THEN 'COLOR' WHEN r.typ IN ('fontFamily','fontWeight') THEN 'TYPOGRAPHY' WHEN r.code LIKE 'space.%' THEN 'SPACING' ELSE 'LAYOUT' END,'JSON',r.code,'DRAFT',d,jsonb_build_object('standard_version_id',sv)) RETURNING id INTO eid;
 INSERT INTO saly.identity_versions(element_id,version_number,value_json,approval_status,decision_id,metadata)
 VALUES(eid,1,jsonb_build_object('value',r.val),'CANDIDATE',d,jsonb_build_object('standard_version_id',sv,'dtcg_type',r.typ));
 END LOOP;
 INSERT INTO saly.evidencias(codigo,tipo,titulo,descripcion,referencia,hechos,estado) VALUES('SALY_P4_QA_V046','QA','QA P4 de referencia','Evidencia histórica P4; no acredita P5 PG17.','sandbox_runs/saly_v04_final/qa_final_p4.json','{
  "policy": "OFFICIAL_HASH_VERIFIED_ASSET",
  "dark_surface_area_max": 0.0,
  "logo_sha256": "5573f0503ddb3dd1029221a9ee336d0e28155c392598286628dbf294da146995",
  "photo_sha256": "9d0a2325a5a16f4a319136215d7b476811e40946c66ee938a889b82b67d65d62",
  "channels": [
    {
      "channel": "mobile",
      "png": "SALY_MASTER_MOBILE_390x844.png",
      "dimensions": [
        390,
        844
      ],
      "checks": {
        "dimensions": true,
        "official_logo": true,
        "photo_asset": true,
        "photo_bottom": true,
        "no_text_clipping": true,
        "allowed_backgrounds": true,
        "zero_dark_surface": true,
        "overflow_ok": true,
        "png_readback": true
      },
      "dark_surface_area": 0.0,
      "photo_bottom_gap_px": [],
      "clipped_text": [],
      "status": "PASS"
    },
    {
      "channel": "web",
      "png": "SALY_MASTER_WEB_B2B_1440x900.png",
      "dimensions": [
        1440,
        900
      ],
      "checks": {
        "dimensions": true,
        "official_logo": true,
        "photo_asset": true,
        "photo_bottom": true,
        "no_text_clipping": true,
        "allowed_backgrounds": true,
        "zero_dark_surface": true,
        "overflow_ok": true,
        "png_readback": true
      },
      "dark_surface_area": 0.0,
      "photo_bottom_gap_px": [
        1
      ],
      "clipped_text": [],
      "status": "PASS"
    },
    {
      "channel": "slide",
      "png": "SALY_MASTER_SLIDE_1600x900.png",
      "dimensions": [
        1600,
        900
      ],
      "checks": {
        "dimensions": true,
        "official_logo": true,
        "photo_asset": true,
        "photo_bottom": true,
        "no_text_clipping": true,
        "allowed_backgrounds": true,
        "zero_dark_surface": true,
        "overflow_ok": true,
        "png_readback": true
      },
      "dark_surface_area": 0.0,
      "photo_bottom_gap_px": [
        1
      ],
      "clipped_text": [],
      "status": "PASS"
    },
    {
      "channel": "social",
      "png": "SALY_MASTER_SOCIAL_1080x1350.png",
      "dimensions": [
        1080,
        1350
      ],
      "checks": {
        "dimensions": true,
        "official_logo": true,
        "photo_asset": true,
        "photo_bottom": true,
        "no_text_clipping": true,
        "allowed_backgrounds": true,
        "zero_dark_surface": true,
        "overflow_ok": true,
        "png_readback": true
      },
      "dark_surface_area": 0.0,
      "photo_bottom_gap_px": [
        1
      ],
      "clipped_text": [],
      "status": "PASS"
    }
  ],
  "passed": 4,
  "summary": {
    "pass": 4,
    "fail": 0
  },
  "scope": "Local candidate QA with DOM audit, bottom-anchor verification, clipping checks and pixel-identical rerender.",
  "version": "v0.4.6-P4",
  "social_arc_orientation": "OPEN_UPWARD_ALREADY_PRESENT",
  "unchanged_four_pngs": true,
  "color_ratio_exact_verified": false,
  "canonical_harness_verified": false,
  "commercial_claims_verified": false,
  "limitations": [
    "Local candidate QA, not canonical harness",
    "Existing renderer uses font fallback and weights beyond P4 token; no visual changes authorized",
    "DOM audit is bounded and not full accessibility certification",
    "Rewards surface and icon match frozen App; new border token #F5E4B3 is implementation target, frozen border #DCE4E8 unchanged",
    "External asset replay uses max one 8-bit channel level and max 0.01% changed pixels; approved files are hash-verified and not modified"
  ],
  "rewards_homologation": {
    "surface": "#FDF6E2",
    "border": "#F5E4B3",
    "icon": "#F59E0B",
    "frozen_border": "#DCE4E8",
    "frozen_png_modified": false
  },
  "external_asset_replay": {
    "passed": 4,
    "fail": 0,
    "channels": [
      {
        "channel": "mobile",
        "png": "SALY_MASTER_MOBILE_390x844.png",
        "status": "PASS",
        "png_sha256": "bcda324da7391518bc6d1b1353624bad6716541c0ad564762acb7e4fcb2a390c",
        "html_sha256": "71f51c0bfc6532c99299c9ebf4664e2922646b511fce05c98a37d91452a31891",
        "raster_replay": {
          "changed_pixels": 0,
          "max_channel_delta": 0,
          "pixel_identical": true,
          "limit_fraction": 0.0001,
          "limit_channel_delta": 1
        },
        "approved_png_comparison": {
          "changed_pixels": 0,
          "max_channel_delta": 0,
          "pixel_identical": true
        },
        "checks": {
          "dimensions": true,
          "official_logo": true,
          "photo_asset": true,
          "photo_bottom": true,
          "no_text_clipping": true,
          "allowed_backgrounds": true,
          "zero_dark_surface": true,
          "overflow_ok": true,
          "png_readback": true
        }
      },
      {
        "channel": "web",
        "png": "SALY_MASTER_WEB_B2B_1440x900.png",
        "status": "PASS",
        "png_sha256": "5d7e69988d0f43947b3b4e21a243eaa699a7bda7df57dc9a5e05949c2f8732f9",
        "html_sha256": "dc1f985a96f7ec4ac17abe3466db775191a5ad085ed5940c07a8d939259186e3",
        "raster_replay": {
          "changed_pixels": 0,
          "max_channel_delta": 0,
          "pixel_identical": true,
          "limit_fraction": 0.0001,
          "limit_channel_delta": 1
        },
        "approved_png_comparison": {
          "changed_pixels": 0,
          "max_channel_delta": 0,
          "pixel_identical": true
        },
        "checks": {
          "dimensions": true,
          "official_logo": true,
          "photo_asset": true,
          "photo_bottom": true,
          "no_text_clipping": true,
          "allowed_backgrounds": true,
          "zero_dark_surface": true,
          "overflow_ok": true,
          "png_readback": true
        }
      },
      {
        "channel": "slide",
        "png": "SALY_MASTER_SLIDE_1600x900.png",
        "status": "PASS",
        "png_sha256": "e5a7dbea55b1ec42fa0b5cbfea9e0c43ce2a9f4f5de1c9337cd2380af2c5aa74",
        "html_sha256": "3e5d334a38452304f0b0e1c65799d1e002280a8c8134c86d0376a08668bc96a6",
        "raster_replay": {
          "changed_pixels": 51,
          "max_channel_delta": 1,
          "pixel_identical": false,
          "limit_fraction": 0.0001,
          "limit_channel_delta": 1
        },
        "approved_png_comparison": {
          "changed_pixels": 0,
          "max_channel_delta": 0,
          "pixel_identical": true
        },
        "checks": {
          "dimensions": true,
          "official_logo": true,
          "photo_asset": true,
          "photo_bottom": true,
          "no_text_clipping": true,
          "allowed_backgrounds": true,
          "zero_dark_surface": true,
          "overflow_ok": true,
          "png_readback": true
        }
      },
      {
        "channel": "social",
        "png": "SALY_MASTER_SOCIAL_1080x1350.png",
        "status": "PASS",
        "png_sha256": "39054dd45109de3f2eea1c6e5e7656749006c13cfb9f3695a51114f2d3bd2540",
        "html_sha256": "c1fa226e203892da4bf1592df85b3616e6df9f7994df362a6add555f0c097b90",
        "raster_replay": {
          "changed_pixels": 0,
          "max_channel_delta": 0,
          "pixel_identical": true,
          "limit_fraction": 0.0001,
          "limit_channel_delta": 1
        },
        "approved_png_comparison": {
          "changed_pixels": 44,
          "max_channel_delta": 1,
          "pixel_identical": false
        },
        "checks": {
          "dimensions": true,
          "official_logo": true,
          "photo_asset": true,
          "photo_bottom": true,
          "no_text_clipping": true,
          "allowed_backgrounds": true,
          "zero_dark_surface": true,
          "overflow_ok": true,
          "png_readback": true
        }
      }
    ],
    "browser": "Chromium local --disable-gpu",
    "network": "all browser requests intercepted; only two local assets served",
    "private_binaries_committed": false
  },
  "manifest_sha256": {
    "approved_private_artifacts": {
      "SALY_MASTER_MOBILE_390x844.png": "bcda324da7391518bc6d1b1353624bad6716541c0ad564762acb7e4fcb2a390c",
      "SALY_MASTER_WEB_B2B_1440x900.png": "5d7e69988d0f43947b3b4e21a243eaa699a7bda7df57dc9a5e05949c2f8732f9",
      "SALY_MASTER_SLIDE_1600x900.png": "e5a7dbea55b1ec42fa0b5cbfea9e0c43ce2a9f4f5de1c9337cd2380af2c5aa74",
      "SALY_MASTER_SOCIAL_1080x1350.png": "c5f3c118f45431a65650b40643af00dd3e10265aaf0024954eb271a2529b11cc",
      "01_SALY_PRINCIPAL_TRANSPARENTE.png": "5573f0503ddb3dd1029221a9ee336d0e28155c392598286628dbf294da146995",
      "saly_workforce_daylight.png": "9d0a2325a5a16f4a319136215d7b476811e40946c66ee938a889b82b67d65d62"
    },
    "public_files": {
      "sandbox_runs/saly_v04_final/saly_design_tokens.w3c.json": "905ee28be9824b0e9a4f3d549ebd570dd0df77249027f1409440b59b2951cf43",
      "sandbox_runs/saly_v04_final/SALY_BRANDBOOK_v1.md": "24ec57c06692e848e9edea564dd2e33abcada470d95a1e7509aa0c68172879e4",
      "sandbox_runs/saly_v04_final/sdk/visual_engine/renderer.py": "891ab8a3e797591e9e150aeffae39d848a5a63807646f185282d5a9431022511",
      "sandbox_runs/saly_v04_final/sdk/visual_engine/qa_checks.py": "6ef63c6a9d5c9f74b152395ab23e629fc42ae88c3ba4d5170312e26a744dce32",
      "supabase/sandbox/saly_design_tokens.w3c.json": "905ee28be9824b0e9a4f3d549ebd570dd0df77249027f1409440b59b2951cf43"
    }
  },
  "persistence_scope": "PUBLIC_SOURCE_SANDBOX_NON_EFFECT; ZERO_COST_ONLY; no main merge; no production activation"
}
'::jsonb,'REFERENCIAL');
 INSERT INTO transversal.error_knowledge(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context)
 VALUES('SALY-SEALED-CONTEXT-W3C-BINDING-001','VALIDATION','Contextos sellados y manifiesto visual versionado','El contexto histórico no admite payload W3C ni namespaces nuevos directamente.','El guard legado limita los roles y el sellado exige dos oficiales; el manifiesto reside en otro catálogo.','SEALED_CONTEXT_WITH_EXTERNAL_VERSIONED_MANIFEST','Reutilizar los dos anclajes existentes; vincular el manifiesto candidato por identidad y digest, validar en consumidor y preservar los contextos sellados.','Hallazgo de catálogo y guards verificado por SELECT. Prueba funcional PG17 y consumo real aún no acreditados.','HIGH','ACTIVO','creative_context_token_guard_l2a; visual.standard_versions; creative_context_set_guard_l2a','DESIGN',ARRAY['GPT_NATIVE','PROGRAMADOR'],'R2_NO_VE','PROCESS_DEPENDENT','SALY P5')
 ON CONFLICT(codigo) DO NOTHING;
 INSERT INTO transversal.error_knowledge(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context)
 VALUES('VISUAL-GENERATED-COLUMN-REPLAY-001','VALIDATION','Replay de columnas generadas','Confundir expresiones generadas con DEFAULT invalida el replay.','No distinguir pg_attribute.attgenerated de attidentity y pg_attrdef.','CATALOG_GENERATED_COLUMN_REPLAY','Preservar GENERATED ALWAYS AS STORED; omitir hash en INSERT y validar SELECT; ejecutar PG17 desechable y diferenciar activos sinteticos de oficiales.','Catalogo real attgenerated=s; CI candidato pendiente.','HIGH','ACTIVO','visual.standard_versions.manifest_sha256','IMPLEMENTATION',ARRAY['GPT_NATIVE','PROGRAMADOR'],'R2_NO_VE','PROCESS_DEPENDENT','SALY P5') ON CONFLICT(codigo) DO NOTHING;
 -- Reuse the existing governance finding rather than create another duplicate.
 UPDATE transversal.error_knowledge
 SET evidencia=coalesce(evidencia,'')||E'\n[SALY P5] ordinary pull_request workflows differ: unlisted auxiliary PG17 workflow. Repair: reuse admitted SALY creative PG17 carrier without changing the entrypoint allowlist.',
     frecuencia=frecuencia+1
 WHERE codigo='PE10_C6_UNAUTHORIZED_GITHUB_WORKFLOW_ENTRYPOINT_V1'
 AND position('[SALY P5] ordinary pull_request workflows differ' in coalesce(evidencia,''))=0;
 INSERT INTO transversal.error_knowledge(codigo,categoria,titulo,descripcion,causa_raiz,patron,prevencion,validacion,severidad,estado,evidencia,lifecycle_phase,consumer_role,root_cause_family,detectability,source_context)
 VALUES('CI-RUNNER-BROWSER-OS-COMPATIBILITY-001','VALIDATION','Compatibilidad del runner y navegador fijado','La instalacion de Chromium fallo antes de ejecutar la prueba.','ubuntu-latest cambio a Ubuntu 26.04; Playwright fijado no soporta esa imagen.','CI_FLOATING_RUNNER_PINNED_BROWSER_DRIFT','Fijar runner compatible y comprobar instalacion del navegador antes de la prueba; mantener dependencias reproducibles y no declarar PASS por instalacion parcial.','Error: ERROR: Playwright does not support chromium on ubuntu26.04-x64. Reparacion candidata: ubuntu-24.04. Revalidacion CI pendiente.','HIGH','ACTIVO','SALY P5 isolated PG17: playwright install --with-deps chromium','IMPLEMENTATION',ARRAY['GPT_NATIVE','PROGRAMADOR'],'R2_NO_VE','PROCESS_DEPENDENT','SALY P5') ON CONFLICT(codigo) DO NOTHING;
 SELECT jsonb_build_object('contexts',(SELECT jsonb_agg(to_jsonb(c) ORDER BY c.id) FROM saly.creative_context_sets c WHERE c.state='SEALED'),'links',(SELECT jsonb_agg(to_jsonb(t) ORDER BY t.context_set_id,t.identity_version_id) FROM saly.creative_context_tokens t JOIN saly.creative_context_sets c ON c.id=t.context_set_id WHERE c.state='SEALED'),'orders',(SELECT jsonb_agg(to_jsonb(o) ORDER BY o.id) FROM saly.creative_orders o),'activations',(SELECT jsonb_agg(to_jsonb(a) ORDER BY a.id) FROM visual.standard_activations a)) INTO after_history;
 IF before_history IS DISTINCT FROM after_history THEN RAISE EXCEPTION 'P5_HISTORICAL_MUTATION'; END IF;
 IF NOT EXISTS(SELECT 1 FROM visual.standard_versions WHERE id=sv AND state='CANDIDATE' AND manifest_json=v_manifest AND manifest_sha256=v_sha) THEN RAISE EXCEPTION 'P5_MANIFEST_READBACK_MISMATCH'; END IF;
END $p5$;
COMMIT;
