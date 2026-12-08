with source as (

    select * from {{ source('raw', 'inventory_items') }}

),

renamed as (

    select
        cast(id as bigint) as inventory_item_id,
        cast(product_id as integer) as product_id,
        cast(cost as decimal(10, 2)) as unit_cost,
        timezone('UTC', created_at) as created_at_utc,
        timezone('UTC', sold_at) as sold_at_utc
    from source

)

select * from renamed
