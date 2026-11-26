{% docs __overview__ %}
# INDEP sales pipeline (dbt + DuckDB)

This project cleans and models the results of INDEP auctions, tenders and direct
awards published in five CSV files, and leaves analysis ready tables in the
`marts` schema of `indep.duckdb`.

Layers: `raw` (seeds, files untouched) → `staging` (one view per file: rename and
type) → `intermediate` (one table with every lot, fixed and deduplicated) →
`marts` (`fct_eventos` plus summaries by year, event type and asset type).

## What the raw files contain (step 2, exploration)

| File | Rows | Award dates | Notes |
|---|---|---|---|
| INDEP_5_Resultados_de_Ventas.csv | 18,275 | 2024-01-15 to 2024-10-16 | Different column names (`tipoevento`, `fechafallo`, `preciosalidamontoenmxn`…); 17 columns instead of 16 because the buyer state comes twice (`estadocomprador` and the cleaned label `estadocomprador_etq`); 23 lots entered twice; the 213 lots of `SEI 1/24` listed twice (as 1..213 and again as 10001..10213, identical content); 4 rows without announcement date; sale price empty in 12,692 unsold lots. |
| resultado_eventos_comerciales_noviembre_2025.csv | 4,844 | 2025-08-06 to 2025-12-18 | Earlier cut of the 2025 file: all its lots are in the next file. 11 descriptions use non-breaking spaces (U+00A0). Calls the tenders `Licitación Pública Bienes Inmuebles` (344 rows). |
| b2_resultado_eventos_comerciales_2025.csv | 5,235 | 2025-08-06 to 2025-12-18 | Full 2025 file (391 lots more than November). UTF-8 BOM. Sale price empty in 375 lots. |
| b3_resultado_eventos_comerciales_mayo_2026.csv | 967 | 2026-01-15 to 2026-05-07 | Earlier cut of 2026: all its lots are in the August file. Transferring entity written in UPPERCASE. |
| b2_resultado_eventos_comerciales_7_agosto_2026.csv | 1,425 | 2026-01-15 to 2026-07-19 | Most recent 2026 cut. **In 458 rows `tipo_evento` and `evento` are swapped** (`tipo_evento = 'SMM 02/26'`, `evento = 'Subasta Presencial a Martillo SMM 02/36'`). |

Problems found across files:

* **Different names** for the same column in the 2024 file, and for the same
  category in different years (`Subasta Muebles a Martillo` / `Subasta a Martillo`,
  `Licitación Pública Bienes Inmuebles` / `Licitación Pública`; `tipo_bien`
  mixes `Bienes Muebles`, `Muebles`, `Mueble`, `Vehículo`, `Mercancía`…).
* **Upper and lower case**: `Vendido`, `VENDIDO`, `Desierto`, `DESIERTO`,
  `desierto`, `RETIRADO`, `BAJA`; states as `JALISCO` and `Jalisco`; entities
  as `IMSS ESTADO DE MEXICO PONIENTE` and `Imss Estado de Mexico Poniente`.
* **Empty values**: empty sale price for unsold lots (2024 and 2025) while 2026
  uses 0; buyer state as `-`, `Sin Dato` or `sin dato`; 4 missing announcement dates.
* **Repeated files**: November 2025 ⊂ 2025 and May 2026 ⊂ August 2026; together
  with the 2024 duplicates and the repeated SEI 1/24 block that is 6,047 repeated
  lot rows (30,746 rows → 24,699 lots).
* **Places that are not states**: `Noreste`, `Golfo`, `Bajío`, `Cancun`,
  `Tijuana`, `Mazatlán`, plus typos such as `Chuihuahua` and `San Luis Posotí`.

## Decisions

* **Result** is reduced to three values: `Vendido` (Vendido, VENDIDO, Ganador),
  `Desierto` (any casing) and `Otro / sin venta` (Baja, Baja total, Retirado,
  Venta cancelada). Any other spelling becomes NULL and stops the build.
* **Unique key** `lote_id = md5(anio | evento_clave | lote)`, where the event code
  is written in uppercase without accents, with `/` and `-` treated alike and no
  leading zeros, so that spellings do not split a lot.
* **Deduplication** keeps the row from the most recent cut, using a global cut
  order (1 = 2024 file ... 5 = August 2026), and drops the repeated SEI 1/24 block.
* **States** are matched against `catalogo_estados`; known regions become
  `Región (sin estado)`; anything else unmatched is reported by a test.
* **Overprice** in the summaries is weighted:
  sum of sale prices / sum of starting prices of sold lots − 1.
{% enddocs %}
