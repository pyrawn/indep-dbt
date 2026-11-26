-- Final fact table: one row per lot offered by INDEP (2024 to 2026),
-- with the derived measures used in the analysis.

with lotes as (
    select * from {{ ref('int_lotes_unificados') }}
)

select
    lote_id,
    anio,
    tipo_evento,
    evento,
    fecha_convocatoria,
    fecha_fallo,
    date_diff('day', fecha_convocatoria, fecha_fallo)         as dias_convocatoria_a_fallo,
    tipo_bien,
    subtipo_bien,
    lote,
    descripcion_lote,
    estado_bien,
    entidad_transferente,
    resultado,
    resultado_original,
    (resultado = 'Vendido')::integer                          as es_vendido,
    precio_salida_mxn,
    case when resultado = 'Vendido' then precio_venta_mxn end as precio_venta_mxn,
    case when resultado = 'Vendido'
         then precio_venta_mxn - precio_salida_mxn end        as sobreprecio_mxn,
    case when resultado = 'Vendido' and precio_salida_mxn > 0
         then precio_venta_mxn / precio_salida_mxn - 1 end    as sobreprecio_pct,
    estado_comprador,
    archivo_origen,
    versiones_en_archivos,
    columnas_intercambiadas                                   as tenia_columnas_intercambiadas
from lotes
