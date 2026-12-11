{% snapshot users_snapshot %}

{{
    config(
        target_schema='snapshots',
        unique_key='user_id',
        strategy='timestamp',
        updated_at='_updated_at_utc'
    )
}}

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
    _updated_at_utc
from {{ ref('stg_users') }}
where _batch_date = cast('{{ var("run_date") }}' as date)

{% endsnapshot %}