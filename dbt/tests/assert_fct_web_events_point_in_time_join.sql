with registered_events as (

    select
        event_id,
        user_sk,
        cast(created_at_utc as timestamptz) as event_ts_utc
    from {{ ref('fct_web_events') }}
    where user_sk not in ('-1', '-2')

),

user_history as (

    select
        user_history_sk,
        user_sk,
        dbt_valid_from,
        dbt_valid_to
    from {{ ref('dim_users_history') }}
    where user_sk not in ('-1', '-2')

),

as_of_joined as (

    select
        e.event_id,
        count(h.user_history_sk) as matched_versions
    from registered_events as e
    left join user_history as h
        on
            e.user_sk = h.user_sk
            and e.event_ts_utc >= h.dbt_valid_from
            and (
                e.event_ts_utc < h.dbt_valid_to
                or h.dbt_valid_to is null
            )
    group by e.event_id

)

-- Đảm bảo phép Point-in-Time (AS OF) join tuyệt đối không gây fan-out
select
    event_id,
    matched_versions
from as_of_joined
where matched_versions > 1
