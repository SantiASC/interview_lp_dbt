select distinct
    anon_id,
    user_id
from {{ ref('src_events') }}
where event_name = 'signup_completed'
    and anon_id is not null
    and user_id is not null
