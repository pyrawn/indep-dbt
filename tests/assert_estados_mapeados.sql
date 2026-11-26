-- A state value that is neither "no data", a known state spelling nor a known
-- region ends up NULL in the model. List those so the catalog gets updated.
select lote_id, 'estado_bien' as columna, estado_bien_original as valor
from {{ ref('int_lotes_unificados') }}
where estado_bien is null
  and not {{ estado_sin_dato('estado_bien_original') }}
union all
select lote_id, 'estado_comprador', estado_comprador_original
from {{ ref('int_lotes_unificados') }}
where resultado = 'Vendido'
  and estado_comprador is null
  and not {{ estado_sin_dato('estado_comprador_original') }}
