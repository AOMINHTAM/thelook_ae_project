with order_items_enriched as (

    select
        order_id,
        sale_price,
        product_cost,
        gross_margin
    from {{ ref('int_order_items_enriched') }}

),

orders_aggregated as (

    select
        order_id,
        count(*) as item_count,
        cast(sum(sale_price) as decimal(12, 2)) as total_order_revenue,
        cast(sum(product_cost) as decimal(12, 2)) as total_order_cost,
        cast(sum(gross_margin) as decimal(12, 2)) as total_order_margin
    from order_items_enriched
    group by order_id

)

select * from orders_aggregated
