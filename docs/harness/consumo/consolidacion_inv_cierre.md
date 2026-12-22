# INV · Lectura del cierre nativo

## terminal_readback(final, history, steps, eid, offer)

Publicado en #6463, compatible con el lector anterior. Se depreca interrumpir la revisión del cierre local ante el primer incumplimiento independiente. Se conserva el primer código para los consumidores que capturan RuntimeError. No se modifica el criterio de admisión ni la autoridad.

**Entrada.** El runner aporta el estado terminal canónico, contratos y reparaciones en orden, pasos esperados, identidad de ejecución y oferta. Se conservan las precondiciones de estructura del recibo. Sin consultas externas ni permisos de escritura en la base. El informe común puede escribir en LF_VALIDATION_REPORT_DIR si se configura.

**Salida.** El resultado válido conserva TERMINAL_READBACK_VERIFIED, alcance LOCAL_PINNED_OPERATION_ONLY y la acción RECOVER_CANONICAL_PARENT_CONTRACT. No concede autoridad de efecto, cierre del padre ni respuesta terminal. Los fallos se consultan en exc.failures por dominio, código y detail.action. Un intento ausente se compara con un registro vacío para que el desfase de cantidades no interrumpa los demás diagnósticos. El recorrido consume cada intento una sola vez.

| Dominio | Corrección |
|---|---|
| execution y offer | Reconciliar identidad, estado, continuación, lease y oferta. |
| contracts y ledger | Releer contratos, despachos e intentos con el mismo historial. |
| repair_count y repair_keys | Verificar ambos pins por reparación y su unicidad. |
| step.i.repair.j y step.i.judgment | Reconciliar la reparación, su evidencia y juicio corregido. |
| step.i.contract | Contrastar despacho, contrato, intento y recibo del paso indicado. |

**Ejemplos y reversión.** La prueba ExitGate de dos pasos produce un cierre válido. La prueba del contenedor PG17 modifica una copia temporal de ese recibo con lease retenido, cantidad consumida incorrecta e identidad de intento no verificable. Debe devolver tres dominios y conservar NATIVE_TERMINAL_EXECUTION_NOT_CLOSED como primer código. ROLLBACK TO recupera el recibo y se compara la salida completa. ROLLBACK elimina la vista temporal. Para revertir el código por Train restaurar únicamente los bloques de terminal_readback y su ensayo. No se reinicia el presupuesto ni se modifica el historial de producción.

## D07h · comprobación del consumidor

[El runner](../../../sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/runner.py#L1671) carga el helper compartido, registra los dominios y llama a `raise_if_failed()` antes de devolver `TERMINAL_READBACK_VERIFIED`. [La ruta PG17 de D07](../../../sandbox/lf_contract_gate_test/nucleo_ci/d07_return_pg17.py) reutiliza el ensayo del mismo [ExitGate](../../../sandbox/lf_contract_gate_test/adaptive_harness/native_operational_pg17/test_terminal_readback.py).

El merge de #6463 fue `38409082`. Buscar `F12_EXIT_PG17 failures=3 rollback=identical authority=false` en el [job de #6463](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50963288995/job/157330709006) y en la [repetición de #6587](https://github.com/cristhianlujan/claude-persona-lf-patch/actions/runs/50989713481/job/157417114249). Ambos verifican agregación y retorno al estado inicial. La prueba aislada no acredita una reparación en producción ni un veredicto normativo.
