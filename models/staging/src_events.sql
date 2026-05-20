with flattened_payload as (

select 
    e.event_id,
    e.event_timestamp,
    e.payload:event::string as event_name,
    e.payload:session_id::string as session_id,
    e.payload:user_id::string as user_id,
    e.payload:anon_id::string as anon_id,
    f.key as key_name,
    replace(f.value, '"', '') as value
from {{ source('raw', 'raw_product_events') }} as e,
lateral flatten(input=> payload:props) as f
{% if is_incremental() %}
where e.event_timestamp > (select coalesce(max(event_timestamp), '1900-01-01'::timestamp) from {{ this }})
{% endif %}

)

select
    {{ dbt_utils.generate_surrogate_key(['event_timestamp', 'event_name', 'session_id', 'key_name']) }} as events_sk,
    event_id,
    event_timestamp,
    case
        when event_name = 'signup_complete'
            then 'signup_completed'
        else
            event_name
    end as event_name,
    session_id,
    user_id,
    anon_id,
    key_name,
    value
from flattened_payload
