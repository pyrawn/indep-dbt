-- Staging for INDEP_5_Resultados_de_Ventas.csv (fallos de 2024).
-- This file uses its own column names (no underscores) and carries two
-- buyer state columns: the raw one and a cleaned label (_etq). Only renames,
-- type casts and the 3 value result are done here.

with fuente as (
    select * from {{ ref('raw_ventas_2024') }}
)

select
    'INDEP_5_Resultados_de_Ventas.csv'                 as archivo_origen,
    1                                                   as orden_corte,
    {{ a_numero('consecutivo', 'integer') }}            as consecutivo,
    {{ a_numero('anio', 'integer') }}                   as anio,
    tipoevento                                          as tipo_evento,
    evento                                              as evento,
    {{ a_fecha('fechaconvocatoria') }}                  as fecha_convocatoria,
    {{ a_fecha('fechafallo') }}                         as fecha_fallo,
    tipobien                                            as tipo_bien,
    subtipobien                                         as subtipo_bien,
    {{ a_numero('lote', 'integer') }}                   as lote,
    descripcionlote                                     as descripcion_lote,
    estado                                              as estado_bien,
    entidadtransferente                                 as entidad_transferente,
    {{ a_numero('preciosalidamontoenmxn') }}            as precio_salida_mxn,
    {{ a_numero('precioventamontoenmxn') }}             as precio_venta_mxn,
    resultado                                           as resultado_original,
    {{ normaliza_resultado('resultado') }}              as resultado,
    estadocomprador_etq                                 as estado_comprador
from fuente
