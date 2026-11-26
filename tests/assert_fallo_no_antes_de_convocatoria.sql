-- An award cannot happen before its announcement.
select lote_id, fecha_convocatoria, fecha_fallo
from {{ ref('fct_eventos') }}
where dias_convocatoria_a_fallo < 0
