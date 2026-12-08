# Launch checklist

## Already done
- Website pages, guides, privacy page, 404 page, icons and share image
- Contact form saves to the database; visit counts work; privacy page explains both
- Hosting settings and security headers (`vercel.json`)

## Do next
1. **Domain.** Buy it, add it in Vercel (Project, Settings, Domains), then run
   `python3 scripts/build.py https://yourdomain.com`, commit and push.
   This adds canonical links, the share image address, `sitemap.xml` and `robots.txt`.
2. **Business email.** Add it at `CONTACT.email` in `public/index.html`. Until then only WhatsApp is shown.
3. **Test on the live site.** Send one message through the contact form, check it appears in
   Supabase (`private.v_leads_inbox`), then mark it `spam` or delete it.
4. **Search Console.** Add the domain and submit `/sitemap.xml`.
5. **Proof.** Replace sample wording with real client results when you have permission to show them.
6. **Confirm the promises** on the site (trial, response times, what you check by hand) are ones you will keep.
7. **WhatsApp agent.** Follow `docs/N8N-AGENT.md` when you are ready to build it.
8. **Google Business Profile**, if you meet its rules for your location.

## Good habits
- Check `private.v_leads_inbox` every day and set each message's `status`.
- Look at `private.v_funnel_30d` once a week to see where visitors drop off.
- Do not paste client names or documents into the form while testing.
