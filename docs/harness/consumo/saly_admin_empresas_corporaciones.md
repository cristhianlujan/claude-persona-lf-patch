# SALY · Administración · Empresas y corporaciones

Paquete documental 1 de 3 · 22 de diciembre de 2026 · Frente 3. Propuesta para Procesos. R2 formaliza las reglas que superen la revisión. No hay alta, juicio ni publicación de este módulo en este PR.

## Qué se verificó

| Fuente | Alcance comprobado | Límite |
|---|---|---|
| `saly.nucleo_nodos` | EMPRESAS depende de GLOBAL y representa el portal B2B. | No tiene pantalla vinculada. |
| [Migración de empresas cliente](../../../supabase/migrations/20261221040000_lf_saly_client_companies_v1.sql) y [ensayo de reversión](../../../supabase/tests/saly_client_companies_v1_rollback.sql) | `saly.client_companies` contiene una ficha sellada y simulada para piezas creativas. `saly.client_company_fields` contiene 37 registros de 26 tipos, todos simulados. | Una ficha creativa no acredita un convenio operativo. No usar sus valores como datos reales. |
| `lf_ops.pantallas` | B2B-ADMIN-001 Empresas está catalogada como CANDIDATO_VISUAL. En LF existen `empresas`, `b2b_corporate_groups` y `b2b_corporate_group_companies`. | Son referencias de LF. No se acreditó una pantalla de corporaciones ni su persistencia operativa en SALY. |
| [Perfil de compañía](../../../supabase/migrations/20261217060000_lf_saly_company_profile_v1.sql) | `saly.company_profiles` tiene cuatro versiones selladas. La v4 contiene posicionamiento, tono, públicos y afirmaciones de marca. | No es un registro de empleadores ni de relaciones corporativas. |

## Recorrido propuesto para revisión

**Entrada.** Pedido SALY, actor, operación solicitada, identificación de la empresa y evidencia de origen. Si corresponde, referencia de corporación y evidencia del vínculo. El tipo de identificador y la regla de unicidad siguen abiertos.

1. Distinguir la ficha de la empresa y su pertenencia a un grupo. Identificar coincidencias antes de proponer un alta o una modificación.
2. Contrastar razón social, nombre comercial, identificador fiscal, contacto, sedes y estado del convenio con la fuente operativa. Estos conceptos aparecen en la muestra. Su obligatoriedad sigue por definir.
3. Si se pide agrupar empresas, presentar por separado la identidad de cada empresa y el vínculo propuesto. No deducir permisos, productos ni notificaciones comunes a partir de la pertenencia.
4. Entregar a Procesos una propuesta por empresa y otra por vínculo, con diferencias, fuentes y motivos pendientes. La baja del vínculo y la baja de la empresa requieren decisiones distintas.

**Salida documental.** Identidad propuesta, relación corporativa si existe, referencias de origen, campos sin respaldo y decisiones pendientes. Usuarios y Notificaciones consumirán la identidad de empresa cuando exista una fuente operativa acreditada.

## Casos de aceptación propuestos

| Caso | Resultado a contrastar |
|---|---|
| Dos empresas de una corporación | Dos identidades y vínculos trazables. Ningún permiso se copia entre empresas. |
| Segundo pedido con el mismo identificador | Mostrar la coincidencia y los campos distintos. No crear otra empresa automáticamente. |
| Solo existe la ficha simulada | Conservarla como ejemplo. El alta real sigue sin evidencia. |
| Desvincular una empresa | La propuesta retira el vínculo y conserva la empresa, sus antecedentes y las otras relaciones. |

## Cambios de estado y dependencias

La orden del dueño remite a HOME-D06 y a la pantalla candidata **Configuración de empresa v0.1**. Se deben cotejar sus campos con el original antes de declararlos obligatorios. D-08 delimita la configuración de notificaciones. El módulo propuesto pertenece a ADMINISTRACION y depende de Producto y de los parámetros por empresa. El portal EMPRESAS no es la autoridad de alta.

| Operación propuesta | Evidencia y caso por resolver |
|---|---|
| Alta | Identificar la empresa y el convenio. Si falta el producto asignado, determinar si se permite guardar la ficha sin habilitarla. |
| Cambio | Comparar campos y vigencia. Si cambia la razón social y se mantiene el identificador fiscal, definir qué versión conserva el convenio. |
| Suspensión | Identificar empresa y operaciones en curso. Si un abono ya fue enviado, definir qué acciones quedan bloqueadas. |
| Activación o reactivación | Contrastar convenio, producto y parámetros vigentes. Si el producto venció durante la suspensión, definir cómo recuperar el servicio. |

## Decisiones y ciclo de vida

El dueño debe definir la identidad fiscal por jurisdicción, si una empresa puede pertenecer a varias corporaciones y qué efecto tiene terminar un convenio. Localizar la fuente operativa antes de proponer campos obligatorios. Formalizar por R2 con evidencia y juicio por regla. Publicación solo con recibo SALY. Para corregir el paquete, conservar la revisión anterior y sustituir únicamente el apartado afectado.
