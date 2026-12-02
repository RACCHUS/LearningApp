# Outreach toolkit (MKT-203)

Material for telling the right people about LearningApp, by hand. Nothing here
sends anything: there is no automation, no mailing list and no scheduled
posting, and none should be added without the owner's decision.

## What exists

| Asset | Where | State |
|---|---|---|
| Study roadmaps (CLEP College Algebra, CLEP Introductory Psychology) | https://learningapp-guides.web.app | Live |
| Page for educators, advisors and librarians | https://learningapp-guides.web.app/for-educators/ | Live since 2026-12-02; approved by the owner that day |
| Fact sheet for press and partners | https://learningapp-guides.web.app/press/ | Live since 2026-12-02; approved by the owner that day |
| Policy on sponsors, paid links and ads | https://learningapp-guides.web.app/paid-placement-policy/ | Live since 2026-12-02; approved by the owner that day |
| Print layout | `public_site/assets/site.css` (`@media print`) | Live since 2026-12-02. Not checked on paper |
| Message templates | this file | Ready to use |

The three pages are linked from the footer of every page, not from the main
navigation. Their text is in `public_site/content/pages.json`; changing it
needs the owner's approval again.

Not built, and why:

- **A contact address.** A fact sheet normally ends with one. The owner has not
  chosen a public address, so the live fact sheet has none. Adding one changes
  the page's text and needs the owner's approval.
- **Feedback collection.** It needs somewhere for replies to go (the same
  contact decision).
- **A share button.** The pages carry no scripts. The browser's own share and
  copy-link features work on every page.
- **Case studies and testimonials.** There are none, and none may be invented.

## Who to reach

People who advise adults on low-cost college credit, and who are asked for
resources often:

- adult-education and community-college advisors;
- public librarians who run career or college-prep help;
- workforce and career counselors;
- communities where people discuss CLEP and credit by exam, **only where
  sharing a resource is welcome under that community's rules**.

Do not approach schools about use with children, and do not approach anyone
whose only connection is that their address is public.

## Rules for every message

1. Send each message yourself, to one person or one community, and write it for
   them. No bulk sends.
2. Say who you are: the developer of LearningApp.
3. Lead with the one page that is useful to them, not with the app.
4. Claim only what the pages claim. No promises of passing, credit or results.
   LearningApp is not affiliated with College Board.
5. If a community's rules forbid self-promotion, do not post there.
6. One follow-up at most. No reply means no.

## Templates

Replace the bracketed parts. Keep them short.

### To an advisor or librarian

> Subject: A free CLEP College Algebra study roadmap you can hand to students
>
> Hello [name],
>
> I build LearningApp, a free study tool. I wrote a one-page roadmap for CLEP
> College Algebra that sets out the exam format and content outline from
> College Board's own page, and links to free study material:
> https://learningapp-guides.web.app/clep-college-algebra-study-roadmap/
>
> It prints cleanly, needs no account, and each fact links to its source with
> the date it was checked. There is a matching one for Introductory Psychology.
>
> If it is useful for [the people you advise], please share it. If something
> on it is wrong or out of date, I would like to know.
>
> [your name]

### To a community that allows resource posts

> I'm the developer of LearningApp, a free study tool. I put together a
> roadmap for CLEP [exam]: the official outline with weights, the format, how
> to find your gaps first, and free material (including the Modern States
> course College Board lists). Every fact links to its source.
> [link]
>
> It's free and there's no sign-up to read it. Corrections welcome.

### Reply when someone asks what LearningApp is

> It's a free web app for studying toward a goal. For the two CLEP exams it
> has lessons, practice and a timed practice exam. It isn't affiliated with
> College Board, and its readiness estimate is its own calculation, not an
> exam score.

## A two-minute demonstration

Record only if useful; the script works as a written walk-through too.

1. Open a roadmap page. Point at the outline, the sources and the check date.
2. Follow "Open CLEP College Algebra in LearningApp". Show the goal page
   without signing in.
3. Open one lesson and answer one practice question.
4. Return to the roadmap and open the College Board link.

Show the real product as it is. Do not stage results or scores.

## Measuring whether it worked

Until product analytics are released (analytics plan), the honest measures are
Search Console clicks to the roadmap pages and replies received. Do not add
tracking links or pixels to outreach messages.
