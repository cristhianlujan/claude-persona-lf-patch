# Procesos · revisión independiente pendiente

**Responsable previsto** Claude en su sesión separada del 21 de diciembre de 2026 a las 07:30 de Lima. La revisión queda abierta. No hay aprobación anticipada ni una ejecución programada por este documento.

## Preparación para Claude · 07:30 Lima

[Paquete de trabajo de #6231](evidencia/renovacion_procesos_6231.json). El JSON conserva los insumos, las huellas y los resultados locales. Los campos nulos identifican datos aún no emitidos. No enviar la plantilla como recibo ni completar a mano las decisiones.

| Obligación | Preparado | Pendiente en LF |
|---|---|---|
| Calificación sucesora | 25 archivos verificados, cuatro cambios, siete referencias de pasos y tres recibos históricos contrastados | Vincular la calificación del cambio al recibo del revisor independiente |
| Canario | 7/7 comprobaciones aisladas, un control válido y seis contradicciones rechazadas por el motivo esperado | Acreditar el canario por CONSUMER_ADMISSION con la revisión indicada |
| Autorización | Identidad exacta de la fuente y campos de vinculación | AUTHORITY_READBACK debe resolver los tres identificadores y emitir su decisión |

**Dependencia técnica para el cierre.** La función de calificación instalada `lf_profile_qualification_stage_v1` consume una creación. `lf_profile_update_qualification_subject_v2` exige una actualización abierta y solo admite evaluación. No reabrir #6231 ni reutilizar el recibo de creación como sucesor. Hace falta un productor autorizado para la actualización cerrada. La aprobación de Claude permite continuar la revisión, pero no materializa por sí misma esos recibos.

## Estado congelado

- Actualización #6231 cerrada. Mantener la ejecución y la fuente originales. No repetir el actualizador, la creación ni las pruebas que conservan identidad, alcance y vigencia.
- Árbol de origen calificado `aaccaf76aa7ec80611011df41c8001f4e69a93fc`. La calificación original es `5583c06f-0f7e-4ac8-bf8f-f3a47d2decfd`.
- [Prueba de evolución 50566787078](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50566787078) en verde. El resultado previo es una autoevaluación. Se contrastaron 25 archivos, 21 sin cambios. Dos salidas históricas y los ejemplos válido, bloqueado e inválido se comportaron según lo esperado en la verificación local.
- Huella de la revisión para LF `ef09e8486407bf91701ee559bf8951f6f2e7d9ac5b1035a1f16a34f4fa232148`. El emisor la calcula sobre la representación JSONB del vínculo de fuente. No usar la huella del cursor como autoridad.

## Alcance del dictamen

Examinar el cambio acumulado de `profiles/process_architect/` frente a la calificación de origen. Verificar la correspondencia del contrato en `contracts/runtime_binding.json`, el inventario de `manifest.json`, la vigencia y los límites de `references/upload_batch_readback.json` y el comportamiento de `validators/runtime_output.py`. Comprobar la trazabilidad de las decisiones y excepciones, el rechazo de contradicciones y la ausencia de nuevas facultades. Registrar hallazgos, límites y decisión real. Si hay una observación, devolver únicamente la dependencia afectada.

## Reanudación

Usar este cursor con `scripts.lf_profile_renewal.resume` y los lectores autorizados descritos en CLAUDE.md.

```json
{
  "profile": "PERFIL-PROCESS-ARCHITECT-LF",
  "slug": "process_architect",
  "execution": "EXEC-SKILL-5DC784B9831AFD01",
  "candidate": "6977d57bd103887d3e87f1e0406354c2d8db0560",
  "merge": "6583139a3b80898ff4fc7cbffce3f1d65f5617e2",
  "tree": "8a7d1adf97aa076f3c039265fde8af0b774d5c8a",
  "run": "50566787078",
  "proof": "5ba81ad42fbc0e3c1cdd1f6ef2216dd8d54665af3a7f961f99e582731e1076c0"
}
```

1. Leer la identidad del último cambio y del árbol vigente. Reutilizar las referencias de los siete pasos limpios. Un cambio ajeno al perfil en main no invalida el árbol.
2. Registrar la decisión mediante INDEPENDENT_ASSURANCE con productor y revisor distintos. Verificar REVIEW_DECISION e INDEPENDENT_REVIEW_RECEIPT para la revisión. No transformar una respuesta de chat en un recibo firmado. Una decisión negativa detiene la emisión.
3. Contrastar las obligaciones con `private.lf_profile_renewal_check_v1` en la ruta autorizada. Resolver únicamente las faltantes. Se requieren QUAL_QUALIFIED para la revisión sucesora, canario y autorización acreditados para la misma fuente. No reutilizar la autorización de creación como aprobación nueva.
4. Con todas las evidencias vigentes, publicar la llamada generada en `train_request` por Merge Train. No construir una función por perfil. El emisor guarda la renovación y sincroniza la referencia del descriptor actual en la misma transacción. Ante discrepancia revierte. Repetir la misma emisión verificada devuelve ALREADY_VERIFIED.
5. Tras el cierre verificar VERIFIED, fuente y admisión del ejecutor. La verificación productiva entra por el Router sin modificarlo. No atribuir ahorro hasta medirlo.

**Continuación genérica tras el dictamen**

Antes del dictamen, comprobar en lf_decisiones_gov la decisión VIGENTE del dueño para la fuente exacta (raw_payload.renewal_binding, decision APPROVE, owner_ref y permission_code de FORMALIZE_PROFILE). Una autorización de creación no sirve. Si falta, gestionar por Train antes del pase.

El revisor independiente debe comprobar la aplicabilidad de la suite anterior, el resultado diferencial y el canario aislado sobre la revisión. Conservar referencias reales de cada prueba en evidence_refs. Solo si son conformes, incluir también las referencias de alcance `lf://renewal/{revision_sha256}/reuse/{qualification_id_anterior}`, `lf://renewal/{revision_sha256}/affected/pass/{proof_sha256}` y `lf://renewal/{revision_sha256}/canary/pass`. No acreditar un canario a partir de la mera existencia de una prueba local.

La sesión propietaria llama a resume con train(request) que publica por la cola y espera su cierre. En modo conector nativo sin callback, tramitar la única train_request devuelta y reanudar automáticamente al cierre de cada pase. Orden obligatorio QUALIFICATION → EVIDENCE → FORMALIZATION. La lectura de cada fase decide la siguiente. Ante WAIT_REVIEW o WAIT_AUTHORITY recuperar solo el requisito ausente. Un cambio de suite requiere recalificar su alcance antes de reutilizar. No modificar ejecuciones anteriores.

**Canario de la revisión publicada**

`resume` ejecuta la suite adversarial que declara el propio perfil sobre el árbol exacto fusionado (`canary` en `scripts/lf_profile_renewal.py`) y añade su resultado a la petición de EVIDENCE. `private.lf_profile_renewal_canary_v1` lo registra por el transporte existente y el emisor lo lee. Sin canario aprobado no hay petición ni registro. La revisión puede ser del mismo contexto, declarada como tal.

Antes de actualizar un perfil VIGENTE con formalización integral, tener la decisión del dueño para renovarlo: deja de ser elegible desde la fusión hasta FORMALIZATION.
