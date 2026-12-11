{{
    config(
        materialized='incremental',
        incremental_strategy='delete+insert',
        unique_key='event_id',
        on_schema_change='append_new_columns'
    )
}}

with events_enriched as (

    select
        event_id,
        user_id,
        product_id,
        session_id,
        sequence_number,
        event_type,
        browser,
        traffic_source,
        created_at_utc,
        _batch_date
    from {{ ref('int_events_enriched') }}
    {% if is_incremental() %}
        where _batch_date = cast('{{ var("run_date") }}' as date)
    {% endif %}

),

dim_users as (

    select
        user_sk,
        user_id
    from {{ ref('dim_users') }}

),

dim_products as (

    select
        product_sk,
        product_id
    from {{ ref('dim_products') }}

),

dim_event_context as (

    select
        event_context_sk,
        event_type,
        browser,
        traffic_source
    from {{ ref('dim_event_context') }}

),

final as (

    select
        -- Primary Key
        e.event_id,

        -- Foreign Keys (Zero NULL FK)
        coalesce(
            cast(strftime(e.created_at_utc, '%Y%m%d') as integer),
            -1
        ) as event_date_key,
        case
            when e.user_id is null then '-1'
            else coalesce(u.user_sk, '-2')
        end as user_sk,
        coalesce(p.product_sk, '-1') as product_sk,
        coalesce(ec.event_context_sk, '-1') as event_context_sk,

        -- Degenerate Dimensions
        e.session_id,
        e.sequence_number,

        -- Factless Fact Measure
        1 as event_count,

        -- Timestamps & Batch Audit
        e.created_at_utc,
        e._batch_date

    from events_enriched as e
    left join dim_users as u
        on e.user_id = u.user_id
    left join dim_products as p
        on e.product_id = p.product_id
    left join dim_event_context as ec
        on
            e.event_type = ec.event_type
            and e.browser = ec.browser
            and e.traffic_source = ec.traffic_source

)

select * from final
