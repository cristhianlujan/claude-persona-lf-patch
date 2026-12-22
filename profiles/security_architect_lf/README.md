# Security Architect LF/SALY

Perfil candidato para el Análisis A1 a A9. Responde qué proteger, cómo podría abusarse y qué condiciones debe cumplir la solución. Código propuesto: `PERFIL-SECURITY-ARCHITECT-LF`.

- `SKILL.md`: cómo trabaja y decide.
- `contracts/main_contract.md`: obligaciones.
- `examples/good_output.json`: caso Portal de ejemplo, ficticio, escrito a mano.
- `examples/saly_output.json`: reenvío de un abono en SALY, caso ficticio con reglas en estado candidato.
- `judges/contrast_cases.json`: errores que solo puede encontrar el juez.
- `references/competence_matrix.md`: qué debe demostrar y qué falta probar.
- `adapters/skill_routing.md`: relación con la skill `SECURITY_ACCESS_REVIEW`, que se entrega aparte.

```bash
python3 validators/validate_pack.py                                        # pruebas locales
python3 validators/validate_pack.py examples/good_output.json --contrast   # conclusión, skill y fuente juntas
```

No está creado oficialmente, registrado ni habilitado. No reactiva perfiles de seguridad anteriores. Las pruebas locales no sustituyen una ejecución del perfil ni una revisión independiente.
