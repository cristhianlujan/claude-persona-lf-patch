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
