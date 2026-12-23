# SECURITY_ACCESS_REVIEW

Skill candidata que compara reglas de seguridad con accesos. El uso está en `SKILL.md` y el contrato en `contracts/main_contract.md`.

```bash
python3 runtime/review.py fixtures/portal_ejemplo.json   # caso Portal de ejemplo
python3 evals/run.py                                # pruebas locales
python3 validators/validate_pack.py                 # archivos y ejemplos
```

`fixtures/portal_ejemplo.json`, `fixtures/abono_saly.json` y `fixtures/tabla_nueva.json` son casos ficticios. No está registrada ni habilitada, y nadie la ha ejecutado por la ruta gobernada.
