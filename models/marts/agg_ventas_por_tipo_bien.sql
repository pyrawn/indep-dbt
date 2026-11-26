-- Summary of INDEP sales by tipo de bien.

select
    tipo_bien,
    {{ metricas_resumen() }}
from {{ ref('fct_eventos') }}
group by tipo_bien
order by monto_vendido_mxn desc
