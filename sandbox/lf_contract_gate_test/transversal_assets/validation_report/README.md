# validation_report

Helper común para aplicar dos reglas del estándar (`docs/lf_construction_standard_v1.md`, Requisitos universales y condicionales):

1. Validar todos los dominios en una sola corrida y devolver todos los FAIL (dominio + código). El veredicto sigue siendo fail-closed; un dominio no evaluado cuenta como FAIL.
2. Capa determinista primero (esquema, tipos, hashes, autoridad, transiciones; 0 tokens). `run_layers` solo invoca al evaluador cognitivo si esa capa pasa.

Uso: `ValidationReport(dominios)`, `check(dominio, condición, código)`, `run_domain`, `check_typed` (adaptador al registro tipado G05) y `raise_if_failed()`, que lanza `ValidationFailed` con todos los fallos; `str()` conserva el primer código, compatible con el `require()` existente.

Salida opcional a archivo: si existe `LF_VALIDATION_REPORT_DIR`, `raise_if_failed()` (o `write_report()`) escribe el resultado como JSON en esa carpeta, un archivo nuevo por llamada (`<name>-<aleatorio>.json`, con `schema_version: lf-validation-report/v1`, `verdict`, `domains`, `failures` con dominio y código, `failure_count` y `domains_not_run`). Sin la variable no se escribe nada. `ValidationReport(dominios, name="...")` fija el prefijo del archivo. La usará el control HM03 de `PASE_HARNESS_MAP`, que lee el reporte como dato.

Aditivo: no tiene consumidores. D06 y D07 no cambian; cada validador migra en su propio PR.

Pruebas: `python3 -I sandbox/lf_contract_gate_test/transversal_assets/validation_report/test_validation_report.py`
