# Data Architect LF/SALY

Perfil candidato para el Análisis A1 a A9. Responde qué datos cambian, quién los usa y qué debe conservarse. Código propuesto: `PERFIL-DATA-ARCHITECT-LF`.

- `SKILL.md`: cómo trabaja y decide.
- `contracts/main_contract.md`: obligaciones.
- `examples/good_output.json`: reporte de cargas y errores, caso ficticio escrito a mano.
- `examples/login_output.json`: Portal de ejemplo en A5, con los datos que necesita cada opción.
- `examples/saly_output.json`: reenvío de un abono en SALY, caso ficticio.
- `judges/contrast_cases.json`: errores que solo puede encontrar el juez.
- `references/competence_matrix.md`: qué debe demostrar y qué falta probar.
- `adapters/skill_routing.md`: relación con la skill `DATA_IMPACT_REVIEW`, que se entrega aparte.

```bash
python3 validators/validate_pack.py                                        # pruebas locales
python3 validators/validate_pack.py examples/good_output.json --contrast   # conclusión, skill y fuente juntas
```

No está creado oficialmente, registrado ni habilitado. No reactiva perfiles de datos anteriores. Las pruebas locales no sustituyen una ejecución del perfil ni una revisión independiente.
