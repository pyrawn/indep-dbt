{{ config(severity='warn') }}
-- Swapped columns are only known in the 7 Aug 2026 file (458 rows, event
-- SMM 02/26). Warn if the generic rule fires anywhere else or a different
-- number of times, so a new pattern gets reviewed by a person.
select archivo_origen, count(*) as filas_intercambiadas
from {{ ref('int_lotes_unificados') }}
where columnas_intercambiadas
group by archivo_origen
having archivo_origen <> 'b2_resultado_eventos_comerciales_7_agosto_2026.csv'
    or count(*) <> 458
