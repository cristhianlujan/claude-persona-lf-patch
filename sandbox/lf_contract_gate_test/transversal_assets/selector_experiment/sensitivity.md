# Prueba de sensibilidad posterior al ensayo inicial

Se mantiene experiment.py sin ajustes. Pregunta de falsación. ¿El ahorro al elegir primero una alternativa económica se sostiene si falla y agota el presupuesto de recuperación?

Diseño factorial sintético sobre DEEP_RESEARCH y PARALLEL_EVIDENCE_SEARCH con señal y previsión de cobertura idénticas entre casos. Variar únicamente presupuesto (3, 4 y 7 puntos), salida efectiva de cada opción (cubre o no cubre el único requisito crítico) y orden de registro (directo o invertido). 12 situaciones, 24 ejecuciones por estrategia. No sumar al banco anterior. Verificar los 4 resultados posibles de cada pareja y reportar pérdidas críticas en ambos sentidos, sin atribuirles frecuencias de producción. Una sola pérdida frente al selector de referencia mantiene la exclusión de promoción. Tampoco se usarán estos resultados como reserva de generación.
