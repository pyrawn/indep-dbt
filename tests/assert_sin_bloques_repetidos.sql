-- No lot may appear twice in the same event under two numbers that differ by a
-- multiple of 10000 with identical content (the pattern of the repeated
-- SEI 1/24 block). Generic items that are really different lots differ in
-- number by small amounts, not by exact multiples of 10000.
select a.lote_id, a.evento, a.lote, b.lote as lote_gemelo
from {{ ref('fct_eventos') }} as a
join {{ ref('fct_eventos') }} as b
  on {{ clave_evento('a.evento') }} = {{ clave_evento('b.evento') }}
 and a.anio = b.anio
 and b.lote > a.lote
 and (b.lote - a.lote) % 10000 = 0
 and a.descripcion_lote  is not distinct from b.descripcion_lote
 and a.precio_salida_mxn is not distinct from b.precio_salida_mxn
 and a.fecha_fallo       is not distinct from b.fecha_fallo
 and a.resultado         is not distinct from b.resultado
