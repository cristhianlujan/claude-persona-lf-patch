# Plantilla obligatoria: documentación de consumo tipo API (v1)

Ruta: `docs/harness/consumo/<pieza>.md`. Una por pieza. Se actualiza en cada PR que cambia la pieza (punto 9 de la auditoría).

## 0. Encabezado
- **Pieza / versión del documento / fecha / PR de origen**
- **Para quién es**: lista de consumidores (rol, módulo o agente) y qué hace cada uno con la pieza.
- **Flujo de uso**: secuencia numerada de llamadas típicas, de punta a punta (diagrama de texto: 1 → 2 → 3).
- **Autenticación y permisos**: quién puede llamar (rol PostgreSQL, OIDC, Edge), y cómo se obtiene.
- **Convenciones**: formato de errores (`code`, `action`, `domain`), validation_report, idempotencia, zona horaria.

## 1. Referencia: una sección por función, endpoint o acción
### `nombre_v1(...)`
| Campo | Contenido |
|---|---|
| Tipo | Función SQL / acción Edge / Issue gobernado |
| Firma exacta | `schema.nombre_v1(p_x text, p_y jsonb) RETURNS jsonb` |
| Estado | PUBLICADO (PR, merge) / PENDIENTE (PR) |
| Versión y ciclo de vida | v1 vigente; sucesor; deprecación y fecha de retiro si aplica |
| Permisos | roles con EXECUTE; quién NO puede |
| Efectos | solo lectura / escribe en X (tabla, recibo) / idempotente por Y |

**Parámetros**
| Nombre | Tipo | Obligatorio | Descripción | Valores válidos |
|---|---|---|---|---|

**Respuesta**: esquema (JSON o G05) con cada campo: nombre, tipo, siempre/opcional, significado.

**Errores**
| Código | Cuándo ocurre | Acción para corregir |
|---|---|---|

**Ejemplo de llamada** (SQL o JSON real) y **ejemplo de respuesta** (OK y con error).

## 2. Esquemas compartidos
Cada esquema G05 o tipo JSON usado: campos, tipos, obligatorios, ejemplo.

## 3. Procedimientos (recetas)
Pasos numerados, sin pasos manuales, para las tareas frecuentes (alta, cambio, retiro, etc.), referenciando las funciones de la sección 1.

## 4. Límites y pendientes
Qué no hace la pieza, dependencias, deuda conocida.

## 5. Historial de cambios
| Versión | PR | Cambio |
|---|---|---|
