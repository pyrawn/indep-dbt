{# Reusable cleaning helpers shared by the staging and intermediate models. #}

{#
  Uppercase, no accents, single spaces: a key for matching text that is written
  in different ways. Non-breaking spaces (U+00A0, found in the Nov 2025 file)
  count as spaces.
#}
{% macro texto_clave(col) -%}
    upper(strip_accents(trim(regexp_replace({{ col }}, '[\s\x{00A0}]+', ' ', 'g'))))
{%- endmacro %}

{# Trim and collapse repeated spaces (non-breaking ones included), keeping the original casing. #}
{% macro texto_limpio(col) -%}
    nullif(trim(regexp_replace({{ col }}, '[\s\x{00A0}]+', ' ', 'g')), '')
{%- endmacro %}

{#
  Matching key for an event code. On top of texto_clave it treats '/', '-' and
  spaces between the parts of a code as the same separator and drops leading
  zeros, so 'SEI 1/24', 'SEI 1-24' and 'SEI 01/24' give the same key.
  Session names ('Cuarta Sesión Ordinaria del Ejercicio 2026') keep their words.
#}
{% macro clave_evento(col) -%}
    regexp_replace(
        regexp_replace({{ texto_clave(col) }}, '\s*[/-]\s*', '/', 'g'),
        '(^|[^0-9])0+([0-9])', '\1\2', 'g'
    )
{%- endmacro %}

{#
  True when a text looks like an event code (SMM 02/26, SEI 5-24, LPBI 1/25,
  ADBM/1/2/25) and not like an event type or a session name.
#}
{% macro parece_codigo_evento(col) -%}
    regexp_full_match({{ texto_clave(col) }}, '[A-Z]{2,5}[ /-]?[0-9]{1,3}([/-][0-9]{1,4}){1,3}')
{%- endmacro %}

{# True when a text names an event type. #}
{% macro parece_tipo_evento(col) -%}
    regexp_matches({{ texto_clave(col) }}, '(SUBASTA|LICITACION|ADJUDICACION)')
{%- endmacro %}

{# Empty strings become NULL, then cast to a typed value (NULL if the cast fails). #}
{% macro a_numero(col, tipo='decimal(18,2)') -%}
    try_cast(nullif(trim({{ col }}), '') as {{ tipo }})
{%- endmacro %}

{% macro a_fecha(col) -%}
    try_cast(nullif(trim({{ col }}), '') as date)
{%- endmacro %}

{#
  The source files use many spellings for the result of a lot
  (Vendido, VENDIDO, Ganador, Desierto, desierto, Baja, BAJA, Baja total,
  Retirado, RETIRADO, Venta cancelada). They are reduced to three values.
  Any other spelling, or an empty value, becomes NULL so the not_null tests
  stop the build instead of hiding it under 'Otro / sin venta'.
#}
{% macro normaliza_resultado(col) -%}
    case
        when {{ texto_clave(col) }} in ('VENDIDO', 'GANADOR') then 'Vendido'
        when {{ texto_clave(col) }} = 'DESIERTO' then 'Desierto'
        when {{ texto_clave(col) }} in ('BAJA', 'BAJA TOTAL', 'RETIRADO', 'VENTA CANCELADA') then 'Otro / sin venta'
    end
{%- endmacro %}

{# Values that mean "no data" in state columns. #}
{% macro estado_sin_dato(col) -%}
    coalesce({{ texto_clave(col) }}, '') in ('', '-', 'SIN DATO', 'DESCONOCIDO')
{%- endmacro %}

{# Regions INDEP writes instead of a state. #}
{% macro es_region(col) -%}
    {{ texto_clave(col) }} in (
        'NORTE', 'NORESTE', 'NOROESTE', 'PACIFICO', 'OCCIDENTE', 'BAJIO',
        'CENTRO', 'CENTRO SUR', 'METROPOLITANA', 'GOLFO', 'SURESTE', 'PENINSULAR'
    )
{%- endmacro %}
