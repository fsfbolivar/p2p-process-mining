select *
from (
    select
        (select count(*) from {{ ref('stg_bpi__events') }}) as stg_events,
        (select count(*) from {{ ref('activity_table') }})  as activity_events
)
where stg_events <> activity_events
