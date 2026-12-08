with users as (

    select
        user_id,
        age,
        gender,
        city,
        state,
        country,
        traffic_source,
        created_at_utc
    from {{ ref('stg_users') }}

),

transformed as (

    select
        md5(cast(user_id as varchar)) as user_sk,
        user_id,
        age,
        case
            when age is null then 'Unknown'
            when age < 18 then '<18'
            when age between 18 and 24 then '18-24'
            when age between 25 and 34 then '25-34'
            when age between 35 and 49 then '35-49'
            else '50+'
        end as age_group,
        coalesce(nullif(trim(gender), ''), 'Unknown') as gender,
        coalesce(nullif(trim(city), ''), 'Unknown') as city,
        coalesce(nullif(trim(state), ''), 'Unknown') as state,
        coalesce(nullif(trim(country), ''), 'Unknown') as country,
        coalesce(nullif(trim(traffic_source), ''), 'Unknown') as traffic_source,
        created_at_utc
    from users

),

unknown_user as (

    select
        '-1' as user_sk,
        -1 as user_id,
        cast(null as integer) as age,
        'Unknown' as age_group,
        'Unknown' as gender,
        'Unknown' as city,
        'Unknown' as state,
        'Unknown' as country,
        'Unknown' as traffic_source,
        cast(null as timestamp) as created_at_utc

),

final as (

    select * from transformed
    union all
    select * from unknown_user

)

select * from final
