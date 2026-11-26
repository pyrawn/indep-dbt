-- One row per lot across the three years (2024, 2025, 2026).
--
-- Steps
--   1. Union the five staging models (columns already share names and types).
--   2. Fix swapped columns: a row is swapped when tipo_evento holds an event
--      code and evento holds an event type. In the 7 Aug 2026 file 458 rows
--      carry 'SMM 02/26' in tipo_evento and 'Subasta Presencial a Martillo
--      SMM 02/36' in evento. The rule is generic (any code, any file) and
--      assert_intercambios_esperados warns if it fires anywhere else.
--   3. Normalize text that is written in several ways (event type, asset
--      type, states, extra spaces). Unknown values become NULL so the tests
--      stop the build instead of filing them under a default.
--   4. Build lote_id = md5(year | event key | lot). The event key ignores
--      case, accents, the '/' vs '-' separator and leading zeros.
--   5. Drop the repeated block of SEI 1/24: the 2024 file lists its 213 lots
--      twice, once as 1..213 and once as 10001..10213 (the numbering every
--      other 2024 SEI event uses), with identical content.
--   6. Remove duplicates: the Nov 2025 and May 2026 files are earlier cuts of
--      the full 2025 file and the Aug 2026 file, and 2024 has 23 lots entered
--      twice. For each lote_id the row from the most recent cut wins
--      (orden_corte is global across all files).

with unidos as (

    select * from {{ ref('stg_ventas_2024') }}
    union all by name
    select * from {{ ref('stg_ventas_2025_nov') }}
    union all by name
    select * from {{ ref('stg_ventas_2025') }}
    union all by name
    select * from {{ ref('stg_ventas_2026_may') }}
    union all by name
    select * from {{ ref('stg_ventas_2026_ago') }}

),

intercambio_detectado as (

    select
        *,
        coalesce(
            {{ parece_codigo_evento('tipo_evento') }}
            and {{ parece_tipo_evento('evento') }}
            and not {{ parece_tipo_evento('tipo_evento') }},
            false
        ) as columnas_intercambiadas
    from unidos

),

con_columnas_en_su_lugar as (

    select
        * exclude (tipo_evento, evento),
        case when columnas_intercambiadas then evento else tipo_evento end as tipo_evento,
        case when columnas_intercambiadas then tipo_evento else evento end as evento
    from intercambio_detectado

),

estados as (

    select nombre_fuente, estado from {{ ref('catalogo_estados') }}

),

normalizados as (

    select
        lotes.archivo_origen,
        lotes.orden_corte,
        lotes.consecutivo,
        lotes.columnas_intercambiadas,

        md5(
            cast(lotes.anio as varchar) || '|'
            || {{ clave_evento('lotes.evento') }} || '|'
            || cast(lotes.lote as varchar)
        )                                                        as lote_id,
        {{ clave_evento('lotes.evento') }}                       as evento_clave,

        lotes.anio,
        case
            when {{ texto_clave('lotes.tipo_evento') }} like '%MARTILLO%'     then 'Subasta a Martillo'
            when {{ texto_clave('lotes.tipo_evento') }} like '%ELECTRONICA%'  then 'Subasta Electrónica'
            when {{ texto_clave('lotes.tipo_evento') }} like '%LICITACION%'   then 'Licitación Pública'
            when {{ texto_clave('lotes.tipo_evento') }} like '%ADJUDICACION%' then 'Adjudicación Directa'
            else {{ texto_limpio('lotes.tipo_evento') }}   -- fails accepted_values
        end                                                      as tipo_evento,
        {{ texto_limpio('lotes.evento') }}                       as evento,
        lotes.fecha_convocatoria,
        lotes.fecha_fallo,

        case
            when {{ texto_clave('lotes.tipo_bien') }} like '%INMUEBLE%'   then 'Bienes Inmuebles'
            when {{ texto_clave('lotes.tipo_bien') }} like '%FINANCIERO%' then 'Activos Financieros'
            when regexp_matches(
                    {{ texto_clave('lotes.tipo_bien') }},
                    '(MUEBLE|VEHICULO|MERCANCIA|JOYERIA|EMBARCACION|AERONAVE)'
                 )                                                       then 'Bienes Muebles'
        end                                                      as tipo_bien,   -- NULL if unknown: fails not_null
        lotes.tipo_bien                                          as tipo_bien_original,
        {{ texto_limpio('lotes.subtipo_bien') }}                 as subtipo_bien,
        lotes.lote,
        {{ texto_limpio('lotes.descripcion_lote') }}             as descripcion_lote,

        case
            when {{ estado_sin_dato('lotes.estado_bien') }} then null
            when eb.estado is not null                      then eb.estado
            when {{ es_region('lotes.estado_bien') }}       then 'Región (sin estado)'
        end                                                      as estado_bien,   -- NULL if unmapped
        lotes.estado_bien                                        as estado_bien_original,
        {{ texto_limpio('lotes.entidad_transferente') }}         as entidad_transferente,

        lotes.precio_salida_mxn,
        lotes.precio_venta_mxn,
        lotes.resultado_original,
        lotes.resultado,
        case when lotes.resultado = 'Vendido' then ec.estado end as estado_comprador,
        lotes.estado_comprador                                   as estado_comprador_original

    from con_columnas_en_su_lugar as lotes
    left join estados as eb
        on {{ texto_clave('lotes.estado_bien') }} = eb.nombre_fuente
    left join estados as ec
        on {{ texto_clave('lotes.estado_comprador') }} = ec.nombre_fuente

),

-- Rows of a lot numbered L when the same event and file also list it as
-- L + 10000 with identical content (the repeated block of SEI 1/24).
sin_bloque_repetido as (

    select n.*
    from normalizados as n
    where not exists (
        select 1
        from normalizados as copia
        where copia.archivo_origen = n.archivo_origen
          and copia.evento_clave   = n.evento_clave
          and n.lote < 10000
          and copia.lote = n.lote + 10000
          and copia.descripcion_lote  is not distinct from n.descripcion_lote
          and copia.precio_salida_mxn is not distinct from n.precio_salida_mxn
          and copia.precio_venta_mxn  is not distinct from n.precio_venta_mxn
          and copia.resultado         is not distinct from n.resultado
          and copia.fecha_fallo       is not distinct from n.fecha_fallo
    )

),

deduplicados as (

    select
        *,
        count(*) over (partition by lote_id) as versiones_en_archivos
    from sin_bloque_repetido
    qualify row_number() over (
        partition by lote_id
        order by orden_corte desc, consecutivo
    ) = 1

)

select * from deduplicados
