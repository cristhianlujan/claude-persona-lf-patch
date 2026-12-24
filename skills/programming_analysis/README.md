# PROGRAMMING_ANALYSIS_LF · v0.7 candidata

Llena la ficha para programar con las reglas y módulos publicados, separa lo que cambió y la controla antes de entregarla. Empezar por `SKILL.md`. Entradas, salidas y códigos: [`docs/harness/consumo/analista_ficha.md`](../../docs/harness/consumo/analista_ficha.md).

Pruebas:

```
python3 -I -B evals/test_entrega.py [copia local del repositorio de Paulo]
python3 -B evals/test_analysis_package_v1.py
```

Sin la copia se omiten las dos pruebas de su validador.

- **Reemplaza** la versión v0.1, que enumeraba A1 a A15 sin tenerlos conectados. A1 a A9 siguen en sus contratos, a cargo de quien programa.
- `steps/a1/` se conserva como antecedente; esta versión no lo usa.
- **Al cambiar `runtime/`:** la función `lf_skill_h_programming_analysis_v1` compara la huella de esa carpeta. La migración que la actualiza va en el mismo PR; si no, el Analista responde `RUNTIME_NOT_CURRENT`.
