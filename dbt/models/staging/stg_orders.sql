with source as (
    select *
    from {{ source('raw', 'orders') }}
),

renamed as (
    select
        order_id,
        user_id,
        nullif(trim(status), '') as status,
        nullif(trim(gender), '') as gender,
        num_of_item,
        timezone('UTC', created_at) as created_at_utc,
        cast(shipped_at as timestamp) as shipped_at_utc,
        cast(delivered_at as timestamp) as delivered_at_utc,
        cast(returned_at as timestamp) as returned_at_utc
    from source
)

select * from renamed
