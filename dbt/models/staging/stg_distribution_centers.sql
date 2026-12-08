with source as (
    select *
    from {{ source('raw', 'distribution_centers') }}
),

renamed as (
    select
        id as distribution_center_id,
        nullif(trim(name), '') as distribution_center_name,
        latitude,
        longitude
    from source
)

select * from renamed
