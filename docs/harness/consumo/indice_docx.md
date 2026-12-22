# DOCX · Consulta del índice del Harness

## Contrato de lectura · v1

[Índice generado](../INDEX.md) · [Inventario histórico](../CONSOLIDACION_INVENTARIO.md) · [Consulta SQL](../../../sandbox/lf_contract_gate_test/nucleo_ci/docx_index.sql)

El índice sustituye el recuento manual del inventario para localizar revisiones y versiones. El inventario conserva el análisis de consumidores y riesgos de su fecha. Los enlaces históricos se mantienen. No se retira ninguna guía ni se cambia una operación.

**Entrada.** Una conexión PostgreSQL con SELECT sobre private.lf_component_revisions_v1, private.lf_component_activations_v1 y plataforma.nucleo_regla_versiones. Sin argumentos ni efectos de escritura en la base. Una sentencia lee las tres relaciones en la misma instantánea.

**Salida.** Una fila, columna indice de texto Markdown. Pieza, tipo, versión, estado, guía y versión de guía. En componentes se presenta la versión de implementación si existe y un prefijo de 12 caracteres de la revisión para lectura. Usar el identificador completo del registro para decidir sobre una revisión. Se distingue una activación registrada de una revisión sin activación. La vigencia efectiva se verifica en el resolutor existente. En reglas se conserva estado, versión y separación por fecha de fin declarada. El índice no decide exigibilidad.

**Guía.** Convención de lectura de este lote: objeto `guia` en implementation, en su ausencia contract, y en ficha para reglas. Por ejemplo, `{"guia":{"ruta":"docs/harness/consumo/ejemplo.md","version":"1"}}`. No se insertan campos ni se asocian guías por similitud de nombre. «Sin vínculo» y «—» indican ruta y versión ausentes, respectivamente. La asociación efectiva de guías queda pendiente por la ruta de cada propietario.

## Regeneración y reversión

Desde la raíz, con la conexión de lectura ya configurada, ejecutar en una copia de trabajo.

```sh
set -eu
sql=sandbox/lf_contract_gate_test/nucleo_ci/docx_index.sql
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
psql -XAtq -v ON_ERROR_STOP=1 -f "$sql" > "$tmp/primera"
psql -XAtq -v ON_ERROR_STOP=1 -f "$sql" > "$tmp/segunda"
cmp "$tmp/primera" "$tmp/segunda"
cp "$tmp/primera" docs/harness/INDEX.md
git diff -- docs/harness/INDEX.md
```

Si las fuentes cambian entre lecturas, repetir sobre el mismo corte. Ante permisos insuficientes, usar la conexión de lectura habilitada para las tres fuentes. Publicar la actualización del índice por PR. Nunca editar las filas a mano. Para revertir, restaurar por Train la revisión anterior del índice y de sus enlaces. En el primer lote volver a la navegación del plan anterior. No hay datos de producción que revertir.

**Prueba.** PASE ejecuta run_pg17.py sobre PostgreSQL 17 sin red. La prueba proyecta los campos mínimos mediante vistas transaccionales de dos piezas ficticias. Comprueba ambas fuentes, salida repetible, cambio de ruta y versión, y retorno idéntico tras ROLLBACK TO. El ROLLBACK final descarta las vistas del ensayo. No se instala un validador ni una fase de sombra.
