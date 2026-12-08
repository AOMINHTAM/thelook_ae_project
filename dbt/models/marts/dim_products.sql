with products as (

    select
        product_id,
        distribution_center_id,
        sku,
        product_name,
        brand,
        category,
        department,
        product_cost,
        retail_price
    from {{ ref('stg_products') }}

),

distribution_centers as (

    select
        distribution_center_id,
        distribution_center_name
    from {{ ref('stg_distribution_centers') }}

),

joined as (

    select
        md5(cast(p.product_id as varchar)) as product_sk,
        p.product_id,
        coalesce(nullif(trim(p.sku), ''), 'Unknown') as sku,
        coalesce(nullif(trim(p.product_name), ''), 'Unknown') as product_name,
        coalesce(nullif(trim(p.brand), ''), 'Unknown') as brand,
        coalesce(nullif(trim(p.category), ''), 'Unknown') as category,
        coalesce(nullif(trim(p.department), ''), 'Unknown') as department,
        coalesce(p.distribution_center_id, -1) as distribution_center_id,
        coalesce(
            nullif(trim(dc.distribution_center_name), ''),
            'Unknown'
        ) as distribution_center_name,
        p.product_cost,
        p.retail_price
    from products as p
    left join distribution_centers as dc
        on p.distribution_center_id = dc.distribution_center_id

),

unknown_product as (

    select
        '-1' as product_sk,
        -1 as product_id,
        'Unknown' as sku,
        'Unknown' as product_name,
        'Unknown' as brand,
        'Unknown' as category,
        'Unknown' as department,
        -1 as distribution_center_id,
        'Unknown' as distribution_center_name,
        cast(null as decimal(10, 2)) as product_cost,
        cast(null as decimal(10, 2)) as retail_price

),

final as (

    select * from joined
    union all
    select * from unknown_product

)

select * from final
