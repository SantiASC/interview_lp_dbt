{% set funnel_steps = var('funnel_steps') %}

with events_deduped as (

    select distinct
        session_id,
        anon_id,
        user_id,
        event_id,
        event_name,
        event_timestamp
    from {{ ref('src_events') }}
    where session_id is not null
        and event_name in (
            {%- for step in funnel_steps %}
            '{{ step }}'{% if not loop.last %},{% endif %}
            {%- endfor %}
        )

),

identity_signup_timestamp as (

    select
        anon_id,
        min(event_timestamp) as first_identified_at
    from {{ ref('src_events') }}
    where event_name = 'signup_completed'
        and anon_id is not null
    group by all

),

session_entry as (

    select
        session_id,
        anon_id,
        user_id,
        event_timestamp as entry_at
    from {{ ref('src_events') }}
    where event_name = 'view_page'
      and key_name = 'path'
      and value = '/landing'
    qualify row_number() over (
        partition by session_id
        order by event_timestamp
    ) = 1

),

eligible_sessions as (

    select
        s.session_id,
        s.session_start_at,
        s.blended_user_id,
        s.session_source,
        se.anon_id
    from {{ ref('int_sessions') }} as s
    inner join session_entry as se
        on s.session_id = se.session_id
    where se.user_id is null
        and not exists (
            select 1
            from identity_signup_timestamp as it
            where it.anon_id = se.anon_id
                and it.first_identified_at < s.session_start_at
        )

),

session_step_times as (

    select
        e.session_id,
        e.event_name,
        min(e.event_timestamp) as step_at
    from events_deduped as e
    inner join eligible_sessions as es
        on e.session_id = es.session_id
    group by all

),

session_funnel as (

    select
        es.session_id,
        es.session_start_at,
        es.blended_user_id,
        es.session_source,
        {%- for step in funnel_steps %}
        max(case when st.event_name = '{{ step }}' then st.step_at end) as {{ step }}_at{% if not loop.last %},{% endif %}
        {%- endfor %}
    from eligible_sessions as es
    left join session_step_times as st
        on es.session_id = st.session_id
    group by all

)

select
    session_id,
    session_start_at,
    blended_user_id,
    session_source,
    {%- for step in funnel_steps %}
    {{ step }}_at{% if not loop.last %},{% endif %}
    {%- endfor %},
    {%- for step_num in range(1, funnel_steps | length + 1) %}
    {%- for j in range(step_num) %}
    {%- if j == 0 %}
    {{ funnel_steps[0] }}_at is not null
    {%- else %}
    and {{ funnel_steps[j] }}_at is not null
    and {{ funnel_steps[j] }}_at >= {{ funnel_steps[j - 1] }}_at
    {%- endif %}
    {%- endfor %} as reached_step_{{ step_num }}{% if not loop.last %},{% endif %}
    {%- endfor %}
from session_funnel

