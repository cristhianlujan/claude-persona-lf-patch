# P5c · Piloto de un despacho con dueño

## Alcance

El ensayo en PostgreSQL 17 aislado usa el receptor de #6083 y su generador de casos. La petición se identifica como ZZT-P5B-P5C-SINGLE. Se inscribe la ejecución con fixture:owner, se envían dos solicitudes concurrentes con identificadores distintos y se presenta el resultado del único paquete obtenido. El segundo intento debe informar plazo y acción. El contenedor se descarta al terminar. Para revertir se retira solo el caso P5c y su referencia, sin cambiar la ruta de producción.

## Lectura

Buscar P5C_PG17_READBACK en PASE. Se contrasta el dueño del despacho con el pin de claim, un paso consumido, el recibo, DONE, closed_at y la liberación del lease. El solapamiento cuenta otros reclamos de la misma ejecución cuyo intervalo interseca el del ganador. La prueba cubre el despacho y no acredita cierre de toda la operación ni el piloto productivo P5d.

## Límite de producción

El contrato actual de agent_bind rechaza un OWNER_LANE previo. En el corte del 22 de diciembre las 49 admisiones gobernadas de perfil consultadas desde las 00:00 UTC tenían dueño y ninguna tenía receiver_contract LF_HARNESS_AGENT_RECEIVER_V1. Los despachos 9224, 9225 y 9236 pertenecían a otros trabajos. No reasignarlos. Para producción se necesita una admisión optativa autorizada antes de fijar el dueño o un despacho ya inscrito. Conservar el reclamo único y el mismo recibo al repetir.

## Corrección del diagnóstico · 24 de diciembre

El corte anterior miró solo las admisiones de perfil. Al 24/12/2026 00:15 Lima hay 18 ejecuciones abiertas con el transporte gobernado y sin dueño fijado, diez de ACTUALIZACION_SKILL_LF y ocho de EJECUCION_PERFIL_LF anteriores al 22 de diciembre. No se comprobó aún cuáles aceptaría el receptor. Lo que falta es el otro lado: no hay ninguna revisión ni activación de componente AGENT en producción, así que `agent_bind` respondería `DEPENDENCIES_AGENT_COMPONENT_UNAVAILABLE`.

Orden para el piloto: ① registrar, calificar y activar un descriptor AGENT con los formatos `LF_HARNESS_AGENT_PACKET_V1` y `LF_HARNESS_AGENT_RESULT_V1` y `resume_supported=true`; ② elegir una ejecución abierta cuya operación use un registrador compatible con el receptor; ③ `agent_bind`, `agent_claim` y `agent_result` por Issue; ④ leer un solo claim, el recibo consumido y el despacho DONE.
