{% set funnel_steps = var('funnel_steps') %}

with session_progress as (

select * 
from {{ ref('signup_session_progress') }}

),

{# todo: move this to macro or jinja #}
step_metrics as (

select
    1 as step_order,
    'view_page' as current_step,
    'signup_started' as next_step,
    count_if(reached_step_1) as sessions_at_step,
    count_if(reached_step_2) as sessions_advanced,
    avg(
        case
            when reached_step_2
                then datediff('second', view_page_at, signup_started_at)
        end
    ) as avg_secs_to_next_step,
    avg(
        case
            when reached_step_2
                then datediff('second', session_start_at, signup_started_at)
        end
    ) as avg_secs_from_funnel_start
from session_progress

union all

select
    2,
    'signup_started',
    'email_entered',
    count_if(reached_step_2),
    count_if(reached_step_3),
    avg(case when reached_step_3 then datediff('second', signup_started_at, email_entered_at) end),
    avg(case when reached_step_3 then datediff('second', session_start_at, email_entered_at) end)
from session_progress

union all

select
    3,
    'email_entered',
    'plan_selected',
    count_if(reached_step_3),
    count_if(reached_step_4),
    avg(case when reached_step_4 then datediff('second', email_entered_at, plan_selected_at) end),
    avg(case when reached_step_4 then datediff('second', session_start_at, plan_selected_at) end)
from session_progress

union all

select
    4,
    'plan_selected',
    'payment_entered',
    count_if(reached_step_4),
    count_if(reached_step_5),
    avg(case when reached_step_5 then datediff('second', plan_selected_at, payment_entered_at) end),
    avg(case when reached_step_5 then datediff('second', session_start_at, payment_entered_at) end)
from session_progress

union all

select
    5,
    'payment_entered',
    'signup_completed',
    count_if(reached_step_5),
    count_if(reached_step_6),
    avg(case when reached_step_6 then datediff('second', payment_entered_at, signup_completed_at) end),
    avg(case when reached_step_6 then datediff('second', session_start_at, signup_completed_at) end)
from session_progress

union all

select
    6,
    'signup_completed',
    'purchase',
    count_if(reached_step_6),
    count_if(reached_step_7),
    avg(case when reached_step_7 then datediff('second', signup_completed_at, purchase_at) end),
    avg(case when reached_step_7 then datediff('second', session_start_at, purchase_at) end)
from session_progress

),

funnel_summary as (

    select
        count_if(reached_step_1) as funnel_starters,
        count_if(reached_step_{{ funnel_steps | length }}) as funnel_completions
    from session_progress

)

select
    sm.step_order,
    sm.current_step,
    sm.next_step,
    sm.sessions_at_step,
    sm.sessions_advanced,
    round(
        100.0 * sm.sessions_advanced / nullif(sm.sessions_at_step, 0),
        2
    ) as step_conversion_rate_pct,
    round(
        100.0 * (1 - sm.sessions_advanced / nullif(sm.sessions_at_step, 0)),
        2
    ) as step_drop_off_rate_pct,
    round(sm.avg_secs_to_next_step, 2) as avg_secs_to_next_step,
    round(sm.avg_secs_from_funnel_start, 2) as avg_secs_from_funnel_start,
    round(
        100.0 * fs.funnel_completions / nullif(fs.funnel_starters, 0),
        2
    ) as end_to_end_conversion_rate_pct,
    current_timestamp() as report_generated_at
from step_metrics as sm
cross join funnel_summary as fs
order by sm.step_order
