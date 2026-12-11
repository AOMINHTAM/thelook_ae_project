with orders as (

    select
        order_id,
        user_id,
        status as order_status,
        num_of_item,
        created_at_utc,
        shipped_at_utc,
        delivered_at_utc,
        returned_at_utc
    from {{ ref('stg_orders') }}

),

orders_agg as (

    select
        order_id,
        item_count,
        total_order_revenue,
        total_order_cost,
        total_order_margin
    from {{ ref('int_orders_agg') }}

),

dim_users as (

    select
        user_sk,
        user_id
    from {{ ref('dim_users') }}

),

final as (

    select
        -- Primary Key
        o.order_id,

        -- Foreign Keys (User + 4 Role-Playing Date Keys)
        case
            when o.user_id is null then '-1'
            else coalesce(u.user_sk, '-2')
        end as user_sk,
        coalesce(
            cast(strftime(o.created_at_utc, '%Y%m%d') as integer),
            -1
        ) as order_date_key,
        coalesce(
            cast(strftime(o.shipped_at_utc, '%Y%m%d') as integer),
            -1
        ) as ship_date_key,
        coalesce(
            cast(strftime(o.delivered_at_utc, '%Y%m%d') as integer),
            -1
        ) as delivered_date_key,
        coalesce(
            cast(strftime(o.returned_at_utc, '%Y%m%d') as integer),
            -1
        ) as returned_date_key,

        -- Order Attributes
        o.order_status,
        o.num_of_item,
        coalesce(agg.item_count, 0) as item_count,

        -- Order Financial Measures
        coalesce(
            agg.total_order_revenue,
            cast(0 as decimal(12, 2))
        ) as total_order_revenue,
        coalesce(
            agg.total_order_cost,
            cast(0 as decimal(12, 2))
        ) as total_order_cost,
        coalesce(
            agg.total_order_margin,
            cast(0 as decimal(12, 2))
        ) as total_order_margin,

        -- Fulfillment Lead Time Metrics (hours)
        case
            when
                o.created_at_utc is not null
                and o.shipped_at_utc is not null
                then round(
                    cast(
                        date_diff('minute', o.created_at_utc, o.shipped_at_utc)
                        as double
                    ) / 60.0,
                    2
                )
        end as hours_to_ship,
        case
            when
                o.shipped_at_utc is not null
                and o.delivered_at_utc is not null
                then round(
                    cast(
                        date_diff('minute', o.shipped_at_utc, o.delivered_at_utc)
                        as double
                    ) / 60.0,
                    2
                )
        end as hours_to_deliver,
        case
            when
                o.delivered_at_utc is not null
                and o.returned_at_utc is not null
                then round(
                    cast(
                        date_diff(
                            'minute', o.delivered_at_utc, o.returned_at_utc
                        ) as double
                    ) / 60.0,
                    2
                )
        end as hours_to_return,

        -- Data Quality Anomaly Flag (covers all 3 chronological steps)
        (
            coalesce(o.shipped_at_utc < o.created_at_utc, false)
            or coalesce(o.delivered_at_utc < o.shipped_at_utc, false)
            or coalesce(o.returned_at_utc < o.delivered_at_utc, false)
        ) as has_timestamp_anomaly,

        -- Raw UTC Timestamps
        o.created_at_utc,
        o.shipped_at_utc,
        o.delivered_at_utc,
        o.returned_at_utc

    from orders as o
    left join orders_agg as agg
        on o.order_id = agg.order_id
    left join dim_users as u
        on o.user_id = u.user_id

)

select * from final
