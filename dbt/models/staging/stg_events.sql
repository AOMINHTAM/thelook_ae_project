with source as (

    select * from {{ source('landing', 'events') }}

),

renamed as (

    select
        cast(id as bigint) as event_id,
        cast(user_id as bigint) as user_id,
        cast(sequence_number as integer) as sequence_number,
        nullif(trim(cast(session_id as varchar)), '') as session_id,
        nullif(trim(cast(event_type as varchar)), '') as event_type,
        nullif(trim(cast(browser as varchar)), '') as browser,
        nullif(trim(cast(traffic_source as varchar)), '') as traffic_source,
        nullif(trim(cast(uri as varchar)), '') as uri,
        nullif(trim(cast(city as varchar)), '') as city,
        nullif(trim(cast(state as varchar)), '') as state,
        nullif(trim(cast(postal_code as varchar)), '') as postal_code,
        timezone('UTC', created_at) as created_at_utc,
        cast(_batch_date as date) as _batch_date,
        _loaded_at,
        _updated_at_utc
    from source

)

select * from renamed
