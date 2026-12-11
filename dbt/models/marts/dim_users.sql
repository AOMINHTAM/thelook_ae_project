with snapshot_with_previous as (

    select
        user_id,
        first_name_hashed,
        last_name_hashed,
        email_hashed,
        street_address_hashed,
        age,
        gender,
        city,
        state,
        postal_code,
        country,
        traffic_source,
        created_at_utc,
        dbt_valid_from,
        dbt_valid_to,
        lag(country) over (
            partition by user_id
            order by dbt_valid_from
        ) as previous_country_raw,
        lag(city) over (
            partition by user_id
            order by dbt_valid_from
        ) as previous_city_raw
    from {{ ref('users_snapshot') }}

),

current_users as (

    select
        md5(cast(user_id as varchar)) as user_sk,
        user_id,
        first_name_hashed,
        last_name_hashed,
        email_hashed,
        street_address_hashed,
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
        coalesce(nullif(trim(city), ''), 'Unknown') as current_city,
        nullif(trim(previous_city_raw), '') as previous_city,
        coalesce(nullif(trim(state), ''), 'Unknown') as state,
        coalesce(nullif(trim(postal_code), ''), 'Unknown') as postal_code,
        coalesce(nullif(trim(country), ''), 'Unknown') as current_country,
        nullif(trim(previous_country_raw), '') as previous_country,
        coalesce(nullif(trim(traffic_source), ''), 'Unknown') as traffic_source,
        created_at_utc,
        false as is_inferred,
        'Registered' as user_record_type
    from snapshot_with_previous
    where dbt_valid_to is null

),

inferred_users as (

    select distinct
        md5(cast(e.user_id as varchar)) as user_sk,
        e.user_id,
        cast(null as varchar) as first_name_hashed,
        cast(null as varchar) as last_name_hashed,
        cast(null as varchar) as email_hashed,
        cast(null as varchar) as street_address_hashed,
        cast(null as integer) as age,
        'Unknown' as age_group,
        'Unknown' as gender,
        'Unknown' as current_city,
        cast(null as varchar) as previous_city,
        'Unknown' as state,
        'Unknown' as postal_code,
        'Unknown' as current_country,
        cast(null as varchar) as previous_country,
        'Unknown' as traffic_source,
        cast(null as timestamp) as created_at_utc,
        true as is_inferred,
        'Inferred' as user_record_type
    from {{ ref('stg_events') }} as e
    where
        e.user_id is not null
        and e._batch_date <= cast('{{ var("run_date") }}' as date)
        and not exists (
            select 1
            from current_users as u
            where u.user_id = e.user_id
        )

),

sentinels as (

    select
        '-1' as user_sk,
        cast(-1 as bigint) as user_id,
        cast(null as varchar) as first_name_hashed,
        cast(null as varchar) as last_name_hashed,
        cast(null as varchar) as email_hashed,
        cast(null as varchar) as street_address_hashed,
        cast(null as integer) as age,
        'Unknown' as age_group,
        'Unknown' as gender,
        'Unknown' as current_city,
        cast(null as varchar) as previous_city,
        'Unknown' as state,
        'Unknown' as postal_code,
        'Unknown' as current_country,
        cast(null as varchar) as previous_country,
        'Unknown' as traffic_source,
        cast(null as timestamp) as created_at_utc,
        false as is_inferred,
        'Guest / Anonymous' as user_record_type

    union all

    select
        '-2' as user_sk,
        cast(-2 as bigint) as user_id,
        cast(null as varchar) as first_name_hashed,
        cast(null as varchar) as last_name_hashed,
        cast(null as varchar) as email_hashed,
        cast(null as varchar) as street_address_hashed,
        cast(null as integer) as age,
        'Unknown' as age_group,
        'Unknown' as gender,
        'Unknown' as current_city,
        cast(null as varchar) as previous_city,
        'Unknown' as state,
        'Unknown' as postal_code,
        'Unknown' as current_country,
        cast(null as varchar) as previous_country,
        'Unknown' as traffic_source,
        cast(null as timestamp) as created_at_utc,
        false as is_inferred,
        'Unknown / Missing Registered User' as user_record_type

),

final as (

    select * from current_users
    union all
    select * from inferred_users
    union all
    select * from sentinels

)

select * from final
