# SALY · Gestión de adelantos

**Una excepción permite disponer durante una ventana. Una bolsa aporta saldo.** Si Ana tiene S/ 40 extraordinarios y la empresa bloquea los retiros, la bolsa por sí sola no le permite retirar. Si recibe una excepción válida, todavía se evalúan los límites y las reservas.

## AS-IS y decisiones

Lectura SALY del 22/12/2026. Fuentes por código en `saly.decisiones`, `saly.reglas` y `saly.nucleo_regla_versiones`. Las RGL citadas son candidatas v1. El análisis no acredita ejecución productiva.

| Fuente | Decisión o límite que se reutiliza |
|---|---|
| SALY-DEC-044 · SALY-RGL-006/007 | Separar generación y disposición. La excepción está limitada a la persona y la ventana autorizadas. No desbloquea a la empresa. |
| SALY-DEC-045 · SALY-RGL-008 | Bolsa por colaborador, ciclo o fecha. No alterar sueldo, porcentaje, curva ni configuración. El remanente vence salvo regla expresa. |
| SALY-RGL-013 | Empresa u operador de plataforma con permiso específico. Registrar identidad, actor, alcance, motivo y evidencia. El rol solo no basta. |
| SALY-DEC-046 y 049 · SALY-RGL-009/014 | VARIABLE_UPLOAD es base ordinaria. Saly Plus adelanta disponibilidad sin subir el tope. Ninguno es saldo extraordinario. |
| SALY-DEC-048 · SALY-RGL-004/012 | EXTRA_FIRST_BY_EXPIRY es la prioridad propuesta, parametrizable. Trazar cada bolsa consumida. Conservar límites, reservas, fecha de cálculo y versión de configuración. |
| SALY-DEC-036/037 | Estados de adelanto candidatos y transiciones auditables. La autorización del registro no cambia por sí sola el estado de un adelanto. |

## TO-BE · Proceso evaluado

Procesos · EXEC-PROFILE-GATE2-1796B3F81D2667D18330ED21 · 11/11 COMPLETED · PASS_REVIEWED_CURRENT_CONTEXT. [Router](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6642) → [entregable y G05](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6651) → [juicio en el mismo contexto](https://github.com/cristhianlujan/claude-persona-lf-patch/issues/6653). Huella del candidato `d2918ea6a38a503075bf357f2d6baddb9f8e7b94c30c424a9bbcc50fe10d9be5`.

| Paso | Responsable y acción | Resultado |
|---|---|---|
| 1 | Solicitante identifica empresa, persona, tipo, vigencia, motivo y evidencia. Para bolsa agrega importe. | Solicitud delimitada a un colaborador. |
| 2 | Responsable autorizado contrasta identidad, permiso específico, alcance y datos temporales. | Lista completa de incumplimientos, incluso si falla el permiso. |
| 3 | Validación de registro separa los dos tipos. | Con fallos o caso indefinido, RECHAZADO con todas las causas y acciones. Sin impacto. |
| 4A | Para excepción se acota titular y período. | APROBADO permite evaluar el retiro sin ese impedimento en la ventana. No otorga dinero. |
| 4B | Para saldo se identifica bolsa separada y vencimiento. | APROBADO reconoce la bolsa. No habilita el retiro automáticamente. |
| 5 | Al retirar se vuelven a contrastar vigencia, disposición, límites, consumos y reservas. | Si corresponde, imputar según política acreditada y registrar origen e importe. Al vencer, excluir el remanente sin regla expresa de arrastre. |

Los únicos resultados de registro son APROBADO y RECHAZADO. Vigencia, consumo y vencimiento describen hechos posteriores. La autorización no ejecuta desembolsos.

## Errores y pruebas propuestas

| Caso | Acción esperada |
|---|---|
| Permiso personal válido con retiro bloqueado | Levantar solo el impedimento de disposición de esa persona en esa ventana, sujeto a los demás límites |
| Empresa sin permission_code y sin motivo | RECHAZADO por ambas causas, presentar permiso específico y motivo |
| Extra vigente con disposición bloqueada sin excepción | No autorizar retiro por tener saldo extra |
| Vencen S/ 15 sin regla de arrastre | Excluir los S/ 15 del ciclo siguiente |
| Política EXTRA_FIRST_BY_EXPIRY, retiro de S/ 50 con bolsas de S/ 20 y S/ 10 de distinto vencimiento y normal suficiente | Consumir 20 y 10 por vencimiento y 20 normales. Trazar los tres orígenes |
| Vigencia indefinida | RECHAZADO, precisar ciclo o fecha |
| Permiso ajeno o caducado | No conceder excepción. Acreditar titular y período correctos. |
| Retiro sin traza suficiente | No aceptar el cálculo. Reconstruir configuración, consumos, reservas y versión. |

## Candidata SALY-GAD-001 para R2

**Condición** · Una transferencia pretende incorporar a otro ciclo un remanente vencido sin regla expresa aplicable. **Efecto** · BLOQUEAR el arrastre, excluir el remanente del nuevo disponible y conservar evidencia del vencimiento. Si se trata de una solicitud, devolver RECHAZADO con todas las causas. **Autoridad** · SALY-DEC-045. RGL-008 ya cubre uso fuera de vigencia y evasión del bloqueo. Esta propuesta controla el traslado entre ciclos antes del uso.

**Parámetros** · Empresa, persona, bolsa, ciclo origen y destino, corte efectivo, remanente y referencia de regla aplicable. Sin días de gracia implícitos.

**Pruebas** · Con S/ 15 vencidos y sin regla, bloquear traslado. Con regla expresa acreditada, evaluar sus términos sin conceder autorización automática. Con remanente cero no generar movimiento. Si R2 comprueba que RGL-008 también cubre el traslado, incorporar los casos a esa regla y omitir el alta.

## Catálogo de propuesta para #6588

Fragmento de catálogo para negocio saly, operación proponer, versión inicial 0 y hash nulo. Reutilizar ADELANTO y nueve hechos existentes. Solo se propone un hecho nuevo. R2 verifica autoridad y ausencia de colisiones antes de tramitarlo.

```json
{
  "nodos": [
    {
      "codigo": "GESTION_ADELANTOS",
      "padre": "ADELANTO",
      "nivel": "MODULO",
      "nota": "Excepciones de disposición y saldo extraordinario"
    }
  ],
  "familias": [
    {
      "codigo": "GESTION_ADELANTOS",
      "dominio": "NEGOCIO",
      "origen": "NUEVA",
      "descripcion": "Autorización temporal y vigencia por trabajador y ciclo",
      "estado": "EN_FORMACION",
      "min_pruebas": 2,
      "tipo": "NEGOCIO"
    }
  ],
  "hechos": [
    {
      "codigo": "gad_arrastre_sin_regla",
      "tipo_dato": "boolean",
      "unidad": "ninguna",
      "descripcion": "Se pretende trasladar remanente vencido a otro ciclo sin regla expresa aplicable."
    }
  ],
  "vocabulario": [
    {
      "familia": "GESTION_ADELANTOS",
      "hecho": "gad_arrastre_sin_regla",
      "origen": "CURADO"
    },
    {
      "familia": "GESTION_ADELANTOS",
      "hecho": "extra_temporal",
      "origen": "CURADO"
    },
    {
      "familia": "GESTION_ADELANTOS",
      "hecho": "extra_fuera_vigencia",
      "origen": "CURADO"
    },
    {
      "familia": "GESTION_ADELANTOS",
      "hecho": "extra_elude_gate",
      "origen": "CURADO"
    },
    {
      "familia": "GESTION_ADELANTOS",
      "hecho": "excepcion_empleado_vigente",
      "origen": "CURADO"
    },
    {
      "familia": "GESTION_ADELANTOS",
      "hecho": "excepcion_autorizada_evidenciada",
      "origen": "CURADO"
    },
    {
      "familia": "GESTION_ADELANTOS",
      "hecho": "creacion_excepcion_extra",
      "origen": "CURADO"
    },
    {
      "familia": "GESTION_ADELANTOS",
      "hecho": "permission_code_invalido",
      "origen": "CURADO"
    },
    {
      "familia": "GESTION_ADELANTOS",
      "hecho": "autorizacion_sin_evidencia",
      "origen": "CURADO"
    },
    {
      "familia": "GESTION_ADELANTOS",
      "hecho": "traza_incompleta",
      "origen": "CURADO"
    }
  ],
  "casuisticas": [
    {
      "familia": "GESTION_ADELANTOS",
      "naturaleza": "CONDUCTA",
      "codigo": "ARRASTRE_SIN_REGLA",
      "descripcion": "El remanente vencido reaparece en el nuevo ciclo sin autorización normativa.",
      "forma": "TODAS"
    }
  ]
}
```

## Pantallas y vacíos agrupados

Se verificó ADELANTO como ámbito en saly.nucleo_nodos. No se acreditó una pantalla específica ni una función operativa de gestión en el esquema consultado. Diseñar o localizar la ficha de autorización por trabajador, detalle de bolsas con remanente y vigencia, e historial con actor y consumos. Sin edición web.

| Decisión pendiente | Ejemplo y tratamiento provisional |
|---|---|
| Códigos de permiso por acción y ámbito | Un operador puede otorgar excepción pero no justificar una bolsa. Rechazar la segunda sin permiso acreditado. |
| Prioridad efectiva y desempate | Dos bolsas vencen a la vez y solo se necesita una. Rechazar imputación ambigua hasta acreditar política. |
| Límite temporal y reservas | Una reserva cruza la fecha de vencimiento. Rechazar disposición no definida y conservar la reserva para conciliación. |
| Regla explícita de arrastre | Empresa solicita pasar S/ 15 al ciclo siguiente. Exigir referencia y vigencia antes de considerar la excepción. |

## Autoauditoría

Separar permiso de saldo, trazabilidad de autorización y uso. Los casos son pruebas propuestas. El dictamen evalúa el proceso documental. La admisión se recuperó por el mismo Issue #6642 tras congestión del transporte, sin crear otra ejecución. Sin cambios en SALY, Núcleo ni web.
