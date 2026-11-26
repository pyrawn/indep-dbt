# INDEP sales results: a dbt + DuckDB pipeline

[![dbt build](https://github.com/pyrawn/indep-dbt/actions/workflows/dbt.yml/badge.svg)](https://github.com/pyrawn/indep-dbt/actions/workflows/dbt.yml)
[![dbt docs](https://img.shields.io/badge/dbt%20docs-live-FF694B?logo=dbt&logoColor=white)](https://pyrawn.github.io/indep-dbt/)
![dbt Core 1.12](https://img.shields.io/badge/dbt%20Core-1.12-FF694B)
![DuckDB](https://img.shields.io/badge/DuckDB-2.0-FFF000?logo=duckdb&logoColor=black)

**English** · [Español](README.es.md)

INDEP (*Instituto para Devolver al Pueblo lo Robado*) is the Mexican federal agency that sells seized and surplus goods: vehicles, real estate, jewelry, merchandise and financial assets. It publishes the result of every auction, tender and direct award as open data, split across files that use different column names, overlapping cuts and inconsistent spellings.

This project turns five of those CSV files (awards from January 2024 to July 2026, **30,746 raw rows**) into a tested, documented set of analysis-ready tables with **one row per lot (24,699 lots)**. It runs entirely on a laptop: dbt Core with the DuckDB adapter, no warehouse and no credentials.

**Browse the documentation and lineage graph:** <https://pyrawn.github.io/indep-dbt/>

## What this project demonstrates

* **Layered modeling** (`raw → staging → intermediate → marts`), each layer in its own schema, with a custom `generate_schema_name` macro.
* **Data-quality work on messy public data**: reconciling five files with two schemas, removing overlapping cuts, fixing swapped columns and normalizing a dozen spellings of the same value.
* **Deduplication with an explicit, documented key** (`lote_id`) and a rule for which version of a lot wins.
* **Tests that can actually fail**: 75 data tests, including singular tests that check the dedup logic *independently* of the key it produces, plus `warn`-level tests that flag new source patterns for review instead of hiding them.
* **Reusable Jinja macros** for cleaning text, parsing types and computing the summary metrics shared by every mart.
* **CI/CD**: every push runs `dbt build` on GitHub Actions and publishes the dbt docs site to GitHub Pages.

## Lineage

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
    subgraph staging["staging (views)"]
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

| Layer | Materialization | What it does |
|---|---|---|
| **raw** | seeds | The five INDEP files byte for byte as published (MD5 matches the originals), every column loaded as text so nothing is coerced before staging. Plus `catalogo_estados`, a hand-built map from every spelling of a Mexican state to its official name and ISO code. |
| **staging** | views | One view per file. Renames to a common schema, casts types (integers, dates, `DECIMAL(18,2)` prices), tags each file with its global cut order and reduces the lot result to `Vendido`, `Desierto` or `Otro / sin venta`. No joins, no dedup. |
| **intermediate** | table | `int_lotes_unificados`: unions the five views, fixes swapped columns, normalizes categories and states, builds `lote_id` and keeps one row per lot. |
| **marts** | tables | `fct_eventos` (one row per lot with sale flag, days to award and overprice) and three summaries by year, event type and asset type. |

## Data problems found and how they are handled

| Problem in the source | Handling |
|---|---|
| The 2024 file uses different column names (`tipoevento`, `fechafallo`…) and has 17 columns instead of 16. | Its own staging view maps it to the common schema. |
| The Nov 2025 and May 2026 files are earlier cuts: every lot in them reappears in the full 2025 and Aug 2026 files. | Every file gets a global `orden_corte` (1 to 5); for each lot the most recent cut wins. A `warn` test flags lots that disappear between cuts. |
| 23 lots entered twice in the 2024 file. | Collapsed by the same dedup. |
| The 2024 file lists all 213 lots of event `SEI 1/24` twice, numbered 1–213 and again 10001–10213 (the scheme every other 2024 `SEI` event uses), with identical content. | Rows whose twin *L* + 10000 in the same event and file is identical are dropped. Without this, 213 lots, 6 sales and MXN 2.05 M were double-counted. |
| In 458 rows of the Aug 2026 file `tipo_evento` and `evento` are swapped (`SMM 02/26` sits in the event type). | Generic rule: if `tipo_evento` looks like an event code and `evento` names an event type, swap them back. A `warn` test fires if the rule triggers anywhere else. |
| The same value written many ways: `Vendido` / `VENDIDO` / `Ganador`; `Subasta Muebles a Martillo` / `Subasta a Martillo`; `Mueble` / `Muebles` / `Vehículo`… | Normalized with explicit mappings. **Unknown values become NULL, not a default**, so `not_null` / `accepted_values` stop the build. |
| States in mixed case, with typos (`Chuihuahua`, `San Luis Posotí`), cities (`Cancun`) or regions (`Noreste`). | Matched against `catalogo_estados`; known regions become `Región (sin estado)`; any other unmatched value is reported by a test. |
| Event codes written as `SEI 1/24`, `SEI 5-24`, `SMM 02/26`; non-breaking spaces (U+00A0) in some descriptions. | The key uses `evento_clave`: uppercase, no accents, `/` and `-` treated alike, no leading zeros, NBSP treated as a space. |

Full exploration notes: [`docs/exploracion.md`](docs/exploracion.md).

## Key design decisions

* **Grain:** one row per lot *per event*. A good that goes unsold and is offered again in a later event counts once in each, so the sale rate is per offer.
* **Key:** `lote_id = md5(anio | evento_clave | lote)`.
* **Which version wins:** the row from the most recent cut (`orden_corte desc`), tie-broken by source row order.
* **Overprice** in the summaries is weighted: total sale amount / total starting price of sold lots − 1.
* **Fail loudly:** cleaning rules never silently fall back to a default category; new spellings break the build or raise a warning.

## Tests

`dbt build` runs **91 nodes: 6 seeds, 10 models and 75 data tests**, all passing.

Generic tests cover `unique` / `not_null` on `lote_id` and on every summary's grouping column, `not_null` on the key staging columns, `accepted_values` on result, event type, asset type and year, and a `relationships` test from the fact table to the intermediate model. Singular tests:

| Test | Checks |
|---|---|
| `assert_no_se_pierden_lotes` | Every staging row is still in `fct_eventos`, matched **on content** (year, award date, event key, starting price, description), not on `lote_id`, so a wrong key cannot confirm itself. |
| `assert_sin_bloques_repetidos` | No lot appears twice in an event under numbers that differ by a multiple of 10000 with identical content. |
| `assert_sin_columnas_intercambiadas` | No event code left in `tipo_evento` and no event type left in `evento`. |
| `assert_intercambios_esperados` *(warn)* | The swap rule only fires on the 458 known rows of Aug 2026. |
| `assert_cortes_previos_contenidos` *(warn)* | Every lot of an earlier cut reappears in the newest cut of its year. |
| `assert_estados_mapeados` | Every state is a known state, a known region or an explicit "no data" value. |
| `assert_vendidos_tienen_precio` | Every sold lot has a positive sale price. |
| `assert_fallo_no_antes_de_convocatoria` | No award happens before its announcement. |

The dedup and state tests were mutation-checked: removing the `SEI 1/24` fix makes `assert_sin_bloques_repetidos` fail with 213 rows, and breaking a region mapping makes `assert_estados_mapeados` fail.

## Results

| Year | Lots offered | Lots sold | Sale rate | Amount sold (MXN) | Overprice |
|---|---|---|---|---|---|
| 2024 | 18,039 | 4,209 | 23.3% | 543.3 M | 44.5% |
| 2025 | 5,235 | 2,262 | 43.2% | 129.7 M | 28.0% |
| 2026 (to July) | 1,425 | 897 | 62.9% | 53.1 M | 78.0% |

| Event type | Lots offered | Sale rate | Amount sold (MXN) | Overprice |
|---|---|---|---|---|
| Subasta a Martillo (live hammer auction) | 4,400 | 69.7% | 299.5 M | 98.6% |
| Licitación Pública (public tender) | 1,647 | 3.3% | 216.2 M | 16.6% |
| Subasta Electrónica (online auction) | 17,074 | 15.8% | 197.4 M | 22.6% |
| Adjudicación Directa (direct award) | 1,578 | 97.7% | 13.1 M | 30.0% |

The sale rate almost triples from 2024 to 2026, and live hammer auctions sell most of their lots at close to twice the starting price. Tenders sell very few lots, but they are real estate, so they still bring in the second largest amount. The years are not comparable as complete periods: no awards were published between November 2024 and July 2025, and 2026 only reaches July.

## Run it locally

Requires Python 3.11 or newer (`duckdb` 2.x does not install on 3.10).

```bash
python3 -m venv .venv                # Windows: py -3.13 -m venv .venv
source .venv/bin/activate            # Windows: .venv\Scripts\activate
pip install -r requirements.txt      # dbt-core 1.12, dbt-duckdb 1.11, duckdb 2.0

dbt debug --profiles-dir .           # checks profiles.yml and the DuckDB connection
dbt build --profiles-dir .           # loads seeds, builds every model, runs every test
dbt docs generate --profiles-dir .
dbt docs serve --profiles-dir .      # http://localhost:8080
```

`profiles.yml` lives in the project and points to `indep.duckdb` with a relative path, so the database is created next to the project on the first run. Query it with the DuckDB CLI or Python, for example `select * from marts.agg_ventas_por_anio`.

## Project layout

```
seeds/          the five INDEP files as published, plus catalogo_estados.csv
models/
  staging/      one view per source file
  intermediate/ int_lotes_unificados
  marts/        fct_eventos and three agg_* summaries
macros/         cleaning helpers, schema naming and shared summary metrics
tests/          singular data tests
docs/           exploration notes (the overview page of dbt docs)
site/           a prebuilt static copy of the dbt docs (open index.html offline)
.github/        CI: dbt build on every push, docs published to GitHub Pages
```

## Data source

Results of commercial events (*resultados de eventos comerciales*) published by INDEP as open data from the Government of Mexico. The raw files are included unchanged in `seeds/` so the project is reproducible.

## License

* **Code and documentation** (models, macros, tests, configuration, docs and `seeds/catalogo_estados.csv`): [MIT](LICENSE).
* **INDEP source data** (`seeds/raw_ventas_*.csv`): Mexican government open data under the [Licencia de Libre Uso MX](https://datos.gob.mx/libreusomx), which requires crediting the source. Details and attribution in [`DATA_LICENSE.md`](DATA_LICENSE.md).

This project is not affiliated with or endorsed by INDEP.

---

Built by Julio De Aquino with assistance from Claude (Anthropic).
