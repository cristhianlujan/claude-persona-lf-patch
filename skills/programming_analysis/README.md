# PROGRAMMING_ANALYSIS_LF · v0.6 candidata

Llena la ficha para programar con las reglas y módulos publicados, separa lo que cambió y la controla antes de entregarla. Empezar por `SKILL.md`. Entradas, salidas y códigos: [`docs/harness/consumo/analista_ficha.md`](../../docs/harness/consumo/analista_ficha.md).

Pruebas:

```
python3 -I -B evals/test_entrega.py [copia local del repositorio de Paulo]
python3 -B evals/test_analysis_package_v1.py
```

Sin la copia se omiten las dos pruebas de su validador.

- **Reemplaza** la versión v0.1, que enumeraba A1 a A15 sin tenerlos conectados. A1 a A9 siguen en sus contratos, a cargo de quien programa.
- `steps/a1/` se conserva como antecedente; esta versión no lo usa.
- **Antes de habilitarla:** Seguridad define la cuenta que lee el Núcleo y el dueño da su OK. El registro en Supabase sigue en v0.5 hasta su propia migración.
