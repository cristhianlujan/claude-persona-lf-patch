# P5c · Piloto de un despacho con dueño

## Alcance

El ensayo en PostgreSQL 17 aislado usa el receptor de #6083 y su generador de casos. La petición se identifica como ZZT-P5B-P5C-SINGLE. Se inscribe la ejecución con fixture:owner, se envían dos solicitudes concurrentes con identificadores distintos y se presenta el resultado del único paquete obtenido. El segundo intento debe informar plazo y acción. El contenedor se descarta al terminar. Para revertir se retira solo el caso P5c y su referencia, sin cambiar la ruta de producción.

## Lectura

Buscar P5C_PG17_READBACK en PASE. Se contrasta el dueño del despacho con el pin de claim, un paso consumido, el recibo, DONE, closed_at y la liberación del lease. El solapamiento cuenta otros reclamos de la misma ejecución cuyo intervalo interseca el del ganador. La prueba cubre el despacho y no acredita cierre de toda la operación ni el piloto productivo P5d.

## Límite de producción

El contrato actual de agent_bind rechaza un OWNER_LANE previo. En el corte del 22 de diciembre las 49 admisiones gobernadas de perfil consultadas desde las 00:00 UTC tenían dueño y ninguna tenía receiver_contract LF_HARNESS_AGENT_RECEIVER_V1. Los despachos 9224, 9225 y 9236 pertenecían a otros trabajos. No reasignarlos. Para producción se necesita una admisión optativa autorizada antes de fijar el dueño o un despacho ya inscrito. Conservar el reclamo único y el mismo recibo al repetir.
