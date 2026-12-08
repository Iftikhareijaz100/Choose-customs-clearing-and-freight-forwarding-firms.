# Database (Supabase)

Project name: `gaasify` · Region: Mumbai (`ap-south-1`) · Project ref: `kliwcigjwhxghhngdxei`

The migration files in `migrations/` are exactly what was applied to the live database, in order.
Do not edit an old file. To change the database, add a new file with a later timestamp.

## How it is locked down

- All data lives in the `private` schema. The public website API cannot see that schema.
- Every table has row level security turned on and no policies, so nobody but you (dashboard / service role) can read or write them.
- The website can call exactly two functions, both in `public`:
  - `submit_lead(payload)` saves a contact-form message.
  - `track_events(payload)` saves anonymous visit and button events.
- Both functions check every field, cut long text, strip control characters, and are rate limited
  (contact form: 5 per hour per visitor and 100 per hour overall; events: 500 per hour per visitor).
- Visitor IP addresses are never stored. Only a salted hash that changes daily is kept, to block spam.
- Robots and scripts (Googlebot, curl, headless browsers) are ignored by `track_events`.
- Supabase's security checker shows two warnings about these two functions being callable without signing in.
  That is on purpose: they are the only doors the website needs.

## What is stored

| Table | What it holds |
| --- | --- |
| `private.leads` | Contact-form messages: topic, name and company, phone or email, problem, status, your notes |
| `private.sessions` | One row per visit: source website, UTM tags, device type, screen size, language, country |
| `private.events` | Actions inside a visit: `page_view`, `click_whatsapp`, `bench_run`, `deadline_tool`, `faq_open`, `form_start`, `form_submit`, `scroll_depth`, `section_view`, `guide_click`, `faq_filter`, `copy_client_message`. Never contains typed text |
| `private.rate_counters`, `private.settings` | Spam protection (counters and the secret salt) |

Visit data older than 400 days is deleted automatically every night (job `gaasify-purge-old-data`).
Contact-form messages are kept until you delete them.

## Reading your data

In the Supabase dashboard open **Table Editor**, choose schema **private**, then open one of these:

- `v_leads_inbox`: new messages, newest first, with where the visitor came from
- `v_daily`: one line per day (visits, page views, tool uses, WhatsApp clicks, messages)
- `v_sources_30d`: where visits come from
- `v_events_30d`: what visitors do
- `v_funnel_30d`: visits, then used a tool, started the form, sent the form, clicked WhatsApp

To follow up on a message, open `leads`, change `status` (new, contacted, qualified, won, lost, spam) and add notes.

## Changing things later

- Add a new contact-form field: new migration that adds the column and replaces `public.submit_lead`, then update `public/index.html`.
- Add a new tracked action: no database change needed. Call `Gaasify.track('your_event_name')` in the page (lowercase letters, numbers and underscores).
- Get a message on your phone when a lead arrives: not set up yet. It can be added later with a Supabase Database Webhook or Edge Function that calls your n8n.
