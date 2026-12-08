with source as (
    select *
    from {{ source('raw', 'users') }}
),

renamed as (
    select
        id as user_id,
        nullif(trim(first_name), '') as first_name,
        nullif(trim(last_name), '') as last_name,
        nullif(trim(email), '') as email,
        age,
        nullif(trim(gender), '') as gender,
        nullif(trim(state), '') as state,
        nullif(trim(street_address), '') as street_address,
        nullif(trim(postal_code), '') as postal_code,
        nullif(trim(city), '') as city,
        nullif(trim(country), '') as country,
        latitude,
        longitude,
        nullif(trim(traffic_source), '') as traffic_source,
        timezone('UTC', created_at) as created_at_utc
    from source
)

select * from renamed
