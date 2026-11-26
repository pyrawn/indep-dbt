-- Summary of INDEP sales by tipo de evento.

select
    tipo_evento,
    {{ metricas_resumen() }}
from {{ ref('fct_eventos') }}
group by tipo_evento
order by monto_vendido_mxn desc
