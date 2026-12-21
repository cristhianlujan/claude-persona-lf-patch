# Selección experimental de métodos · v1 · 19/12/2026

## 0. Alcance

Ensayo aislado del frente 10 para autores del selector. Sin permisos, consumo de modelos, escritura de producción ni admisión. Usa el registro y selector V2 de main 9208173577cbcd4e7d13fdb0136b0bf9e42ad2ca. El catálogo de capacidades, las referencias, necesidades y aportes son simulados. Se compara la composición de métodos opcionales, sin reemplazar controles obligatorios. Ningún resultado acredita mejora del trabajo profesional ni habilita una acción.

## 1. Referencia

[Protocolo fijado](../../../sandbox/lf_contract_gate_test/transversal_assets/selector_experiment/protocol.md) en 105f579ef058c4b8a52b3a1747722976942cc8d0. [Prueba posterior](../../../sandbox/lf_contract_gate_test/transversal_assets/selector_experiment/sensitivity.md) en 6ccb92ff3488379fb13492299f234d068a23eed5. [Resultados por caso](../../../sandbox/lf_contract_gate_test/transversal_assets/selector_experiment/results.json).

- `experiment()` lee bank.json, compone los métodos elegibles con V2, contrasta A/B/C/D y devuelve una lista por caso con referencia retrospectiva óptima, trazas D, coste, omisiones y conjuntos distintos. El informe de validación acumula errores de presupuesto, elegibilidad, orden y referencia. Revisar el dominio y la combinación indicados antes de repetir.
- `plan(case, pool, variant, observe)` recibe escenario público, conjunto de códigos elegibles, B/C/D y función que revela el resultado de un método tras elegirlo. Devuelve conjunto y traza. Solo D consulta la función. No recibe el campo observed. Es una simulación local, sin credenciales.
- `grid()` en test_experiment.py devuelve las 24 filas de sensibilidad. Cada pareja de órdenes comparte escenario.

## 2. Datos

En bank.json las claves de ids enlazan códigos breves con métodos. Las letras de necesidades son locales a cada caso. El valor del método es su cobertura simulada. Los puntos vienen del registro y no representan dinero, tokens ni segundos. El presupuesto pertenece al escenario. Los candidatos B/C/D exploran subconjuntos exhaustivamente para este registro pequeño. El coste de planificación crece exponencialmente y queda fuera de los puntos medidos.

En results.json primary contiene los 20 escenarios. solved exige cobertura completa. critical_missing identifica requisitos críticos ausentes. add, remove y swap identifican cambios individuales que mejorarían cobertura crítica, después cobertura total o después coste, usando resultados conocidos a posteriori. No usarlos como predicciones. oracle es la mejor combinación con información perfecta bajo las mismas restricciones. sensitivity contiene el segundo experimento.

## 3. Procedimiento

Desde la raíz, con Python 3.12, ejecutar `python3 -I sandbox/lf_contract_gate_test/transversal_assets/selector_experiment/test_experiment.py` y `python3 -I sandbox/lf_contract_gate_test/transversal_assets/selector_experiment/experiment.py`. Para reconstruir la segunda serie, desde sandbox/lf_contract_gate_test/transversal_assets/selector_experiment/ ejecutar `python3 -c "from test_experiment import grid; print(grid())"`. En nuevas corridas, volver a fijar versiones y separar los escenarios revelados de la reserva.

## 4. Dictamen

| Método | Resueltos / 20 | Casos con omisión crítica | Puntos | Sensibles al orden | Casos con mejora por añadir / retirar / sustituir |
|---|---:|---:|---:|---:|---:|
| A · V2 en orden original | 13 | 7 | 84 | 8 | 0 / 11 / 4 |
| B · cobertura | 13 | 6 | 65 | 0 | 3 / 2 / 4 |
| C · cobertura y coste | 11 | 7 | 59 | 0 | 4 / 4 / 5 |
| D · recalcular al observar | 15 | 4 | 70 | 0 | 0 / 3 / 1 |
| Referencia retrospectiva | 16 | 3 | 67 | — | — |

Cuatro casos inviables incluso con información perfecta. D gana autoridad, coste-alto y fallo-compuesto frente a A. Pierde cambio-de-ruta. Con 4 puntos gasta 3 en búsqueda paralela que no obtiene evidencia y conserva 1, insuficiente para investigar por 4. En el segundo ensayo A y D resuelven 14/24 ejecuciones cada uno. D baja de 108 a 88 puntos, gana una y pierde una crítica. Son escenarios de sensibilidad correlacionados, sin inferencia estadística.

**Ninguna variante cumple la condición de promoción.** Mantener V2 en producción. El siguiente contraste debe medir fiabilidad y coste de perder la vía de recuperación antes de consumir presupuesto. Recoger resultados por necesidad, método, contexto, causa de fallo y alternativas factibles. Separar imposibilidad de resolución, falta de señal y mala elección. Fijar tareas profesionales nuevas, expectativas y repeticiones antes de probar. Comparar por pares con la misma autoridad, modelo, fuentes y presupuesto. Medir también tiempos, tokens y coste de planificación. No entrenar sobre la reserva ni extrapolar estos porcentajes a producción.

## 5. Historial

Primera versión de laboratorio. Siete pruebas locales. Sin cambio de política, asociación de skills ni activación.

## 6. Estrategia E · recuperación y fiabilidad

[Protocolo previo](../../../sandbox/lf_contract_gate_test/transversal_assets/selector_experiment/protocol_e.md) en 9cd73b5fd5c3940ce7468c54e42695ef843be185. [Resultados](../../../sandbox/lf_contract_gate_test/transversal_assets/selector_experiment/result_e.json). Mismo entorno de laboratorio y sin efectos. No se modifican los métodos vigentes.

`recovery(case, pool, history, observe)` recibe el escenario público, conjunto elegible, aciertos e intentos por método dentro del contexto y función de observación de la cobertura obtenida. Devuelve la secuencia elegida sin repetir ni reiniciar presupuesto. Ante conteos inválidos recuperar el historial verificable. `run()` devuelve known (banco previo) y grid (matriz nueva). En grid cada vector indica probabilidad de éxito, puntos esperados, probabilidad de reintento tras primer fallo y probabilidad conjunta de reintento y éxito. Los dos últimos indicadores solo se miden para D y E. Ponderación exacta de resultados binarios independientes, promedios uniformes entre contextos. No son frecuencias observadas.

| Régimen | Éxito D | Éxito E | Puntos D | Puntos E | Contextos con pérdida E frente a D |
|---|---:|---:|---:|---:|---:|
| Historial representativo | 72,06 % | 78,06 % | 3,59 | 3,725 | 0/20 |
| Sin historial | 72,06 % | 72,06 % | 3,59 | 3,59 | 0/20 |
| Fiabilidad invertida | 72,06 % | 64,81 % | 3,59 | 3,95 | 4/20 |

En el caso CHD-7-7 estable, D intenta investigación directa con probabilidad 0,65. E prueba C por 2 puntos, sigue con H por 3 si C acierta y con investigación por 4 si C falla. Resultado 0,4 × 0,9 + 0,6 × 0,65 = 0,75. La primera expectativa manual de la prueba sumaba una ruta de 9 puntos que excedía los 7 disponibles. Se corrigió la prueba al verificar ambas ramas, sin modificar el planificador ni sus resultados.

En PD-4-7 la inversión de fiabilidad baja E de 90 % a 40 % y sube D de 40 % a 90 %. En el banco anterior E sin historial resuelve 15/20 con 70 puntos y conserva la pérdida crítica cambio-de-ruta frente a A. **Sin promoción.** Se requiere validar vigencia y calibración del historial con datos de uso, coste de planificación y fallos correlacionados antes de evaluar una política de respaldo. La simulación informa sobre decisiones opcionales con cobertura prevista. No demuestra mejora profesional.

Reproducción con Python 3.12 desde la raíz. Ejecutar `python3 -I sandbox/lf_contract_gate_test/transversal_assets/selector_experiment/test_recovery.py` y `python3 -I sandbox/lf_contract_gate_test/transversal_assets/selector_experiment/recovery.py`. La búsqueda exhaustiva de futuros se limita a este laboratorio pequeño.

## 7. Confianza adaptativa E+ · 19/12/2026

[Protocolo previo](../../../sandbox/lf_contract_gate_test/transversal_assets/selector_experiment/protocol_adaptive.md) fijado en b460fbf9209e8907ea93bdf164843a3749bd0058. [Simulación](../../../sandbox/lf_contract_gate_test/transversal_assets/selector_experiment/adaptive_results.json) y [tiempos locales](../../../sandbox/lf_contract_gate_test/transversal_assets/selector_experiment/timing.json). Solo laboratorio. Ninguna llamada real a skills o modelos.

### Uso

Desde la raíz ejecutar `python3 -I sandbox/lf_contract_gate_test/transversal_assets/selector_experiment/adaptive.py` para reproducir la comparación, con `--time` para medir tiempos, y `python3 -I sandbox/lf_contract_gate_test/transversal_assets/selector_experiment/test_adaptive.py` para probar la confianza. La función request(arm, case, pool, identity, state, observe) recibe D, E o E+, el problema, métodos elegibles, revisión de contexto, estado privado por trayectoria y lector de resultados simulados. Devuelve ruta elegida y observaciones. Ante una selección repetida o inelegible se debe restituir el conjunto de entrada y revisar la traza. La selección no concede autorización.

Cada fila de rows contiene tres ventanas de veinte solicitudes. Los vectores indican aciertos, puntos y usos de D. En summary se añade el agregado de las ventanas segunda y tercera. A igual problema las políticas comparten realizaciones. El historial simulado se invalida si cambia la revisión en E+. En ausencia de referencia nueva E+ continúa con D. La confianza solo cambia la ruta, sin reestimar las probabilidades originales. La ventana de 12 observaciones y el umbral 0,25 son supuestos para estudiar esta respuesta.

### Resultado de solicitudes 21 a 60

Cada régimen agrega 9 600 solicitudes por estrategia en 20 contextos y 12 semillas. Son trayectorias simuladas y correlacionadas.

| Régimen | D | E | E+ | Puntos medios D / E / E+ | Contextos E+ inferior a D / E |
|---|---:|---:|---:|---|---|
| Estable | 72,02 % | 78,21 % | 78,08 % | 3,594 / 3,730 / 3,721 | 0 / 2 |
| Sin historial | 72,02 % | 72,02 % | 72,02 % | 3,594 / 3,594 / 3,594 | 0 / 0 |
| Inversión oculta | 72,02 % | 65,11 % | 70,71 % | 3,593 / 3,950 / 3,643 | 4 / 0 |
| Revisión anunciada | 72,02 % | 65,11 % | 72,02 % | 3,593 / 3,950 / 3,593 | 0 / 0 |
| Inversión y retorno | 71,82 % | 71,39 % | 73,20 % | 3,593 / 3,840 / 3,688 | 1 / 0 |

**Dictamen de laboratorio.** Sin promoción. En inversión oculta E+ recuperó 537 de los 663 aciertos perdidos por E respecto de D. Persistieron pérdidas en PD-4-7, SV-3-7, CHD-7-7 y CHD-7-17. La actualización depende de los métodos observados, de modo que una alternativa descartada puede cambiar sin que el selector lo vea.

### Tiempo de planificación

Python 3.12.16. Mil mediciones por política con historial disponible, estado nuevo por solicitud, resultados simulados uniformemente exitosos o fallidos y orden intercalado. E+ mide aquí la ruta que inicia en E y actualiza la confianza. No representa la mezcla temporal de rutas en producción. Microsegundos por solicitud sin red, adquisición de evidencia ni filtrado común.

| Política | Mediana | p95 | CPU media |
|---|---:|---:|---:|
| D | 29,2 | 84,7 | 37,1 |
| E | 102,9 | 584,1 | 179,5 |
| E+ | 106,7 | 593,5 | 185,1 |

En la prueba artificial con ocho métodos elegibles, un requisito por método y presupuesto suficiente para todos, las medianas fueron 2,76 ms en D, 580,19 ms en E y 488,69 ms en E+. Solo cinco repeticiones por tamaño. La diferencia entre E y E+ a esa escala no acredita aceleración. Ambas recorren el mismo árbol cuando el historial está disponible. Priorizar una comparación con poda de planes dominados antes de ampliar el repertorio. Mantener una reserva profesional separada.

### Medición complementaria por trayectoria

`python3 -I sandbox/lf_contract_gate_test/transversal_assets/selector_experiment/time_stream.py` vuelve a simular las decisiones manteniendo la confianza entre solicitudes. Compara número de ejecuciones, aciertos y usos de D con el ensayo original antes de informar los tiempos. [Lectura local](../../../sandbox/lf_contract_gate_test/transversal_assets/selector_experiment/stream.json). Cada celda muestra mediana / p95 / CPU media en microsegundos sobre las 9 600 solicitudes de las ventanas 21–60. El reloj incluye el lector simulado. No mide el trabajo real de cada método.

| Régimen | D | E | E+ |
|---|---:|---:|---:|
| Estable | 20,7 / 66,6 / 31,6 | 71,5 / 432,6 / 138,8 | 72,5 / 433,7 / 137,0 |
| Sin historial | 17,7 / 58,2 / 30,3 | 71,7 / 509,8 / 164,3 | 19,2 / 66,5 / 33,6 |
| Inversión oculta | 19,7 / 69,5 / 30,2 | 74,4 / 490,1 / 155,1 | 28,1 / 373,6 / 91,6 |
| Revisión anunciada | 17,3 / 50,8 / 26,6 | 71,6 / 479,6 / 144,9 | 18,7 / 59,4 / 27,9 |
| Inversión y retorno | 22,3 / 125,8 / 44,0 | 81,6 / 682,5 / 201,3 | 51,5 / 555,7 / 145,0 |
