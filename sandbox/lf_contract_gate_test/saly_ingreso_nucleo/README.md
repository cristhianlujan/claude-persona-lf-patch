# SALY — ingreso al núcleo, candidato Fase 1 (iteración preventiva v2.1)

Autoridad del dueño: 01/12/2026 07:58 y 09:05 Lima. Estándar v2 SHA-256 `5e9ae7bebd4bc27960578da03be8ad9f6e6ed71512fbc6999b686f72818804c4`. Sólo CANDIDATA, sin promoción, sin API de modelos, sin credenciales nuevas, sin escritura directa en BD. #4011 no se modifica.

## Ejecución local reproducible

Desde este directorio, con Python 3.10+:

```sh
python -m unittest -v
python mutation_suite.py
python canonical_regression.py --fixtures fixtures --out /tmp/saly-regression
```

El importador histórico separa datos estructurados de SQL y verifica la fuente fijada. `batch_contract.compile_batch` recibe JSON completo, no el SQL histórico; `compiler.compile_prelude` genera INSERT y guards de una gramática tipada. `read_generated_metadata` relee los INSERT de salida, independientemente del vector JSON. Los ejemplos de entrada están en `canonical_inputs`; sólo para replay histórico y jamás habilitan publicación. Los paquetes completos conservan las condiciones, efectos, autoridades, parámetros y casos; las 12 reglas nuevas MAB omiten `hash_anterior` (null entrante se normaliza; un hash no nulo en NUEVA o null en REVISION se rechaza). El proyector produce las 17 filas de formato abreviado desde las completas, con la misma normalización. TES-036 pertenece a D-42 conforme corrección del dueño; siete defaults técnicos son ANALISIS SIN_PROBAR. No se ha reconstruido D-43 documental a partir del PR.

Resultados: 41 paquetes, 108 vectores, 11 revisiones; 128 filas de metadata compiladas y releídas lexicalmente; 8 guards históricos específicos antes y 3 después, más guards derivados de colisión/versión/metadata. 0 diferencias semánticas de paquetes; 3 lotes, 9 archivos reproducibles. 65 tests locales, incluidos 5 de fronteras del adaptador mediante mocks; 14/14 mutaciones de guardias locales mueren por la aserción prevista. Esto no es PG17 ni PASE. Los guardias importados se cotejan en ensayo histórico; la equivalencia transaccional todavía requiere replay PG17.

## Publicación: contrato candidato, aún no acreditado

`publish.execute_batch` sólo opera sobre un checkout dedicado, con Git/gh ya autorizados. Requiere adaptadores **nativos y confiables**, no valores PASS ingresados por el usuario: resolución actual de fuente oficial (ID/versión/bytes), catálogo, parámetros existentes, Router/ruta de transporte, carga de skills, y Supabase RO. La configuración de tiempos e intentos se recibe de configuración verificada, con máximos del dueño (infra 1, correcciones 2); no se han homologado las claves efectivas de ese host. Los callbacks no están conectados en este entorno. `GitHost` llama al plan PASE real, runner PG17 y GitHub CLI, con readback de bytes remotos, checks del HEAD, idempotencia por rama/tarea, estado atómico, recuperación de push, integración main sin force, consulta de Train libre, ready-to-merge y espera por PR propio. El Train puede reasignar la versión; se relee el archivo y el ledger. La comprobación de Train libre no es reserva global atómica por sí sola: depende del mecanismo canónico y falta prueba competidora real. Corrección automática candidata limitada a integración main cuando está atrasado; para errores funcionales no reconocidos conserva el log y se detiene (no relaja gates). El adaptador no se ha ejecutado contra GitHub/Train reales. Fase 2 registro Router y Fase 3 juez permanecen fuera de alcance; `judge_handoff.py` prepara paquete/registro pero no fabrica llamadas ni recibos.

## Bloqueos para 1D

- `git ls-remote`: `fatal: unable to access 'https://github.com/cristhianlujan/claude-persona-lf-patch.git/': Could not resolve host: github.com`. No checkout íntegro; `gh`, `docker` y `psql` no disponibles en este contenedor. No se puede ejecutar el plan sobre commit exacto ni PG17. No abrir PR desde el conector saltándose PASE local.
- Fuente vigente D-43 no localizada en Drive; última adenda localizada v4.2. Skill `skills/saly-ingreso-reglas-nucleo` dio 404 en main. No duplicarla, ni dar por instalados contratos de eslabones. #4011 queda intacto.
- Falta comprobar integración de resolvers nativos y ejecución real, concurrencia de Train, correcciones gobernadas y cierre EKB. Los datos de prueba son regresión, no evidencia de operación. No promover a VIGENTE.

## Revisión preventiva v2.1

Ver `audit_prevention_readback.md`: 23 controles (7 frentes y 16 clases), 82 pruebas locales, 14+6 mutaciones específicas; los resultados de v2 anteriores son históricos. Estándar v2.1 SHA-256 `e75c5e0522fef6f1b4c2de1e24b38848cde3e0906412d67d595e9ae1e76bcf7d`. Ejecutar además `python audit_mutations.py`. La preparación de registro usa contrato local 1.1 con readback de ficha/vectores, RUN/contexto y recibo resuelto; firma SQL sin cambios, sin promoción ni nueva llamada. No está certificado el flujo real.
