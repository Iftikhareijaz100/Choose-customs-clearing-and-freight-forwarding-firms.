#!/usr/bin/env python3
"""Add canonical + social-share tags to every page, and write sitemap.xml and robots.txt.

Run once you know your final domain, from the repository root:

    python3 scripts/build.py https://yourdomain.com

Safe to run again: the old tags are replaced, not duplicated.
"""
import pathlib
import re
import sys

if len(sys.argv) != 2 or not sys.argv[1].startswith('http'):
    sys.exit('Usage: python3 scripts/build.py https://yourdomain.com')

domain = sys.argv[1].rstrip('/')
public = pathlib.Path(__file__).resolve().parent.parent / 'public'
urls = []

for page in sorted(public.glob('*.html')):
    if page.name == '404.html':  # the "not found" page is never indexed
        continue
    url = domain + '/' + ('' if page.name == 'index.html' else page.name)
    urls.append(url)
    html = page.read_text(encoding='utf-8')
    html = re.sub(
        r'<link rel="canonical"[^>]*>\n?|<meta property="og:(url|image[^"]*)"[^>]*>\n?|<meta name="twitter:(image|card)"[^>]*>\n?',
        '', html)
    image = domain + '/og-image.png'
    tags = (
        f'\n<link rel="canonical" href="{url}">'
        f'\n<meta property="og:url" content="{url}">'
        f'\n<meta property="og:image" content="{image}">'
        '\n<meta property="og:image:width" content="1200">'
        '\n<meta property="og:image:height" content="630">'
        '\n<meta property="og:image:alt" content="Gaasify: AI for customs clearing agents in Pakistan">'
        '\n<meta name="twitter:card" content="summary_large_image">'
        f'\n<meta name="twitter:image" content="{image}">'
    )
    page.write_text(html.replace('</title>', '</title>' + tags, 1), encoding='utf-8')

(public / 'sitemap.xml').write_text(
    '<?xml version="1.0" encoding="UTF-8"?>\n'
    '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">'
    + ''.join(f'<url><loc>{u}</loc></url>' for u in urls)
    + '</urlset>\n', encoding='utf-8')
(public / 'robots.txt').write_text(
    f'User-agent: *\nAllow: /\nSitemap: {domain}/sitemap.xml\n', encoding='utf-8')
print(f'Done: {len(urls)} pages, sitemap.xml and robots.txt written for {domain}')
