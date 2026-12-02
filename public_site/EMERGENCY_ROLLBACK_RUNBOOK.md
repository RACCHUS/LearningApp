# Public site: switch off, roll back, restore

**Status:** the site went live on 2026-12-02 (Firebase Hosting site
`learningapp-guides` in project `learningapp-2ed8a`). Step 1 and its undo were
rehearsed on the live site that day; see the record at the bottom. Steps 2 to
4 have **not** been rehearsed.

None of these steps touches the app, its database or learner data.

## 1. Switch the whole site off

~~~sh
firebase hosting:disable --site learningapp-guides --project learningapp-2ed8a
~~~

The site stops serving and visitors get Firebase's "Site Not Found" page with
HTTP 404. Check:

~~~sh
curl -s -o /dev/null -w "%{http_code}\n" https://learningapp-guides.web.app/
~~~

Pages are sent with `Cache-Control: max-age=300`, so a browser or cache may
show an old copy for up to five minutes. Search engines keep their own copies
until they crawl again; a 404 tells them to drop the page.

To bring the site back, deploy again (README, release steps 3 to 5).

## 2. Roll back to the previous release

Use this when the site should stay up but the latest release is wrong.

1. Open the Firebase console, Hosting, site `learningapp-guides`, release
   history.
2. Choose the last good release and select **Rollback**.
3. Run the checker:

   ~~~sh
   python3 tool/verify_public_site.py --base https://learningapp-guides.web.app
   ~~~

## 3. Remove one page

1. In `public_site/content/pages.json`, set the page's `status` to `draft` and
   `owner_approved` to `false`.
2. Build and release (README, release steps 3 to 5). The page leaves the
   sitemap and its address returns 404.
3. To speed up removal from Google, use the Removals tool in Search Console.

## 4. Stand-down page instead of a 404

If a short notice is better than "Site Not Found":

~~~sh
python3 tool/build_public_site.py --origin https://learningapp-guides.web.app --out build/public-emergency --emergency-off
~~~

Deploy `build/public-emergency` by pointing `public` in a copy of
`firebase.public-site.json` at it. The notice is noindex and is served with
HTTP 200; static hosting cannot send 503. Prefer step 1 when content must stop
being served.

## After any of these

Write down who did it, when, why, and what the checker or `curl` returned.

## Rehearsal record

| Date | Step | Result |
|---|---|---|
| 2026-12-02 07:45 UTC | 1. Switch off (`hosting:disable`), run by Claude on first release day | Homepage and a roadmap returned 404 within seconds; the app stayed at 200 |
| 2026-12-02 07:45 UTC | Undo: deploy again | Site back in about 15 seconds; `verify_public_site.py` passed every check |
