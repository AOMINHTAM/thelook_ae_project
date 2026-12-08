with inventory_monthly as (

    select
        inventory_month_sk,
        month_end_date,
        product_id,
        units_received_in_month,
        units_sold_in_month,
        on_hand_qty,
        on_hand_cost_value
    from {{ ref('int_inventory_monthly') }}

),

dim_products as (

    select
        product_sk,
        product_id
    from {{ ref('dim_products') }}

),

final as (

    select
        -- Primary Key
        im.inventory_month_sk,

        -- Foreign Keys (Zero NULL FK)
        coalesce(
            cast(strftime(im.month_end_date, '%Y%m%d') as integer),
            -1
        ) as month_end_date_key,
        coalesce(p.product_sk, '-1') as product_sk,

        -- Additive Flow Measures
        im.units_received_in_month,
        im.units_sold_in_month,

        -- Semi-Additive Balance Measures (DO NOT SUM across months)
        im.on_hand_qty,
        im.on_hand_cost_value

    from inventory_monthly as im
    left join dim_products as p
        on im.product_id = p.product_id

)

select * from final
