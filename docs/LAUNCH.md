# Launch checklist

## Already done
- Website pages, guides, privacy page, 404 page, icons and share image
- Contact form saves to the database; visit counts work; privacy page explains both
- Hosting settings and security headers (`vercel.json`)
- Fast loading: fonts and scripts served from the site, long caching (see README, Speed)
- Share image, canonical links, `sitemap.xml` and `robots.txt` for https://gaasify.vercel.app
  (run `scripts/build.py` again with your own domain when you have one)

## Do next
1. **Public access.** Checked on 9 December 2026: https://gaasify.vercel.app opens for anyone. Vercel sign-in only covers
   preview copies, not this main address. If you ever see a login page there, check Project, Settings, Deployment Protection.
2. **Domain.** Buy it, add it in Vercel (Project, Settings, Domains), then run
   `python3 scripts/build.py https://yourdomain.com`, commit and push.
   This adds canonical links, the share image address, `sitemap.xml` and `robots.txt`.
3. **Business email.** Add it at `CONTACT.email` in `public/index.html`. Until then only WhatsApp is shown.
4. **Test on the live site.** Send one message through the contact form, check it appears in
   Supabase (`private.v_leads_inbox`), then mark it `spam` or delete it.
5. **Search Console.** Add the domain and submit `/sitemap.xml`.
6. **Proof.** Replace sample wording with real client results when you have permission to show them.
7. **Confirm the promises** on the site (trial, response times, what you check by hand) are ones you will keep.
8. **WhatsApp agent.** Follow `docs/N8N-AGENT.md` when you are ready to build it.
9. **Google Business Profile**, if you meet its rules for your location.

## Good habits
- Check `private.v_leads_inbox` every day and set each message's `status`.
- Look at `private.v_funnel_30d` once a week to see where visitors drop off.
- Do not paste client names or documents into the form while testing.
