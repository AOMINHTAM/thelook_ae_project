with date_spine as (

    select
        cast(
            unnest(
                generate_series(
                    date '2019-01-01',
                    date '2026-12-31',
                    interval 1 day
                )
            ) as date
        ) as full_date

),

calendar_dates as (

    select
        cast(strftime(full_date, '%Y%m%d') as integer) as date_key,
        full_date,
        cast(extract(year from full_date) as integer) as calendar_year,
        cast(extract(quarter from full_date) as integer) as calendar_quarter,
        cast(extract(month from full_date) as integer) as calendar_month,
        strftime(full_date, '%B') as month_name,
        -- isodow: 1 = Monday ... 7 = Sunday
        cast(extract(isodow from full_date) as integer) as day_of_week,
        strftime(full_date, '%A') as day_name,
        extract(isodow from full_date) in (6, 7) as is_weekend
    from date_spine

),

unknown_date as (

    select
        -1 as date_key,
        cast(null as date) as full_date,
        cast(null as integer) as calendar_year,
        cast(null as integer) as calendar_quarter,
        cast(null as integer) as calendar_month,
        'Unknown' as month_name,
        cast(null as integer) as day_of_week,
        'Unknown' as day_name,
        false as is_weekend

),

final as (

    select * from calendar_dates
    union all
    select * from unknown_date

)

select * from final
