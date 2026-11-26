-- Staging for b2_resultado_eventos_comerciales_7_agosto_2026.csv.
-- Corte del 7 de agosto 2026, el más reciente. En 458 filas trae tipo_evento y evento intercambiados; se corrige en la capa intermedia, no aquí.
-- Only renames, type casts and the 3 value result are done here.

with fuente as (
    select * from {{ ref('raw_ventas_2026_ago') }}
)

select
    'b2_resultado_eventos_comerciales_7_agosto_2026.csv' as archivo_origen,
    5 as orden_corte,
    {{ a_numero('consecutivo', 'integer') }}            as consecutivo,
    {{ a_numero('anio', 'integer') }}                   as anio,
    tipo_evento                                         as tipo_evento,
    evento                                              as evento,
    {{ a_fecha('fecha_convocatoria') }}                 as fecha_convocatoria,
    {{ a_fecha('fecha_fallo') }}                        as fecha_fallo,
    tipo_bien                                           as tipo_bien,
    subtipo_bien                                        as subtipo_bien,
    {{ a_numero('lote', 'integer') }}                   as lote,
    descripcion_lote                                    as descripcion_lote,
    estado                                              as estado_bien,
    entidad_transferente                                as entidad_transferente,
    {{ a_numero('precio_salida_monto_mxn') }}           as precio_salida_mxn,
    {{ a_numero('precio_venta_monto_mxn') }}            as precio_venta_mxn,
    resultado                                           as resultado_original,
    {{ normaliza_resultado('resultado') }}              as resultado,
    estado_donde_radica_comprador                       as estado_comprador
from fuente
