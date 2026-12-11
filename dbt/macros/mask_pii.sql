{% macro mask_pii(column_name, salt=none) %}
    {% set resolved_salt = salt if salt is not none else env_var('PII_SALT', 'dev_default_salt') %}
    {{ return(adapter.dispatch('mask_pii', project_name)(column_name, resolved_salt)) }}
{% endmacro %}

{% macro duckdb__mask_pii(column_name, salt) %}
    case
        when nullif(trim(cast({{ column_name }} as varchar)), '') is null
            then cast(null as varchar)
        else sha256(
            concat(
                lower(trim(cast({{ column_name }} as varchar))),
                '{{ salt }}'
            )
        )
    end
{% endmacro %}

{% macro default__mask_pii(column_name, salt) %}
    case
        when nullif(trim(cast({{ column_name }} as varchar)), '') is null
            then cast(null as varchar)
        else sha256(
            concat(
                lower(trim(cast({{ column_name }} as varchar))),
                '{{ salt }}'
            )
        )
    end
{% endmacro %}