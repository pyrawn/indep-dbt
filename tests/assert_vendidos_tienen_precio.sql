-- Every sold lot must have a positive sale price.
select lote_id, precio_venta_mxn
from {{ ref('fct_eventos') }}
where es_vendido = 1 and (precio_venta_mxn is null or precio_venta_mxn <= 0)
