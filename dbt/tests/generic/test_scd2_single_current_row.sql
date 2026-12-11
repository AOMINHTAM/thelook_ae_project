{% test scd2_single_current_row(
    model,
    entity_key,
    is_current_col='is_current'
) %}

select
    {{ entity_key }} as entity_key,
    sum(case when {{ is_current_col }} then 1 else 0 end) as current_row_count
from {{ model }}
group by 1
having sum(case when {{ is_current_col }} then 1 else 0 end) != 1

{% endtest %}