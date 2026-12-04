# LearningApp public study-roadmap site

A small static website of study roadmaps and pages about LearningApp, written
so that search engines and people without the app can read them. It is plain
HTML: no scripts, cookies, trackers or ads. It does not touch the Flutter app,
its routes or any learner data.

Marketing plan items MKT-101 (public pages) and MKT-102 (editorial pipeline).

## Where it lives

| What | Where |
|---|---|
| Page text and sources | `public_site/content/pages.json` |
| Styles | `public_site/assets/site.css` |
| Builder | `tool/build_public_site.py` (Python standard library only) |
| Checker for a served copy | `tool/verify_public_site.py` |
| Hosting settings | `firebase.public-site.json` |
| Tests | `tool/tests/test_public_site_build.py`, `tool/tests/test_verify_public_site.py` |

## Hosting decision (MKT-003, decided 2026-12-02)

The site is a **second Firebase Hosting site, `learningapp-guides`, in the
existing project** (`learningapp-2ed8a`), served at
`https://learningapp-guides.web.app`. The app stays at
`https://learningapp-2ed8a.web.app`.

- **Cost: $0.** A second site uses the project's existing free hosting quota.
  No domain is bought. If a domain is bought later, attach it to this site and
  rebuild with the new `--origin`; the old address then redirects.
- **Separate from the app on purpose.** The app's hosting sends every unknown
  address to the app shell with HTTP 200. A site for search engines needs a real
  404 for an unknown address, so it cannot share that configuration. Separate
  sites also deploy, roll back and switch off independently.
- **No scripts allowed.** The hosting headers send
  `Content-Security-Policy: default-src 'none'` with only same-site styles and
  images, so a page could not run a tracker or an ad even by mistake.

## Editorial rules the builder enforces

A page is built for the public only when its `status` is `published` and its
`review.owner_approved` is `true`. Without an approved homepage the builder
refuses to produce a public site at all. A published page must also have:

- a review date, at least one source, and `reviewer_kind` (`ai` or `human`).
  The page then says who checked it, for example "Checked against the sources
  above by an AI assistant on 2 December 2026." An AI check is never shown as
  a person's.
- a title of at most 70 characters and a description of 50 to 160, both
  different from every other published page;
- none of the banned wording (promises of passing, "accredited",
  "tax-deductible", leftover draft notes);
- for a roadmap, at least one public source link.

Links into the app may only point at Learn or Library. Source links must be
HTTPS without credentials or query strings. All text is escaped.

Pages make no `QAPage` or `FAQPage` claim, and the builder adds no `lastmod`.

**Only the owner approves a page.** Nobody else sets `owner_approved`. Every
page in the repository is written to pass the rules above, so approval is the
only step left (a test checks this).

## Preview on this computer

~~~sh
python3 tool/build_public_site.py --preview \
  --origin https://learningapp-guides.web.app \
  --app-origin https://learningapp-2ed8a.web.app \
  --out build/public-preview
python3 -m http.server 8765 --bind 127.0.0.1 --directory build/public-preview
~~~

Open http://127.0.0.1:8765/. A preview shows every draft, marks each page
noindex and tells crawlers to stay out. Never deploy a preview to the live
channel.

## Release

1. **Approve.** For each page the owner approves, set `status` to `published`
   and `review.owner_approved` to `true` in `pages.json`. Merge that change.
2. **Create the site (first release only).**

   ~~~sh
   firebase hosting:sites:create learningapp-guides --project learningapp-2ed8a
   ~~~

3. **Build.** The output folder must be empty or absent.

   ~~~sh
   python3 tool/build_public_site.py \
     --origin https://learningapp-guides.web.app \
     --app-origin https://learningapp-2ed8a.web.app \
     --out build/public-site
   ~~~

   Add `--site-verification TOKEN` to put a Search Console verification tag on
   the homepage. TOKEN is the tag's `content` value only. Once the site is
   verified, pass the same token in every later release, or Google drops the
   verification.
4. **Deploy to a preview channel and check it.**

   ~~~sh
   firebase hosting:channel:deploy release --config firebase.public-site.json --project learningapp-2ed8a --expires 7d
   python3 tool/verify_public_site.py --base https://PREVIEW-ADDRESS --origin https://learningapp-guides.web.app
   ~~~

   The checker confirms that every page in the sitemap returns 200 with the
   right canonical address, one heading and no script, and that an unknown
   address returns 404.
5. **Go live, then check again.**

   ~~~sh
   firebase deploy --only hosting --config firebase.public-site.json --project learningapp-2ed8a
   python3 tool/verify_public_site.py --base https://learningapp-guides.web.app
   ~~~

6. **Search engines.** In Google Search Console, add the site, verify it with
   the HTML tag method (rebuild with `--site-verification`), and submit
   `https://learningapp-guides.web.app/sitemap.xml`. This step needs the
   owner's Google account. **Not done yet** (put off on 2026-12-04). Choose the
   "URL prefix" property type: "Domain" needs a domain we own.

Switching the site off, and rolling back, are in
`public_site/EMERGENCY_ROLLBACK_RUNBOOK.md`.

## Adding or changing a page

1. Edit `pages.json`. Take every fact from the organization responsible for it
   and add that page to `review.sources` as `{"url": ..., "label": ...}`.
2. Check each fact against the live source page and set `review.reviewed_at`
   to that date. When a page changes after approval, set `owner_approved` back
   to `false` until the owner has seen the new text.
3. Run the tests, then release as above.

Publish a page only when it helps someone decide what to do next: an official
requirement map, a comparison, a cost check. Do not add thin pages to gain
search traffic.

## Tests

~~~sh
python3 -m unittest discover -s tool/tests -p 'test_public_site_build.py' -v
python3 -m unittest discover -s tool/tests -p 'test_verify_public_site.py' -v
~~~

## Sponsor cards, paid links and an ad slot (built, switched off)

Marketing plan MKT-201, MKT-202 and MKT-301. The code is in
`tool/public_site_commercial.py`; entries go in
`public_site/content/commercial.json`, which ships empty. **None of this is on
the live site, and no released build has ever used it.**

A placement appears only when all of these hold:

1. the builder runs with `--enable sponsor_cards`, `--enable affiliate_links`
   or `--enable display_ads`;
2. the entry has the owner's dated approval and names the contract, affiliate
   program or consent review it rests on;
3. the page is published and has `"commercial_eligible": true` (no page has it
   today; only home, guide and roadmap pages can);
4. no published page still says there are no ads, sponsors or paid links. The
   live pages say exactly that, so their text must change, with the owner's
   approval, before anything can be enabled.

With no `--enable` flag the output is byte-for-byte the same as without this
code, even if the manifest is full of approved entries (a test checks this).

| Feature | What a reader sees | Limits the builder enforces |
|---|---|---|
| Sponsor card | A box after the page's own content: "Sponsored by NAME", a headline, one sentence, one link | One per page; education categories only; adult audience; start and end dates; banned wording; no query strings; never on the same page as an ad |
| Paid links | A section headed "Paid links" that begins with the commission disclosure | Separate from the source list; the page must already have a free or official source; link marked `rel="sponsored nofollow"` |
| Ad slot | One box labelled "Advertisement" | Named pages only; one per page; the footer of every page then says which pages load an ad script |

Things to know before enabling any of them:

- **Each has a switch in the app's feature registry** (`marketing.sponsor_cards`,
  `marketing.affiliate_links`, `marketing.display_ads`, all OFF). This site
  cannot read that registry, so turn the key on there first, with a reason, to
  keep one record of what is enabled. The build flag is what actually controls
  the pages.
- **To switch a feature off**, build without its flag and release. That takes
  minutes, not seconds; for anything urgent use the runbook's switch-off.
- **A sponsor's end date does not enforce itself.** A static page stays as
  built. The builder prints the end date; rebuild and release after it.
- **The ad slot cannot work under the current hosting policy, on purpose.**
  `firebase.public-site.json` allows no scripts, so the browser would block the
  ad loader. Google's AdSense guidance supports only a nonce-based policy,
  which static hosting cannot produce, so enabling ads means loosening the
  policy for the ad pages. That change is not written and needs its own review.
  The ad markup follows Google's published sample but **has never been run
  against a real AdSense account**.
- `tool/verify_public_site.py` fails on any script. Pass `--allow-ads` only for
  a release that enabled display ads on purpose.
- Paid links are not tracked. Payout reconciliation belongs to the business
  dashboard (MKT-204), which is not built.

## Outreach

Pages for educators and for press, a policy page for sponsors and ads, and
message templates: see `docs/marketing/OUTREACH_TOOLKIT.md`. The three pages
have been live since 2026-12-02, approved by the owner that day, and are linked
from the footer of every page. A change to their text needs the owner's
approval again, like any other page.

## What this does not do

- It takes no payments. The live site shows no ads, sponsors or paid links.
- The app's Feature Control Center does not control this site. Its off switch
  is at the host; see the runbook.
- The app's own `web/robots.txt` and `web/sitemap.xml` name only the app's
  address. The parked `SeoMetadataService` in the app is unchanged.
