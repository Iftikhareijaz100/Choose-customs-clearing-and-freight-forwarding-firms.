-- Gaasify website database: reports for you, and automatic clean-up.
-- Reports are views in the private schema. Open them in the Supabase dashboard
-- (Table Editor, schema "private") or the SQL editor. The website cannot read them.

comment on table private.leads    is 'Messages from the contact form. Change status as you follow up: new, contacted, qualified, won, lost, spam.';
comment on table private.sessions is 'One row per anonymous visit: where it came from, device type, country.';
comment on table private.events   is 'Anonymous actions inside a visit (page_view, click_whatsapp, bench_run, ...). Never contains typed text.';

-- New messages with where the visitor came from.
create view private.v_leads_inbox with (security_invoker = true) as
select l.created_at, l.status, l.topic, l.name_company, l.contact, l.message,
       s.utm_source, s.utm_medium, s.utm_campaign, s.referrer_host,
       s.device, coalesce(l.country, s.country) as country, l.page, l.notes, l.id
from private.leads l
left join private.sessions s on s.id = l.session_id
order by l.created_at desc;

-- One line per day.
create view private.v_daily with (security_invoker = true) as
with sess as (
  select started_at::date as day, count(*) as visits, count(distinct visitor_id) as visitors
  from private.sessions group by 1
), ev as (
  select created_at::date as day,
         count(*) filter (where name = 'page_view')       as page_views,
         count(*) filter (where name = 'click_whatsapp')  as whatsapp_clicks,
         count(*) filter (where name in ('bench_run', 'deadline_tool')) as tool_uses
  from private.events group by 1
), ld as (
  select created_at::date as day, count(*) as messages
  from private.leads where status <> 'spam' group by 1
)
select day,
       coalesce(sess.visits, 0)          as visits,
       coalesce(sess.visitors, 0)        as visitors,
       coalesce(ev.page_views, 0)        as page_views,
       coalesce(ev.tool_uses, 0)         as tool_uses,
       coalesce(ev.whatsapp_clicks, 0)   as whatsapp_clicks,
       coalesce(ld.messages, 0)          as form_messages
from sess full join ev using (day) full join ld using (day)
order by day desc;

-- Where visits come from (last 30 days).
create view private.v_sources_30d with (security_invoker = true) as
select coalesce(nullif(s.utm_source, ''), s.referrer_host, 'direct') as source,
       count(*) as visits,
       count(distinct s.visitor_id) as visitors,
       count(*) filter (where exists (select 1 from private.leads l where l.session_id = s.id)) as visits_with_message
from private.sessions s
where s.started_at > now() - interval '30 days'
group by 1
order by visits desc;

-- What visitors do (last 30 days).
create view private.v_events_30d with (security_invoker = true) as
select name, count(*) as times, count(distinct session_id) as visits
from private.events
where created_at > now() - interval '30 days'
group by name
order by times desc;

-- From visit to message (last 30 days).
create view private.v_funnel_30d with (security_invoker = true) as
with e as (
  select session_id,
         bool_or(name in ('bench_run', 'deadline_tool'))                 as used_a_tool,
         bool_or(name = 'form_start')                                    as started_form,
         bool_or(name = 'form_submit' and props ->> 'ok' = 'true')       as sent_form,
         bool_or(name = 'click_whatsapp')                                as clicked_whatsapp
  from private.events
  where created_at > now() - interval '30 days'
  group by session_id
)
select count(*)                                      as visits,
       count(*) filter (where used_a_tool)           as used_a_tool,
       count(*) filter (where started_form)          as started_form,
       count(*) filter (where sent_form)             as sent_form,
       count(*) filter (where clicked_whatsapp)      as clicked_whatsapp
from e;

revoke all on private.v_leads_inbox, private.v_daily, private.v_sources_30d, private.v_events_30d, private.v_funnel_30d
  from public, anon, authenticated;

-- Clean-up: visit data is kept about 13 months. Contact-form messages are kept until you delete them.
create function private.purge_old_data() returns void
language plpgsql security definer set search_path = '' as $$
begin
  delete from private.sessions     where started_at   < now() - interval '400 days'; -- events go with them
  delete from private.rate_counters where window_start < now() - interval '2 days';
end $$;
revoke all on function private.purge_old_data() from public, anon, authenticated;

-- Run the clean-up every night (03:17 UTC).
create extension if not exists pg_cron with schema pg_catalog;
select cron.schedule('gaasify-purge-old-data', '17 3 * * *', $job$select private.purge_old_data()$job$);
