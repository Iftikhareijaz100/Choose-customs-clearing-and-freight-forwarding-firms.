-- Gaasify website database: the only two doors the website can use.
--   public.submit_lead(payload jsonb)   -> saves a contact-form message
--   public.track_events(payload jsonb)  -> saves anonymous usage events
-- Both are SECURITY DEFINER, validate every field, and are rate limited.
-- Helpers live in the private schema and cannot be called from the website.

-- Read one request header (PostgREST puts them in request.headers).
create function private.header(p_name text) returns text
language plpgsql stable security definer set search_path = '' as $$
declare h jsonb;
begin
  begin
    h := nullif(current_setting('request.headers', true), '')::jsonb;
  exception when others then
    return null;
  end;
  return nullif(btrim(h ->> lower(p_name)), '');
end $$;

-- Strip control characters, trim, and cut to a maximum length.
create function private.clean(p_text text, p_max int) returns text
language sql immutable set search_path = '' as $$
  select left(
    btrim(regexp_replace(coalesce(p_text, ''), '[\u0001-\u0008\u000b\u000c\u000e-\u001f\u007f]', '', 'g')),
    p_max);
$$;

-- Same, but collapse every run of whitespace (names, phone numbers, UTM values).
create function private.clean_line(p_text text, p_max int) returns text
language sql immutable set search_path = '' as $$
  select left(
    btrim(regexp_replace(regexp_replace(coalesce(p_text, ''), '[\u0001-\u0008\u000b\u000c\u000e-\u001f\u007f]', '', 'g'), '\s+', ' ', 'g')),
    p_max);
$$;

-- Daily-rotating, salted hash of the visitor's IP. The raw IP is never stored.
create function private.client_ip_hash() returns text
language plpgsql stable security definer set search_path = '' as $$
declare ip text; salt text;
begin
  ip := coalesce(private.header('cf-connecting-ip'),
                 nullif(btrim(split_part(coalesce(private.header('x-forwarded-for'), ''), ',', 1)), ''));
  if ip is null then return null; end if;
  select value into salt from private.settings where key = 'ip_salt';
  return encode(sha256(convert_to(salt || ':' || current_date::text || ':' || ip, 'utf8')), 'hex');
end $$;

-- Two-letter country code supplied by the network edge, if any.
create function private.client_country() returns text
language plpgsql stable security definer set search_path = '' as $$
declare c text;
begin
  c := upper(private.header('cf-ipcountry'));
  if c ~ '^[A-Z]{2}$' and c not in ('XX', 'T1') then return c; end if;
  return null;
end $$;

-- Count one more hit in a time window; false once the limit is passed.
create function private.hit(p_bucket text, p_window interval, p_limit int, p_inc int default 1)
returns boolean
language plpgsql volatile security definer set search_path = '' as $$
declare ws timestamptz; n int; secs double precision;
begin
  secs := extract(epoch from p_window)::double precision;
  ws := to_timestamp(floor(extract(epoch from now())::double precision / secs) * secs);
  insert into private.rate_counters as rc (bucket, window_start, hits)
  values (p_bucket, ws, p_inc)
  on conflict (bucket, window_start) do update set hits = rc.hits + p_inc
  returning rc.hits into n;
  return n <= p_limit;
end $$;

-- Contact form -----------------------------------------------------------------
create function public.submit_lead(payload jsonb) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_name    text;
  v_contact text;
  v_msg     text;
  v_topic   text;
  v_vid     text;
  v_sid     text;
  v_page    text;
  v_ip      text;
begin
  if payload is null or jsonb_typeof(payload) <> 'object' or octet_length(payload::text) > 8192 then
    return jsonb_build_object('ok', false, 'error', 'invalid_request');
  end if;

  -- Hidden "website" field: real people leave it empty. Pretend it worked.
  if private.clean(payload ->> 'website', 200) <> '' then
    return jsonb_build_object('ok', true);
  end if;

  v_name := private.clean_line(payload ->> 'name', 160);
  if v_name = '' then
    return jsonb_build_object('ok', false, 'error', 'name_required');
  end if;

  v_contact := nullif(private.clean_line(payload ->> 'contact', 160), '');
  v_msg     := nullif(private.clean(payload ->> 'message', 2000), '');
  v_topic   := nullif(private.clean_line(payload ->> 'topic', 60), '');
  v_page    := nullif(private.clean_line(payload ->> 'page', 200), '');
  v_vid     := case when payload ->> 'vid' ~ '^[a-z0-9-]{8,48}$' then payload ->> 'vid' end;
  v_sid     := case when payload ->> 'sid' ~ '^[a-z0-9-]{8,48}$' then payload ->> 'sid' end;

  v_ip := private.client_ip_hash();
  if not private.hit('lead:' || coalesce(v_ip, 'unknown'), interval '1 hour', case when v_ip is null then 40 else 5 end)
     or not private.hit('lead:all', interval '1 hour', 100) then
    return jsonb_build_object('ok', false, 'error', 'rate_limited');
  end if;

  -- Double click or page reload: same message from the same visitor within 10 minutes.
  if exists (
    select 1 from private.leads l
    where l.created_at > now() - interval '10 minutes'
      and l.ip_hash is not distinct from v_ip
      and l.name_company = v_name
      and l.contact is not distinct from v_contact
      and l.message is not distinct from v_msg
  ) then
    return jsonb_build_object('ok', true, 'duplicate', true);
  end if;

  insert into private.leads (topic, name_company, contact, message, visitor_id, session_id, page, country, ip_hash)
  values (v_topic, v_name, v_contact, v_msg, v_vid, v_sid, v_page, private.client_country(), v_ip);

  return jsonb_build_object('ok', true);
end $$;

-- Anonymous usage tracking -----------------------------------------------------
-- payload = { sid, vid, ctx: { path, ref, src, med, cmp, dev, scr, lang }, events: [ { e, p, path } ] }
create function public.track_events(payload jsonb) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_ua   text;
  v_sid  text;
  v_vid  text;
  v_ctx  jsonb;
  v_ip   text;
  v_n    int;
  item   jsonb;
  v_name text;
  v_prop jsonb;
begin
  if payload is null or jsonb_typeof(payload) <> 'object' or octet_length(payload::text) > 16384
     or jsonb_typeof(payload -> 'events') is distinct from 'array' then
    return jsonb_build_object('ok', false, 'error', 'invalid_request');
  end if;

  -- Ignore robots, monitors and scripts: they are not visitors.
  v_ua := lower(coalesce(private.header('user-agent'), ''));
  if v_ua = '' or v_ua ~ '(bot[ /;)_-]|bot$|crawl|spider|slurp|headless|lighthouse|pagespeed|prerender|facebookexternalhit|curl|wget|python|httpclient|uptime)' then
    return jsonb_build_object('ok', true, 'skipped', true);
  end if;

  v_sid := payload ->> 'sid';
  v_vid := payload ->> 'vid';
  if v_sid is null or v_sid !~ '^[a-z0-9-]{8,48}$' or v_vid is null or v_vid !~ '^[a-z0-9-]{8,48}$' then
    return jsonb_build_object('ok', false, 'error', 'invalid_session');
  end if;

  v_n := least(jsonb_array_length(payload -> 'events'), 25);
  if v_n = 0 then
    return jsonb_build_object('ok', true);
  end if;

  v_ip := private.client_ip_hash();
  if not private.hit('ev:' || coalesce(v_ip, 'unknown'), interval '1 hour', case when v_ip is null then 1500 else 500 end, v_n)
     or not private.hit('ev:all', interval '1 hour', 20000, v_n) then
    return jsonb_build_object('ok', false, 'error', 'rate_limited');
  end if;

  v_ctx := case when jsonb_typeof(payload -> 'ctx') = 'object' then payload -> 'ctx' else '{}'::jsonb end;

  insert into private.sessions as s
    (id, visitor_id, landing_path, referrer_host, utm_source, utm_medium, utm_campaign, device, screen, lang, country, ip_hash)
  values (
    v_sid, v_vid,
    nullif(private.clean_line(v_ctx ->> 'path', 200), ''),
    nullif(lower(private.clean_line(v_ctx ->> 'ref', 120)), ''),
    nullif(private.clean_line(v_ctx ->> 'src', 100), ''),
    nullif(private.clean_line(v_ctx ->> 'med', 100), ''),
    nullif(private.clean_line(v_ctx ->> 'cmp', 100), ''),
    case when v_ctx ->> 'dev' in ('mobile', 'tablet', 'desktop') then v_ctx ->> 'dev' end,
    case when v_ctx ->> 'scr' ~ '^[0-9]{3,5}x[0-9]{3,5}$' then v_ctx ->> 'scr' end,
    case when v_ctx ->> 'lang' ~ '^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8})?$' then v_ctx ->> 'lang' end,
    private.client_country(),
    v_ip
  )
  on conflict (id) do update set last_seen_at = now()
  where s.visitor_id = excluded.visitor_id;

  -- A session id that already belongs to another visitor is ignored.
  if not exists (select 1 from private.sessions where id = v_sid and visitor_id = v_vid) then
    return jsonb_build_object('ok', false, 'error', 'invalid_session');
  end if;

  for item in select value from jsonb_array_elements(payload -> 'events') limit 25 loop
    v_name := item ->> 'e';
    continue when v_name is null or v_name !~ '^[a-z0-9_]{2,40}$';
    v_prop := case
      when jsonb_typeof(item -> 'p') = 'object' and octet_length((item -> 'p')::text) <= 1000 then item -> 'p'
      else '{}'::jsonb end;
    insert into private.events (session_id, name, path, props)
    values (v_sid, v_name, nullif(private.clean_line(item ->> 'path', 200), ''), v_prop);
  end loop;

  return jsonb_build_object('ok', true);
end $$;

-- Permissions: only the two public functions are callable, and only by the website (anon).
revoke all on function private.header(text)                      from public, anon, authenticated;
revoke all on function private.clean(text, int)                  from public, anon, authenticated;
revoke all on function private.clean_line(text, int)             from public, anon, authenticated;
revoke all on function private.client_ip_hash()                  from public, anon, authenticated;
revoke all on function private.client_country()                  from public, anon, authenticated;
revoke all on function private.hit(text, interval, int, int)     from public, anon, authenticated;
revoke all on function private.touch_updated_at()                from public, anon, authenticated;
revoke all on function public.submit_lead(jsonb)                 from public, anon, authenticated;
revoke all on function public.track_events(jsonb)                from public, anon, authenticated;
grant execute on function public.submit_lead(jsonb)  to anon;
grant execute on function public.track_events(jsonb) to anon;
