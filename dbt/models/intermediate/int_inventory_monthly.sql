with inventory_items as (

    select
        inventory_item_id,
        product_id,
        unit_cost,
        created_at_utc,
        sold_at_utc
    from {{ ref('stg_inventory_items') }}

),

date_bounds as (

    select
        cast(
            date_trunc(
                'month',
                least(
                    min(created_at_utc),
                    coalesce(min(sold_at_utc), min(created_at_utc))
                )
            ) as date
        ) as min_month,
        cast(
            date_trunc(
                'month',
                greatest(
                    max(created_at_utc),
                    coalesce(max(sold_at_utc), max(created_at_utc))
                )
            ) as date
        ) as max_month
    from inventory_items

),

month_spine_raw as (

    select
        cast(
            unnest(
                generate_series(min_month, max_month, interval 1 month)
            ) as date
        ) as month_start_date
    from date_bounds

),

month_spine as (

    select
        month_start_date,
        last_day(month_start_date) as month_end_date
    from month_spine_raw

),

product_first_month as (

    select
        product_id,
        cast(
            date_trunc(
                'month',
                least(
                    min(created_at_utc),
                    coalesce(min(sold_at_utc), min(created_at_utc))
                )
            ) as date
        ) as first_active_month
    from inventory_items
    group by product_id

),

product_months as (

    select
        p.product_id,
        m.month_start_date,
        m.month_end_date
    from product_first_month as p
    inner join month_spine as m
        on p.first_active_month <= m.month_start_date

),

received_monthly as (

    select
        product_id,
        cast(date_trunc('month', created_at_utc) as date) as month_start_date,
        count(*) as units_received_in_month,
        cast(sum(unit_cost) as decimal(14, 2)) as received_cost_in_month
    from inventory_items
    group by product_id, cast(date_trunc('month', created_at_utc) as date)

),

sold_monthly as (

    select
        product_id,
        cast(date_trunc('month', sold_at_utc) as date) as month_start_date,
        count(*) as units_sold_in_month,
        cast(sum(unit_cost) as decimal(14, 2)) as sold_cost_in_month
    from inventory_items
    where sold_at_utc is not null
    group by product_id, cast(date_trunc('month', sold_at_utc) as date)

),

monthly_flows as (

    select
        pm.product_id,
        pm.month_start_date,
        pm.month_end_date,
        coalesce(r.units_received_in_month, 0) as units_received_in_month,
        coalesce(s.units_sold_in_month, 0) as units_sold_in_month,
        coalesce(
            r.received_cost_in_month,
            cast(0 as decimal(14, 2))
        ) as received_cost_in_month,
        coalesce(
            s.sold_cost_in_month,
            cast(0 as decimal(14, 2))
        ) as sold_cost_in_month
    from product_months as pm
    left join received_monthly as r
        on
            pm.product_id = r.product_id
            and pm.month_start_date = r.month_start_date
    left join sold_monthly as s
        on
            pm.product_id = s.product_id
            and pm.month_start_date = s.month_start_date

),

final as (

    select
        md5(
            concat_ws(
                '|',
                cast(month_end_date as varchar),
                cast(product_id as varchar)
            )
        ) as inventory_month_sk,
        month_end_date,
        product_id,
        units_received_in_month,
        units_sold_in_month,
        sum(units_received_in_month - units_sold_in_month) over (
            partition by product_id
            order by month_end_date
            rows between unbounded preceding and current row
        ) as on_hand_qty,
        cast(
            sum(received_cost_in_month - sold_cost_in_month) over (
                partition by product_id
                order by month_end_date
                rows between unbounded preceding and current row
            ) as decimal(14, 2)
        ) as on_hand_cost_value
    from monthly_flows

)

select * from final
