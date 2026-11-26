-- After the fix no event code may remain in the event type and no event type
-- may remain in the event column (checked on the source text, before tipo_evento
-- is reduced to four categories).
select lote_id, tipo_evento, evento
from {{ ref('int_lotes_unificados') }}
where {{ parece_tipo_evento('evento') }}
   or {{ parece_codigo_evento('tipo_evento') }}
