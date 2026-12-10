with stg_metrics as (

    select count(*) as stg_event_count
    from {{ ref('stg_events') }}

),

fct_metrics as (

    select
        count(*) as fct_row_count,
        count(distinct event_id) as fct_distinct_event_count,
        sum(event_count) as fct_event_count
    from {{ ref('fct_web_events') }}

)

select
    s.stg_event_count,
    f.fct_row_count,
    f.fct_distinct_event_count,
    f.fct_event_count
from stg_metrics as s
cross join fct_metrics as f
where
    s.stg_event_count != f.fct_row_count
    or s.stg_event_count != f.fct_event_count
    or f.fct_row_count != f.fct_distinct_event_count
