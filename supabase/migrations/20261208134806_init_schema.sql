-- Gaasify website database: core schema.
-- Everything lives in the "private" schema, which the Data API does NOT expose.
-- The website reaches it only through two functions in "public" (see the next migration).

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

-- Secret salt used to hash visitor IP addresses (never leaves the database).
create table private.settings (
  key   text primary key,
  value text not null
);
insert into private.settings (key, value)
values ('ip_salt', gen_random_uuid()::text || gen_random_uuid()::text);

-- One row per browsing session (anonymous).
create table private.sessions (
  id            text primary key check (id ~ '^[a-z0-9-]{8,48}$'),
  visitor_id    text not null check (visitor_id ~ '^[a-z0-9-]{8,48}$'),
  started_at    timestamptz not null default now(),
  last_seen_at  timestamptz not null default now(),
  landing_path  text check (char_length(landing_path) <= 200),
  referrer_host text check (char_length(referrer_host) <= 120),
  utm_source    text check (char_length(utm_source) <= 100),
  utm_medium    text check (char_length(utm_medium) <= 100),
  utm_campaign  text check (char_length(utm_campaign) <= 100),
  device        text check (device in ('mobile', 'tablet', 'desktop')),
  screen        text check (screen ~ '^[0-9]{3,5}x[0-9]{3,5}$'),
  lang          text check (char_length(lang) <= 12),
  country       text check (country ~ '^[A-Z]{2}$'),
  ip_hash       text
);
create index sessions_started_idx on private.sessions (started_at desc);
create index sessions_visitor_idx on private.sessions (visitor_id);

-- One row per tracked action (page view, WhatsApp click, tool used, ...).
create table private.events (
  id         bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  session_id text not null references private.sessions (id) on delete cascade,
  name       text not null check (name ~ '^[a-z0-9_]{2,40}$'),
  path       text check (char_length(path) <= 200),
  props      jsonb not null default '{}'::jsonb
             check (jsonb_typeof(props) = 'object' and octet_length(props::text) <= 1000)
);
create index events_created_idx on private.events (created_at desc);
create index events_name_created_idx on private.events (name, created_at desc);
create index events_session_idx on private.events (session_id);

-- Messages sent through the contact form.
create table private.leads (
  id           uuid primary key default gen_random_uuid(),
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  status       text not null default 'new'
               check (status in ('new', 'contacted', 'qualified', 'won', 'lost', 'spam')),
  topic        text check (char_length(topic) between 1 and 60),
  name_company text not null check (char_length(name_company) between 1 and 160),
  contact      text check (char_length(contact) <= 160),
  message      text check (char_length(message) <= 2000),
  visitor_id   text check (visitor_id ~ '^[a-z0-9-]{8,48}$'),
  session_id   text check (session_id ~ '^[a-z0-9-]{8,48}$'),
  page         text check (char_length(page) <= 200),
  country      text check (country ~ '^[A-Z]{2}$'),
  ip_hash      text,
  notes        text check (char_length(notes) <= 4000)
);
create index leads_created_idx on private.leads (created_at desc);
create index leads_status_idx on private.leads (status, created_at desc);
create index leads_session_idx on private.leads (session_id);

create function private.touch_updated_at() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  return new;
end $$;

create trigger leads_touch_updated_at
before update on private.leads
for each row execute function private.touch_updated_at();

-- Counters that stop one visitor from flooding the form or the tracker.
create table private.rate_counters (
  bucket       text not null,
  window_start timestamptz not null,
  hits         int not null default 0,
  primary key (bucket, window_start)
);
create index rate_counters_window_idx on private.rate_counters (window_start);

-- Lock everything: row level security on, no policies, no grants to API roles.
alter table private.settings      enable row level security;
alter table private.sessions      enable row level security;
alter table private.events        enable row level security;
alter table private.leads         enable row level security;
alter table private.rate_counters enable row level security;

revoke all on all tables    in schema private from public, anon, authenticated;
revoke all on all sequences in schema private from public, anon, authenticated;
alter default privileges in schema private revoke all on tables    from public, anon, authenticated;
alter default privileges in schema private revoke all on sequences from public, anon, authenticated;
alter default privileges in schema private revoke all on functions from public, anon, authenticated;
