with source as (
    select *
    from {{ source('raw', 'products') }}
),

renamed as (
    select
        id as product_id,
        distribution_center_id,
        nullif(trim(sku), '') as sku,
        nullif(trim(name), '') as product_name,
        nullif(trim(brand), '') as brand,
        nullif(trim(category), '') as category,
        nullif(trim(department), '') as department,
        cast(cost as double) as product_cost,
        cast(retail_price as double) as retail_price
    from source
)

select * from renamed
