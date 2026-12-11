with snapshot_versions as (

    select
        md5(cast(dbt_scd_id as varchar)) as user_history_sk,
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
        coalesce(nullif(trim(city), ''), 'Unknown') as city,
        coalesce(nullif(trim(state), ''), 'Unknown') as state,
        coalesce(nullif(trim(postal_code), ''), 'Unknown') as postal_code,
        coalesce(nullif(trim(country), ''), 'Unknown') as country,
        coalesce(nullif(trim(traffic_source), ''), 'Unknown') as traffic_source,
        created_at_utc,
        cast(dbt_valid_from as timestamptz) as dbt_valid_from,
        cast(dbt_valid_to as timestamptz) as dbt_valid_to,
        coalesce(dbt_valid_to is null, false) as is_current
    from {{ ref('users_snapshot') }}

),

sentinels as (

    select
        '-1' as user_history_sk,
        '-1' as user_sk,
        cast(-1 as bigint) as user_id,
        cast(null as varchar) as first_name_hashed,
        cast(null as varchar) as last_name_hashed,
        cast(null as varchar) as email_hashed,
        cast(null as varchar) as street_address_hashed,
        cast(null as integer) as age,
        'Unknown' as age_group,
        'Unknown' as gender,
        'Unknown' as city,
        'Unknown' as state,
        'Unknown' as postal_code,
        'Unknown' as country,
        'Unknown' as traffic_source,
        cast(null as timestamp) as created_at_utc,
        cast('1900-01-01 00:00:00+00' as timestamptz) as dbt_valid_from,
        cast(null as timestamptz) as dbt_valid_to,
        true as is_current

    union all

    select
        '-2' as user_history_sk,
        '-2' as user_sk,
        cast(-2 as bigint) as user_id,
        cast(null as varchar) as first_name_hashed,
        cast(null as varchar) as last_name_hashed,
        cast(null as varchar) as email_hashed,
        cast(null as varchar) as street_address_hashed,
        cast(null as integer) as age,
        'Unknown' as age_group,
        'Unknown' as gender,
        'Unknown' as city,
        'Unknown' as state,
        'Unknown' as postal_code,
        'Unknown' as country,
        'Unknown' as traffic_source,
        cast(null as timestamp) as created_at_utc,
        cast('1900-01-01 00:00:00+00' as timestamptz) as dbt_valid_from,
        cast(null as timestamptz) as dbt_valid_to,
        true as is_current

),

final as (

    select * from snapshot_versions
    union all
    select * from sentinels

)

select * from final
