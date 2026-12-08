with stg_metrics as (

    select
        count(*) as stg_total_received,
        count(*) filter (where sold_at_utc is not null) as stg_total_sold
    from {{ ref('stg_inventory_items') }}

),

fct_flow_metrics as (

    select
        sum(units_received_in_month) as fct_total_received,
        sum(units_sold_in_month) as fct_total_sold,
        max(month_end_date_key) as max_month_end_date_key
    from {{ ref('fct_inventory_monthly') }}

),

fct_ending_balance as (

    select sum(f.on_hand_qty) as fct_ending_on_hand_qty
    from {{ ref('fct_inventory_monthly') }} as f
    inner join fct_flow_metrics as m
        on f.month_end_date_key = m.max_month_end_date_key

)

select
    s.stg_total_received,
    fm.fct_total_received,
    s.stg_total_sold,
    fm.fct_total_sold,
    s.stg_total_received - s.stg_total_sold as expected_ending_on_hand,
    eb.fct_ending_on_hand_qty
from stg_metrics as s
cross join fct_flow_metrics as fm
cross join fct_ending_balance as eb
where
    s.stg_total_received != fm.fct_total_received
    or s.stg_total_sold != fm.fct_total_sold
    or (s.stg_total_received - s.stg_total_sold) != eb.fct_ending_on_hand_qty
