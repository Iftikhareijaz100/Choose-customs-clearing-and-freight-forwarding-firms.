# Gaasify website

Website for Gaasify: AI tools for customs clearing and freight forwarding firms in Pakistan.
Plain English, WhatsApp as the main way to reach us, honest about what the tools can and cannot do.

- **Website:** static pages in `public/`, hosted on Vercel
- **Database:** Supabase (contact-form messages and anonymous visit counts), see `supabase/README.md`
- **Source:** this repository. Pushing to `main` publishes the website automatically.

## Folder map

```
public/                      everything visitors get (this is what Vercel serves)
  index.html                 home page (all sections, tools and the contact form)
  overstayed-cargo-penalty.html, demurrage-vs-detention.html, import-clearance-documents.html
                             free guides
  privacy.html, 404.html     privacy page and "page not found"
  favicon.*, icon-*.png, apple-touch-icon.png, og-image.png
  assets/js/config.js        database address and public key, tracking on/off
  assets/js/gaasify.js       saves the contact form and counts visits (anonymous)
  assets/js/smooth.js        smooth mouse-wheel scrolling and gliding in-page links
  assets/js/vendor/          open-source libraries served from this site (not from another company):
                             GSAP and ScrollTrigger (animation), Lenis (smooth scrolling, MIT). The file
                             names carry the version, so they can be cached for a year.
  assets/fonts/              the Archivo and Public Sans fonts (SIL Open Font License), see FONT-LICENSES.txt
supabase/
  migrations/                the database, exactly as applied (do not edit old files)
  README.md                  what is stored, how it is locked down, how to read it
docs/
  LAUNCH.md                  steps to finish before and after going live
  N8N-AGENT.md               build guide for the WhatsApp agent
scripts/build.py             adds canonical links, sitemap.xml and robots.txt for your domain
scripts/build-fonts.py       rebuilds the trimmed font files in public/assets/fonts (rarely needed)
vercel.json                  hosting settings: security headers and the public folder
```

## How the pieces fit

1. A visitor opens the site. Vercel serves the files in `public/`. No server code runs.
2. `assets/js/gaasify.js` sends anonymous counts and contact-form messages straight to Supabase.
   It can only call two database functions (`submit_lead` and `track_events`) and cannot read anything.
3. When someone presses "Continue on WhatsApp", WhatsApp opens with their message and the details are saved too.
   If saving fails, the page says so and asks them to press send in WhatsApp. It never claims a save that did not happen.
4. You read leads and reports in the Supabase dashboard (schema `private`).

If Supabase is down or blocked, the website, the tools and the WhatsApp buttons keep working.

## Run it on your computer

```
python3 -m http.server 8000 --directory public
```

Open http://localhost:8000. Visits from your own computer are counted like anyone else's.
To test without counting, set `tracking: false` in `public/assets/js/config.js`.
Messages sent through the form while testing are saved for real: mark them `spam` or delete them in Supabase.

## Common changes

| I want to... | Change |
| --- | --- |
| Change the WhatsApp number | `CONTACT.whatsapp` in `public/index.html`, plus the `wa.me` links in the footer and the guide pages and `privacy.html` (search for `923152552692`) |
| Add a business email | `CONTACT.email` in `public/index.html` |
| Set the final domain | `python3 scripts/build.py https://yourdomain.com`, then commit and push |
| Stop counting visits | `tracking: false` in `public/assets/js/config.js` |
| Go back to plain browser scrolling | `smoothScroll: false` in `public/assets/js/config.js` |
| Change what the contact form saves | new file in `supabase/migrations/`, then update `public/index.html` |

## Speed

The site is built to load fast on slow phones, because speed helps visitors and search ranking.

- Fonts and animation libraries come from this website itself, so the browser opens one connection, not four.
- The home page asks the browser to fetch the two main fonts and the scripts early (`<link rel="preload">`).
- Files with a version in the name (`assets/fonts/*`, `assets/js/vendor/*`) are cached for a year.
  To update a library, add the new version as a new file name and change the link; never edit the old file.
- Our own scripts and icons are cached for an hour to a day, then refreshed quietly in the background (see `vercel.json`).
- The security policy in `vercel.json` no longer allows Google Fonts or cdnjs. If you add a new outside service, add its address there too.
- To re-check: run Lighthouse (or PageSpeed Insights) on the live address. The lab numbers at launch are in the commit message.

## Secrets

No secret is needed to build or run this site. The Supabase key in `config.js` is a **publishable** key:
it is meant to be public and is limited by the database rules. Never commit a Supabase `service_role` key,
a database password or any token to this repository.

## Before and after going live

See `docs/LAUNCH.md`.
