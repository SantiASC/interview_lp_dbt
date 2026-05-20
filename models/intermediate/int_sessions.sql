with events as (

select
    *
from {{ ref('src_events') }}


),

session_source as (

select
    session_id,
    min_by(value, event_timestamp) as session_source,
from events
where key_name = 'source'
    and value is not null
group by all

),

page_views as (

    select
        session_id,
        event_timestamp,
        value as page
    from events
    where event_name = 'view_page'
        and key_name = 'path' 
        and value is not null

),

session_metrics as (

    select
        session_id,
        min(event_timestamp) as session_start_at,
        max(event_timestamp) as session_end_at,
        count(distinct event_id) as event_count
    from events
    group by all

),

session_pages as (

    select
        session_id,
        min_by(page, event_timestamp) as entry_page,
        max_by(page, event_timestamp) as exit_page
    from page_views
    group by 1

), session_user as (
    select
        session_id,
        min_by(user_id, event_timestamp) as session_user_id,
        min_by(anon_id, event_timestamp) as session_anon_id
    from events
    group by all
)

select
    sm.session_id,
    case 
        when su.session_user_id is not null
             then su.session_user_id 
        when i.user_id is not null
             then i.user_id
        else 
            su.session_anon_id
        end as blended_user_id,
    ss.session_source,
    sm.session_start_at,
    sm.session_end_at,
    datediff('second', sm.session_start_at, sm.session_end_at) as session_duration_secs,
    sm.event_count,
    sp.entry_page,
    sp.exit_page,
    sm.event_count = 1 as is_bounce
from session_metrics as sm
left join session_pages as sp
    on sm.session_id = sp.session_id
left join session_source as ss
    on ss.session_id = sm.session_id
left join session_user as su
    on su.session_id = sm.session_id
{# in case session does not have session user id but anon id has been mapped from prior sessions #}
left join {{ ref('int_identity') }} as i
    on i.anon_id = su.session_anon_id