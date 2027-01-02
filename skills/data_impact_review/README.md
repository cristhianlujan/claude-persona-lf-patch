# DATA_IMPACT_REVIEW

[Guía de consumo](../../docs/harness/consumo/data_impact_review.md) · [Alcance de la revisión](SKILL.md) · [Contrato](contracts/main_contract.md).

`PERFIL-DATA-ARCHITECT-LF` utiliza esta skill para comprobar el efecto de consultas y cambios sobre los datos. La cabecera de la versión inicial de [SKILL.md](SKILL.md) describe el paquete candidato. Para determinar la disponibilidad de la skill, consulta el catálogo y la política del perfil en la ejecución vigente.

El catálogo la ofrece en modo `READ_ONLY` mediante `lf_skill_h_data_impact_review_v1`. Su selección es opcional en `OPERACIONES`, `PRODUCTO` y `PROGRAMACION`. Recibe estructura, conteos y referencias de un solo negocio. El perfil interpreta los hallazgos y cita el recibo que respalda su decisión. La revisión no autoriza cambios ni publicación de datos.

## Pruebas locales

Desde esta carpeta con Python 3, ejecuta el ejemplo de cargas y errores, la suite y el control del paquete.

```bash
python3 -B runtime/review.py fixtures/reporte_cargas.json
python3 -B evals/run.py
python3 -B validators/validate_pack.py
```

Los ejemplos son ficticios. Las pruebas locales no generan un recibo de ejecución oficial.
