{#
  Summary measures shared by the three agg_* marts.
  tasa_venta: sold lots / offered lots.
  sobreprecio_pct: weighted overprice = total sale amount / total starting price of sold lots - 1.
#}
{% macro metricas_resumen() -%}
    count(*)                                                     as lotes_ofertados,
    sum(es_vendido)                                              as lotes_vendidos,
    count(*) filter (where resultado = 'Desierto')               as lotes_desiertos,
    count(*) filter (where resultado = 'Otro / sin venta')       as lotes_otro_sin_venta,
    round(sum(es_vendido) / count(*), 4)                         as tasa_venta,
    sum(precio_salida_mxn) filter (where es_vendido = 1)         as monto_salida_vendidos_mxn,
    sum(precio_venta_mxn)                                        as monto_vendido_mxn,
    round(
        sum(precio_venta_mxn)
        / nullif(sum(precio_salida_mxn) filter (where es_vendido = 1), 0) - 1,
        4
    )                                                            as sobreprecio_pct,
    round(avg(dias_convocatoria_a_fallo), 1)                     as dias_promedio_convocatoria_a_fallo
{%- endmacro %}
