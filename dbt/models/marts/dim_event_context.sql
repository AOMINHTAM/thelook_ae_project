with distinct_contexts as (

    select distinct
        coalesce(event_type, 'Unknown') as event_type,
        coalesce(browser, 'Unknown') as browser,
        coalesce(traffic_source, 'Unknown') as traffic_source
    from {{ ref('stg_events') }}

),

transformed as (

    select
        md5(
            concat_ws('|', event_type, browser, traffic_source)
        ) as event_context_sk,
        event_type,
        browser,
        traffic_source
    from distinct_contexts
    where
        not (
            event_type = 'Unknown'
            and browser = 'Unknown'
            and traffic_source = 'Unknown'
        )

),

unknown_context as (

    select
        '-1' as event_context_sk,
        'Unknown' as event_type,
        'Unknown' as browser,
        'Unknown' as traffic_source

),

final as (

    select * from transformed
    union all
    select * from unknown_context

)

select * from final
