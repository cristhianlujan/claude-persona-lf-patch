# INV · Lectura del cierre nativo

## terminal_readback(final, history, steps, eid, offer)

Estado candidato, compatible con el lector anterior. Se depreca interrumpir la revisión del cierre local ante el primer incumplimiento independiente. Se conserva el primer código para los consumidores que capturan RuntimeError. No se modifica el criterio de admisión ni la autoridad.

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
