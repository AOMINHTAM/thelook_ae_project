with stg_metrics as (

    select
        count(*) as stg_row_count,
        coalesce(sum(cast(sale_price as decimal(14, 2))), 0) as stg_total_revenue
    from {{ ref('stg_order_items') }}

),

fct_metrics as (

    select
        count(*) as fct_row_count,
        coalesce(sum(cast(sale_price as decimal(14, 2))), 0) as fct_total_revenue
    from {{ ref('fct_order_items') }}

)

select
    s.stg_row_count,
    f.fct_row_count,
    s.stg_total_revenue,
    f.fct_total_revenue
from stg_metrics as s
cross join fct_metrics as f
where
    s.stg_row_count != f.fct_row_count
    or abs(s.stg_total_revenue - f.fct_total_revenue) > 0.01
