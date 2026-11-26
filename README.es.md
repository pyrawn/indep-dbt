# Resultados de ventas del INDEP: pipeline con dbt + DuckDB

[![dbt build](https://github.com/pyrawn/indep-dbt/actions/workflows/dbt.yml/badge.svg)](https://github.com/pyrawn/indep-dbt/actions/workflows/dbt.yml)
[![dbt docs](https://img.shields.io/badge/dbt%20docs-en%20l%C3%ADnea-FF694B?logo=dbt&logoColor=white)](https://pyrawn.github.io/indep-dbt/)
![dbt Core 1.12](https://img.shields.io/badge/dbt%20Core-1.12-FF694B)
![DuckDB](https://img.shields.io/badge/DuckDB-2.0-FFF000?logo=duckdb&logoColor=black)

[English](README.md) · **Español**

El INDEP (Instituto para Devolver al Pueblo lo Robado) es el organismo federal que vende bienes asegurados y de desecho: vehículos, inmuebles, joyería, mercancía y activos financieros. Publica como datos abiertos el resultado de cada subasta, licitación y adjudicación directa, pero repartido en archivos con nombres de columna distintos, cortes que se traslapan y valores escritos de muchas formas.

Este proyecto transforma cinco de esos CSV (fallos de enero 2024 a julio 2026, **30,746 filas crudas**) en un conjunto de tablas probadas, documentadas y listas para análisis, con **una fila por lote (24,699 lotes)**. Todo corre en una laptop: dbt Core con el adaptador de DuckDB, sin data warehouse ni credenciales.

**Documentación y grafo de linaje:** <https://pyrawn.github.io/indep-dbt/>

## Qué demuestra este proyecto

* **Modelado por capas** (`raw → staging → intermediate → marts`), cada una en su propio esquema, con un macro `generate_schema_name` propio.
* **Calidad de datos sobre datos públicos desordenados**: conciliar cinco archivos con dos esquemas, quitar cortes traslapados, corregir columnas intercambiadas y normalizar una docena de formas de escribir el mismo valor.
* **Deduplicación con una clave explícita y documentada** (`lote_id`) y una regla clara de qué versión de cada lote se conserva.
* **Tests que de verdad pueden fallar**: 75 tests de datos, incluidos tests singulares que revisan la deduplicación *sin depender* de la clave que ella misma genera, y tests de nivel `warn` que avisan de patrones nuevos en la fuente en lugar de esconderlos.
* **Macros Jinja reutilizables** para limpiar texto, convertir tipos y calcular las métricas que comparten todos los marts.
* **CI/CD**: cada push corre `dbt build` en GitHub Actions y publica el sitio de dbt docs en GitHub Pages.

## Linaje

```mermaid
flowchart LR
    subgraph raw["raw (seeds)"]
        r24[raw_ventas_2024]
        r25n[raw_ventas_2025_nov]
        r25[raw_ventas_2025]
        r26m[raw_ventas_2026_may]
        r26a[raw_ventas_2026_ago]
        cat[catalogo_estados]
    end
    subgraph staging["staging (vistas)"]
        s24[stg_ventas_2024]
        s25n[stg_ventas_2025_nov]
        s25[stg_ventas_2025]
        s26m[stg_ventas_2026_may]
        s26a[stg_ventas_2026_ago]
    end
    subgraph intermediate["intermediate"]
        int[int_lotes_unificados]
    end
    subgraph marts["marts"]
        fct[fct_eventos]
        a1[agg_ventas_por_anio]
        a2[agg_ventas_por_tipo_evento]
        a3[agg_ventas_por_tipo_bien]
    end
    r24 --> s24 --> int
    r25n --> s25n --> int
    r25 --> s25 --> int
    r26m --> s26m --> int
    r26a --> s26a --> int
    cat --> int
    int --> fct
    fct --> a1
    fct --> a2
    fct --> a3
```

| Capa | Materialización | Qué hace |
|---|---|---|
| **raw** | seeds | Los cinco archivos del INDEP byte por byte como se publicaron (su MD5 coincide con el original), con todas las columnas como texto para no alterar nada antes de staging. Más `catalogo_estados`, un catálogo hecho a mano que lleva cada forma de escribir un estado a su nombre oficial y clave ISO. |
| **staging** | vistas | Una vista por archivo. Renombra al esquema común, convierte tipos (enteros, fechas y precios `DECIMAL(18,2)`), marca cada archivo con su orden de corte global y reduce el resultado del lote a `Vendido`, `Desierto` u `Otro / sin venta`. Sin joins ni deduplicación. |
| **intermediate** | tabla | `int_lotes_unificados`: une las cinco vistas, corrige columnas intercambiadas, normaliza categorías y estados, construye `lote_id` y deja una fila por lote. |
| **marts** | tablas | `fct_eventos` (una fila por lote con bandera de venta, días a fallo y sobreprecio) y tres resúmenes por año, tipo de evento y tipo de bien. |

## Problemas encontrados en los datos y cómo se resuelven

| Problema en la fuente | Solución |
|---|---|
| El archivo 2024 usa otros nombres de columna (`tipoevento`, `fechafallo`…) y tiene 17 columnas en vez de 16. | Su propia vista de staging lo lleva al esquema común. |
| Los archivos de noviembre 2025 y mayo 2026 son cortes previos: todos sus lotes vuelven a aparecer en el 2025 completo y en el de agosto 2026. | Cada archivo tiene un `orden_corte` global (1 a 5) y para cada lote gana el corte más reciente. Un test `warn` avisa si un lote desaparece entre cortes. |
| 23 lotes capturados dos veces en el archivo 2024. | Los colapsa la misma deduplicación. |
| El archivo 2024 repite los 213 lotes del evento `SEI 1/24`: una vez numerados 1–213 y otra 10001–10213 (la numeración que usan todos los demás eventos `SEI` de 2024), con contenido idéntico. | Se descartan las filas cuyo gemelo *L* + 10000 en el mismo evento y archivo es idéntico. Sin esto se contaban dos veces 213 lotes, 6 ventas y 2.05 M MXN. |
| En 458 filas del archivo de agosto 2026 `tipo_evento` y `evento` vienen intercambiados (`SMM 02/26` aparece como tipo de evento). | Regla genérica: si `tipo_evento` parece un código de evento y `evento` nombra un tipo de evento, se intercambian. Un test `warn` avisa si la regla se activa en otro lugar. |
| El mismo valor escrito de muchas formas: `Vendido` / `VENDIDO` / `Ganador`; `Subasta Muebles a Martillo` / `Subasta a Martillo`; `Mueble` / `Muebles` / `Vehículo`… | Se normaliza con mapeos explícitos. **Un valor desconocido queda en NULL, no en una categoría por defecto**, así `not_null` y `accepted_values` detienen el build. |
| Estados con mayúsculas mezcladas, errores (`Chuihuahua`, `San Luis Posotí`), ciudades (`Cancun`) o regiones (`Noreste`). | Se cruzan con `catalogo_estados`; las regiones conocidas quedan como `Región (sin estado)` y cualquier otro valor sin mapear lo reporta un test. |
| Códigos de evento escritos como `SEI 1/24`, `SEI 5-24`, `SMM 02/26`; espacios no separables (U+00A0) en algunas descripciones. | La clave usa `evento_clave`: mayúsculas, sin acentos, `/` y `-` equivalentes, sin ceros a la izquierda y NBSP tratado como espacio. |

Notas completas de la exploración: [`docs/exploracion.md`](docs/exploracion.md).

## Decisiones de diseño

* **Granularidad:** una fila por lote *por evento*. Un bien que queda desierto y se vuelve a ofrecer en otro evento cuenta una vez en cada uno, así que la tasa de venta es por oferta.
* **Clave:** `lote_id = md5(anio | evento_clave | lote)`.
* **Qué versión gana:** la fila del corte más reciente (`orden_corte desc`), con el orden de la fila en el archivo como desempate.
* **Sobreprecio** en los resúmenes es ponderado: monto vendido total / precio de salida total de los lotes vendidos − 1.
* **Fallar en voz alta:** las reglas de limpieza nunca mandan un valor nuevo a una categoría por defecto; una escritura nueva rompe el build o genera una advertencia.

## Tests

`dbt build` ejecuta **91 nodos: 6 seeds, 10 modelos y 75 tests de datos**, todos en verde.

Los tests genéricos cubren `unique` / `not_null` sobre `lote_id` y sobre la columna de agrupación de cada resumen, `not_null` en las columnas clave de staging, `accepted_values` en resultado, tipo de evento, tipo de bien y año, y un test `relationships` de la tabla de hechos a la intermedia. Tests singulares:

| Test | Revisa |
|---|---|
| `assert_no_se_pierden_lotes` | Cada fila de staging sigue en `fct_eventos`, buscada **por contenido** (año, fecha de fallo, evento, precio de salida, descripción) y no por `lote_id`, para que una clave equivocada no se confirme a sí misma. |
| `assert_sin_bloques_repetidos` | Ningún lote aparece dos veces en un evento con números que difieren en un múltiplo de 10000 y contenido idéntico. |
| `assert_sin_columnas_intercambiadas` | No queda ningún código de evento en `tipo_evento` ni ningún tipo de evento en `evento`. |
| `assert_intercambios_esperados` *(warn)* | La regla de intercambio solo se activa en las 458 filas conocidas de agosto 2026. |
| `assert_cortes_previos_contenidos` *(warn)* | Cada lote de un corte previo vuelve a aparecer en el corte más reciente de su año. |
| `assert_estados_mapeados` | Cada estado es un estado conocido, una región conocida o un valor explícito de "sin dato". |
| `assert_vendidos_tienen_precio` | Cada lote vendido tiene un precio de venta positivo. |
| `assert_fallo_no_antes_de_convocatoria` | Ningún fallo ocurre antes de su convocatoria. |

Los tests de deduplicación y de estados se probaron por mutación: al quitar la corrección de `SEI 1/24`, `assert_sin_bloques_repetidos` falla con 213 filas, y al romper el mapeo de una región, `assert_estados_mapeados` falla.

## Resultados

| Año | Lotes ofertados | Lotes vendidos | Tasa de venta | Monto vendido (MXN) | Sobreprecio |
|---|---|---|---|---|---|
| 2024 | 18,039 | 4,209 | 23.3% | 543.3 M | 44.5% |
| 2025 | 5,235 | 2,262 | 43.2% | 129.7 M | 28.0% |
| 2026 (a julio) | 1,425 | 897 | 62.9% | 53.1 M | 78.0% |

| Tipo de evento | Lotes ofertados | Tasa de venta | Monto vendido (MXN) | Sobreprecio |
|---|---|---|---|---|
| Subasta a Martillo | 4,400 | 69.7% | 299.5 M | 98.6% |
| Licitación Pública | 1,647 | 3.3% | 216.2 M | 16.6% |
| Subasta Electrónica | 17,074 | 15.8% | 197.4 M | 22.6% |
| Adjudicación Directa | 1,578 | 97.7% | 13.1 M | 30.0% |

La tasa de venta casi se triplica de 2024 a 2026, y las subastas presenciales a martillo venden la mayoría de sus lotes a casi el doble del precio de salida. Las licitaciones venden muy pocos lotes, pero son inmuebles, así que aun así generan el segundo monto más alto. Los años no son comparables como periodos completos: no hay fallos publicados entre noviembre 2024 y julio 2025, y 2026 solo llega a julio.

## Cómo correrlo

Requiere Python 3.11 o más reciente (`duckdb` 2.x no se instala en 3.10).

```bash
python3 -m venv .venv                # Windows: py -3.13 -m venv .venv
source .venv/bin/activate            # Windows: .venv\Scripts\activate
pip install -r requirements.txt      # dbt-core 1.12, dbt-duckdb 1.11, duckdb 2.0

dbt debug --profiles-dir .           # revisa profiles.yml y la conexión a DuckDB
dbt build --profiles-dir .           # carga seeds, construye los modelos y corre los tests
dbt docs generate --profiles-dir .
dbt docs serve --profiles-dir .      # http://localhost:8080
```

`profiles.yml` vive en el proyecto y apunta a `indep.duckdb` con una ruta relativa, así que la base se crea junto al proyecto en la primera corrida. Se puede consultar con la CLI de DuckDB o desde Python, por ejemplo `select * from marts.agg_ventas_por_anio`.

## Estructura

```
seeds/          los cinco archivos del INDEP tal como se publicaron, más catalogo_estados.csv
models/
  staging/      una vista por archivo fuente
  intermediate/ int_lotes_unificados
  marts/        fct_eventos y tres resúmenes agg_*
macros/         limpieza, nombres de esquema y métricas compartidas
tests/          tests singulares de datos
docs/           notas de exploración (página principal de dbt docs)
site/           copia estática de dbt docs (abre index.html sin conexión)
.github/        CI: dbt build en cada push y publicación de docs en GitHub Pages
```

## Fuente de datos

Resultados de eventos comerciales publicados por el INDEP como datos abiertos del Gobierno de México. Los archivos originales se incluyen sin cambios en `seeds/` para que el proyecto sea reproducible.

## Licencia

* **Código y documentación** (modelos, macros, tests, configuración, docs y `seeds/catalogo_estados.csv`): [MIT](LICENSE).
* **Datos fuente del INDEP** (`seeds/raw_ventas_*.csv`): datos abiertos del Gobierno de México bajo la [Licencia de Libre Uso MX](https://datos.gob.mx/libreusomx), que pide citar la fuente. Detalles y atribución en [`DATA_LICENSE.md`](DATA_LICENSE.md).

Este proyecto no está afiliado ni respaldado por el INDEP.

---

Hecho por Julio De Aquino con apoyo de Claude (Anthropic).
