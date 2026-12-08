with order_items as (

    select
        order_item_id,
        order_id,
        user_id,
        product_id,
        status,
        sale_price,
        created_at_utc,
        shipped_at_utc,
        delivered_at_utc,
        returned_at_utc
    from {{ ref('stg_order_items') }}

),

products as (

    select
        product_id,
        product_cost
    from {{ ref('stg_products') }}

),

orders as (

    select
        order_id,
        created_at_utc as order_created_at_utc
    from {{ ref('stg_orders') }}

),

enriched as (

    select
        -- Keys
        oi.order_item_id,
        oi.order_id,
        oi.user_id,
        oi.product_id,

        -- Attributes & Timestamps
        oi.status as order_item_status,
        o.order_created_at_utc,
        oi.created_at_utc as item_created_at_utc,
        oi.shipped_at_utc,
        oi.delivered_at_utc,
        oi.returned_at_utc,

        -- Measures (unified DECIMAL(10, 2) to prevent DOUBLE rounding drift)
        cast(oi.sale_price as decimal(10, 2)) as sale_price,
        cast(p.product_cost as decimal(10, 2)) as product_cost,

        -- Derived Metrics & Flags
        (
            cast(oi.sale_price as decimal(10, 2))
            - cast(p.product_cost as decimal(10, 2))
        ) as gross_margin,
        coalesce(lower(trim(oi.status)) = 'complete', false) as is_completed,
        coalesce(lower(trim(oi.status)) = 'returned', false) as is_returned,
        coalesce(lower(trim(oi.status)) = 'cancelled', false) as is_cancelled

    from order_items as oi
    left join products as p
        on oi.product_id = p.product_id
    left join orders as o
        on oi.order_id = o.order_id

)

select * from enriched
