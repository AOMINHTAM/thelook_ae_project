with stg_orders_metrics as (

    select count(*) as stg_order_count
    from {{ ref('stg_orders') }}

),

stg_items_metrics as (

    select coalesce(sum(cast(sale_price as decimal(14, 2))), 0) as stg_total_revenue
    from {{ ref('stg_order_items') }}

),

fct_metrics as (

    select
        count(*) as fct_order_count,
        coalesce(
            sum(cast(total_order_revenue as decimal(14, 2))),
            0
        ) as fct_total_revenue
    from {{ ref('fct_order_fulfillment') }}

)

select
    o.stg_order_count,
    f.fct_order_count,
    i.stg_total_revenue,
    f.fct_total_revenue
from stg_orders_metrics as o
cross join stg_items_metrics as i
cross join fct_metrics as f
where
    o.stg_order_count != f.fct_order_count
    or abs(i.stg_total_revenue - f.fct_total_revenue) > 0.01
