# Handoff por criterio
El siguiente consumidor necesita detectar brechas comparando mapa fuente-trazado con reglas vigentes y evidencia de controles; no se vincula por un ID literal en el perfil. Entradas: mapa, source_refs, definition_status, permiso, audit/comment/idempotency y findings. Si la referencia ha caducado releer; si no hay evidencia de control no declarar incumplimiento ni efectividad. No mutar reglas.

