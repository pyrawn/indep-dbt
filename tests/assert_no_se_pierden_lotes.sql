-- Every lot in staging must still be in fct_eventos.
-- This check does not reuse lote_id: it matches on content (year, award date,
-- event key, starting price and description, ignoring spacing and trailing
-- punctuation such as the ';' one 2025 row gained) so a wrong key or a wrong
-- dedup rule shows up here instead of being confirmed by itself.
-- The repeated SEI 1/24 block is matched through its twin (lote + 10000).
with staging as (
    select anio, fecha_fallo, lote, precio_salida_mxn,
           {{ clave_evento("case when " ~ parece_codigo_evento('tipo_evento') ~ " then tipo_evento else evento end") }} as evento_clave,
           rtrim({{ texto_clave('descripcion_lote') }}, ' .;,') as descripcion
    from (
        select * from {{ ref('stg_ventas_2024') }}
        union all by name select * from {{ ref('stg_ventas_2025_nov') }}
        union all by name select * from {{ ref('stg_ventas_2025') }}
        union all by name select * from {{ ref('stg_ventas_2026_may') }}
        union all by name select * from {{ ref('stg_ventas_2026_ago') }}
    )
),
fct as (
    select anio, fecha_fallo, lote, precio_salida_mxn,
           {{ clave_evento('evento') }} as evento_clave,
           rtrim({{ texto_clave('descripcion_lote') }}, ' .;,') as descripcion
    from {{ ref('fct_eventos') }}
)
select s.*
from staging as s
where not exists (
    select 1 from fct as f
    where f.anio = s.anio
      and f.fecha_fallo = s.fecha_fallo
      and f.evento_clave = s.evento_clave
      and f.lote in (s.lote, s.lote + 10000)
      and f.precio_salida_mxn = s.precio_salida_mxn
      and f.descripcion is not distinct from s.descripcion
)
