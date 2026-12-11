with source as (

    select * from {{ source('landing', 'users') }}

),

renamed as (

    select
        cast(id as bigint) as user_id,
        {{ mask_pii('first_name') }} as first_name_hashed,
        {{ mask_pii('last_name') }} as last_name_hashed,
        {{ mask_pii('email') }} as email_hashed,
        {{ mask_pii('street_address') }} as street_address_hashed,
        cast(age as integer) as age,
        nullif(trim(cast(gender as varchar)), '') as gender,
        nullif(trim(cast(city as varchar)), '') as city,
        nullif(trim(cast(state as varchar)), '') as state,
        nullif(trim(cast(postal_code as varchar)), '') as postal_code,
        nullif(trim(cast(country as varchar)), '') as country,
        nullif(trim(cast(traffic_source as varchar)), '') as traffic_source,
        timezone('UTC', created_at) as created_at_utc,
        cast(_batch_date as date) as _batch_date,
        _loaded_at,
        _updated_at_utc
    from source

)

select * from renamed
