-- Summary of INDEP sales by año.

select
    anio,
    {{ metricas_resumen() }}
from {{ ref('fct_eventos') }}
group by anio
order by anio
