{% test scd2_no_overlapping_intervals(
    model,
    entity_key,
    valid_from_col='dbt_valid_from',
    valid_to_col='dbt_valid_to'
) %}

with ordered_versions as (

    select
        {{ entity_key }} as entity_key,
        {{ valid_from_col }} as valid_from,
        {{ valid_to_col }} as valid_to,
        lead({{ valid_from_col }}) over (
            partition by {{ entity_key }}
            order by {{ valid_from_col }} asc
        ) as next_valid_from
    from {{ model }}

)

select
    entity_key,
    valid_from,
    valid_to,
    next_valid_from
from ordered_versions
where
    (valid_to is not null and valid_to < valid_from)
    or (
        next_valid_from is not null
        and (
            valid_to is null
            or valid_to > next_valid_from
            or next_valid_from = valid_from
        )
    )

{% endtest %}