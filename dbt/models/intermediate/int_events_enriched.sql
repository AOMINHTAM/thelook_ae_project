with events as (

    select
        event_id,
        user_id,
        session_id,
        sequence_number,
        coalesce(event_type, 'Unknown') as event_type,
        coalesce(browser, 'Unknown') as browser,
        coalesce(traffic_source, 'Unknown') as traffic_source,
        uri,
        created_at_utc,
        _batch_date
    from {{ ref('stg_events') }}

),

parsed_events as (

    select
        event_id,
        user_id,
        session_id,
        sequence_number,
        event_type,
        browser,
        traffic_source,
        case
            when event_type = 'product'
                then try_cast(
                    nullif(regexp_extract(uri, '/product/([0-9]+)', 1), '')
                    as integer
                )
        end as parsed_product_id,
        created_at_utc,
        _batch_date
    from events

),

products as (

    select product_id
    from {{ ref('stg_products') }}

),

final as (

    select
        e.event_id,
        e.user_id,
        p.product_id,
        e.session_id,
        e.sequence_number,
        e.event_type,
        e.browser,
        e.traffic_source,
        e.created_at_utc,
        e._batch_date
    from parsed_events as e
    left join products as p
        on e.parsed_product_id = p.product_id

)

select * from final
