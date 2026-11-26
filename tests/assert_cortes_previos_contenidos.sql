{{ config(severity='warn') }}
-- Dedup assumes the Nov 2025 and May 2026 files are earlier cuts whose lots all
-- reappear in the newer file of the same year. Warn about lots of an earlier
-- cut that the newest cut of that year no longer lists (they are kept from the
-- older file, but someone should check why they disappeared).
with por_lote as (
    select anio, lote_id, max(orden_corte) as ultimo_corte
    from (
        select anio, orden_corte,
               md5(cast(anio as varchar) || '|' || {{ clave_evento("case when " ~ parece_codigo_evento('tipo_evento') ~ " then tipo_evento else evento end") }} || '|' || cast(lote as varchar)) as lote_id
        from (
            select * from {{ ref('stg_ventas_2025_nov') }}
            union all by name select * from {{ ref('stg_ventas_2025') }}
            union all by name select * from {{ ref('stg_ventas_2026_may') }}
            union all by name select * from {{ ref('stg_ventas_2026_ago') }}
        )
    )
    group by all
),
ultimo_por_anio as (
    select anio, max(ultimo_corte) as corte_mas_reciente from por_lote group by anio
)
select p.*
from por_lote as p
join ultimo_por_anio as u using (anio)
where p.ultimo_corte < u.corte_mas_reciente
