with source as (
    select *
    from {{ source('raw', 'order_items') }}
),

renamed as (
    select
        id as order_item_id,
        order_id,
        user_id,
        product_id,
        inventory_item_id,
        nullif(trim(status), '') as status,
        cast(sale_price as double) as sale_price,
        timezone('UTC', created_at) as created_at_utc,
        timezone('UTC', shipped_at) as shipped_at_utc,
        timezone('UTC', delivered_at) as delivered_at_utc,
        timezone('UTC', returned_at) as returned_at_utc
    from source
)

select * from renamed
