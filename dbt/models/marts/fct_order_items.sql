with order_items_enriched as (

    select
        order_item_id,
        order_id,
        user_id,
        product_id,
        order_item_status,
        sale_price,
        product_cost,
        gross_margin,
        is_completed,
        is_returned,
        is_cancelled,
        order_created_at_utc,
        item_created_at_utc
    from {{ ref('int_order_items_enriched') }}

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

final as (

    select
        -- Primary & Degenerate Keys
        oi.order_item_id,
        oi.order_id,

        -- Foreign Keys (Zero NULL FK via sentinel '-1' / -1)
        case
            when oi.user_id is null then '-1'
            else coalesce(u.user_sk, '-2')
        end as user_sk,
        coalesce(p.product_sk, '-1') as product_sk,
        coalesce(
            cast(strftime(oi.order_created_at_utc, '%Y%m%d') as integer),
            -1
        ) as order_date_key,

        -- Attributes & Flags
        oi.order_item_status,
        oi.is_completed,
        oi.is_returned,
        oi.is_cancelled,

        -- Measures
        oi.sale_price,
        oi.product_cost,
        oi.gross_margin,
        cast(
            case
                when not oi.is_cancelled and not oi.is_returned
                    then oi.sale_price
                else 0
            end as decimal(10, 2)
        ) as net_revenue,
        cast(
            case
                when oi.is_completed then oi.sale_price
                else 0
            end as decimal(10, 2)
        ) as realized_revenue,

        -- Timestamps
        oi.order_created_at_utc,
        oi.item_created_at_utc

    from order_items_enriched as oi
    left join dim_users as u
        on oi.user_id = u.user_id
    left join dim_products as p
        on oi.product_id = p.product_id

)

select * from final
