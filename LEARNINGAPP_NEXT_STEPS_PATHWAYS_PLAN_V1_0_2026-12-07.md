# LearningApp — Next steps: schools, programs, jobs, résumé and readiness checklists

## Plan — v1.0 (2026-12-07)

**Status:** NS-0 to NS-7 built and on. NS-0 to NS-3 since 2026-12-08: the readiness checklists (migration `20261213280000`), the *Getting the job* lesson (#583) and the résumé builder (#585, with its privacy-policy sentence in §2.3) ("Approve both", migration `20261213290000`). NS-4 to NS-7 since 2026-12-08 ("Yes for learner texts", migration `20261213340000`): résumé help from the app (#588, `learning.resume_from_app`); schools and programs from College Scorecard (#589, `content.schools_and_programs`; imported nationally, about 16 MB of database); paying for school (#590) and training & apprenticeships (#591), both behind `content.pathway_directory`. Engineering calls: the official Scorecard host refuses GitHub's runners (HTTP 403), so the one-time import ran from the official files staged on a draft release and checked against their pinned SHA-256; CareerOneStop's bulk downloads refuse automated access (HTTP 403, 2026-12-08), so nothing is imported from CareerOneStop and the occupation page links O*NET OnLine's lists and the official American Job Center finder. NS-8 (federal jobs from USAJOBS) and date reminders are built (§15, migration `20261213390000`). **Date reminders are on since 2026-12-10** (migration `20261213410000`): the owner approved the words and both privacy sentences (now in the privacy policy §2.1) and said "turn on reminders" (decisions 11–13). NS-8 stays off until the owner registers a free USAJOBS key (decision 7, setup in `docs/deployment/USAJOBS_FEDERAL_JOBS.md`). **Date tools** (§16, `learning.date_tools`, built in migration `20261213440000`, **turned on by `20261213450000`**): *Remind me* and *Add to calendar* next to checked dates (federal, Florida and every state's FAFSA date), repeating renewal reminders, and a calendar-only card for guests. The owner approved the words and the privacy changes and said "Can turn date tools on" (2026-12-10, decisions 14–16). **Every state's offices** (§17, `content.state_directory`, built in `20261213460000`, **turned on by `20261213470000`**): a device-only *Your state* picker and seven sections for each of the other 49 states and DC; the owner approved the words and said "turn it on" (2026-12-10). Engineering calls below are Claude's under the owner's delegation ("all your calls"). Learner-facing words, privacy text and turning any switch ON in production still need the owner's yes ([§11](#11-owner-decisions-needed)).

**What the owner asked (2026-12-07):** "three things we might not be aggregating that we might need to add to our plans: schools, colleges, programs, jobs, companies, scholarships, other things related to that. We probably should also have a resume builder and best tips to job search how to best get there. Might need thorough research for that. A resume builder. Checklist of things likely needed for a job, college, program and so on."

**Why:** The app is strong at studying and at saying honestly whether someone is ready. [CHOOSING_GOALS_AND_AFTER_LEARNING.md](docs/product/CHOOSING_GOALS_AND_AFTER_LEARNING.md) adds a reason for each goal and a finish line ("You're ready — what's next?"). This plan fills in what is behind that finish line: where to go next (school, program, apprenticeship, licence, job), how to pay for it, what to bring (checklists), how to show what you learned (résumé) and how to get through the door (job search).

**How it fits with what exists:** this plan **extends** step GJ-6 of the goal-journey plan ("Career job-ready kit") and feeds GJ-3 and GJ-5 (exam and licence finish lines). It reuses the career explorer, the CIP/SOC/O*NET taxonomy, the BLS demand import, the licence pathways and their checklist, the official-link directory, and the freshness labels and reports. It adds no fourth navigation destination. Its only addition to Learn is one small link on the zero state to *Put it to use* (§14, the owner's choice of 2026-12-09).

---

## 1. Summary of recommendations

1. **Import only what we may reuse, link to the rest.** Public-domain and open-licence data (College Scorecard, IPEDS, BLS, O*NET with its credit line, USAJOBS public data, CareerOneStop's downloadable certification and licence lists once their terms are confirmed) can be stored and shown. Anything else is a dated, checked **official link**.
2. **No scholarship database.** The largest free one (CareerOneStop's Scholarship Finder) is partly licensed from a commercial publisher, and listings change without notice. We keep a short hand-checked list of **public** aid (federal programs and the family's state), the free official finders as links, and the FTC's scam rules.
3. **No company profiles, ratings or job board.** No reusable source exists for employer reviews, and the one large US job-posting feed (NLx) is closed to apps like ours. We teach how to research an employer from official records and link to official job sites. Federal job listings from USAJOBS are an optional later slice.
4. **Schools and programs come from College Scorecard**, joined to the CIP codes we already hold, so an occupation in the career explorer can show "programs that lead here", with cost, completion and earnings, each marked with its release and check-by date.
5. **The résumé stays on the device.** It is never sent to our server, and it works for guests. It exports to PDF, Word (.docx), plain text and a JSON backup. It can suggest lines from what the learner finished in the app, and the learner edits them. There is no AI writing, and nothing claims a credential the learner did not enter.
6. **Readiness checklists are checked content.** Each item cites its official source and carries the freshness label, like any other fact. A checklist attaches to a goal. Ticking items is private, stays on the device and is never readiness evidence. The existing licence-pathway checklist is reused, not rebuilt.
7. **Job-search guidance is graded by evidence.** Each tip says how strong the evidence is (strong, moderate or common practice), cites its source and is re-checked on a schedule. It is built as a normal lesson, so interview questions get spaced practice like everything else.
8. **Zero cost:** bulk files and free public APIs only, and nothing paid. v1 needs no new accounts or keys.
9. **Minors:** teenagers (13–17, stated age) can use all of it except pay and earnings figures, which stay hidden for them (goal-journey decision 6). The job checklist gives them the federal youth-work rules. Children's profiles (under 13) get none of it, which keeps the legal latch untouched.

---

## 2. What already exists (reuse, don't duplicate)

| Piece | Where | How this plan uses it |
|---|---|---|
| CIP 2020 (2,809 nodes), SOC 2018 (1,447), O*NET 31.0 (1,016 occupations, job zones), CIP–SOC crosswalk (5,723) | [OFFICIAL_DATA_INGESTION.md](docs/taxonomy/OFFICIAL_DATA_INGESTION.md), `lib/services/taxonomy/official_taxonomy_sources.dart`, [CATALOG_GROWTH_AND_DEMAND_PLAN.md](docs/catalog/CATALOG_GROWTH_AND_DEMAND_PLAN.md) §1 | The join keys. Scorecard programs carry CIP codes, so they attach to fields and, through the crosswalk, to occupations |
| Career explorer and occupation detail | `lib/screens/taxonomy/taxonomy_explorer_screen.dart`, `occupation_detail_screen.dart`, `lib/widgets/taxonomy/career_crosswalk_sheet.dart`, `cip_detail_sheet.dart` | Gains "Programs that lead here", "Apprenticeship and training" links and "Licences in your state" |
| BLS 2025–35 projections (831 SOC rows), private | [P1_OFFICIAL_DEMAND_RUNBOOK.md](docs/catalog/P1_OFFICIAL_DEMAND_RUNBOOK.md), `tool/catalog_official_demand.py`, migration `20261012000001` | The importer pattern (source SHA, release, period, unit) for Scorecard. Showing pay and demand stays GJ-4's job |
| IPEDS completions importer (blocked on the official ZIP) | same runbook | Optional. Scorecard already carries the IPEDS fields we need |
| Official issuer and regulator links | `catalog_verified_destinations` ([P2_ISSUER_VERIFIED_DIRECTORY.md](docs/catalog/P2_ISSUER_VERIFIED_DIRECTORY.md)) | Official links for aid programs, finders and job sites use the same reviewed-link model, with the monthly link check |
| Florida licence pathways and their preparation checklist | `catalog_license_pathway_versions`, [P2H_LEARNER_FACING_PATHWAY_PREPARATION.md](docs/catalog/P2H_LEARNER_FACING_PATHWAY_PREPARATION.md), `lib/models/license_pathway_readiness.dart`, `lib/services/pathway_readiness_service.dart`, `lib/widgets/taxonomy/pathway_preparation_sheet.dart` | **The licence checklist already exists.** Its rules (self-report only, kept apart from knowledge readiness, stored on the device) become the rules for every checklist here |
| Goals and goal links | `learning_targets`, `catalog_destination_goal_links`, `lib/screens/targets/target_detail_screen.dart` ("Career & Labor Market Pathways") | Checklists and "what's next" attach to the goal page |
| Freshness: checks, labels, reports, review list | [CONTENT_FRESHNESS_FOR_LEARNERS.md](docs/product/CONTENT_FRESHNESS_FOR_LEARNERS.md), `record_content_check`, `get_content_freshness`, `lib/widgets/content/freshness_label.dart`, `report_content_out_of_date` | Every new fact uses these, with no new mechanism |
| Source candidate records | `data/research/sources/*.yaml`, `data/content_sources.json`, `tool/verify_research.py` | NS-0 adds one record per source in §3 with its rights state |
| Device-only precedents | avatar (`learning.avatar_customizer`, migration `20261115020000`), companion `learner_resource_store.dart`, licence checklist (SharedPreferences) | The résumé follows the avatar's pattern: a switch with no server storage at all |
| Delete my account | `lib/services/account/account_deletion_service.dart`, `local_account_data.dart` | Also clears the résumé and checklist ticks on that device |
| Age (stated birth year and month) | `private.manager_age_band` (migration `20261213070000`) | Hides pay and earnings figures for teens |

---

## 3. Data sources: licence, access, cadence and fit

Facts below were read from the publishers' pages on 2026-12-07 unless marked **to verify**. Several official sites (careeronestop.org, apprenticeship.gov, studentaid.gov, parts of ed.gov) refused automated reading that day. Their terms are taken from search results and are confirmed in NS-0 before anything is imported.

### 3.1 Schools, colleges and programs

| Source | Licence and terms | Access | Cadence | Fit |
|---|---|---|---|---|
| **College Scorecard** (US Dept. of Education) | A federal work, so US public domain (17 U.S.C. §105). Older data.gov entries label it CC0 ([data.gov](https://catalog.data.gov/dataset/college-scorecard); [federal open-licence guidance](https://resources.data.gov/open-licenses/)). No licence text on the Scorecard pages themselves: **to verify** on ed.gov's notices page | Bulk zips: most recent institution file (24 MB) and field-of-study file (34 MB). API at `api.data.gov/ed/collegescorecard/v1/schools`, key required, 1,000 requests an hour ([data page](https://collegescorecard.ed.gov/data/), [API docs](https://collegescorecard.ed.gov/data/api-documentation/)) | Several releases a year (2026: 23 Mar, 10 Jun, 15 Oct, 2 Nov) ([changelog](https://collegescorecard.ed.gov/data/changelog/)) | **Primary source for schools and programs.** Field-of-study rows are institution × credential level × 4-digit CIP, with debt at graduation and earnings 1, 5 and 7 years after. Institution rows have cost, completion rate and size. Includes non-degree schools ([changelog](https://collegescorecard.ed.gov/data/changelog/)). Use the **bulk files**, so no key is needed |
| **IPEDS** (NCES) | NCES says its site may be reproduced or used without permission ([NCES help](https://nces.ed.gov/help)). Citation recommended | Zipped CSV and Access files ([use the data](https://nces.ed.gov/ipeds/use-the-data)) | Yearly survey components | Optional. Scorecard already carries the IPEDS fields we need. The P1 IPEDS completions import stays as it is |
| **Credential Engine Registry** (CTDL) | Terms grant a licence to copy and share "for commercial or noncommercial purposes" ([terms](https://credentialengine.org/terms-of-use), updated 25 Nov 2026). Resolved 2026-12-10 ([§12](#12-open-questions) 4): reuse allowed, but credentialfinder.org showed a bot-check page in a real browser, so nothing links to it. **Skipped** (owner 2026-12-10, "Ok skip it"); revisit at the yearly re-check | Search, or download in CTDL JSON-LD ([registry](https://credentialengine.org/credential-registry/)). Not used in v1 | Continuous, publisher-driven | Later. Certificate and training programs that Scorecard lacks, when a provider has published them |
| **Eligible Training Provider List** (WIOA, DOL) | Resolved 2026-12-10 ([§12](#12-open-questions) 4): state lists differ in format and terms, so nothing is copied | The national [TrainingProviderResults.gov](https://www.trainingproviderresults.gov/) finder, linked with a fallback line | Yearly performance reports | *Training & apprenticeships* links the finder (`trainingproviderresults-gov.yaml`); the American Job Center link stays |

### 3.2 Jobs and occupations

| Source | Licence and terms | Access | Cadence | Fit |
|---|---|---|---|---|
| **O*NET 31.0** | CC BY 4.0. Credit O*NET and USDOL/ETA, link the licence, and mark any changes. "O*NET" is a trademark, used only as an adjective ([licence](https://www.onetcenter.org/license_db.html)) | Bulk files (already imported). Web Services need registration, are limited to 5 requests a second or 50,000 a day, and the data may not be altered ([terms](https://services.onetcenter.org/terms)) | Quarterly, main update in the third quarter ([database](https://www.onetcenter.org/database.html)) | Already in. Adds **tasks and skills** per occupation, used for "what the job involves" (GJ-6) and résumé keywords (NS-4). Credit line on every screen that shows O*NET text |
| **O*NET Interest Profiler** | CC BY-ND 4.0 for unchanged copies, or the O*NET Tools Developer Licence for changes, which requires validation ([tools licence](https://www.onetcenter.org/license_tools.html), [IP](https://www.onetcenter.org/IP.html)) | Embeddable Mini-IP widget, web version, API | — | **Link only** in v1. Embedding or adapting it is not worth the validation duty |
| **BLS OOH and OEWS** | Public domain, cite BLS. OOH photographs are copyrighted, so we don't use them ([copyright](https://www.bls.gov/opub/copyright-information.htm), [OOH FAQ](https://www.bls.gov/ooh/about/ooh-faqs.htm)) | OOH XML compilation (13 MB). OEWS Excel files. API v2: key, 500 queries a day ([API FAQ](https://www.bls.gov/developers/api_faqs.htm)) | OOH outlook yearly. OEWS yearly: May 2025 data out; May 2026 data due **8 Apr 2027** ([OEWS](https://www.bls.gov/oes/), [notice](https://www.bls.gov/oes/notices/2026/may-2026-estimates.htm)) | Pay and demand are **GJ-4's**. This plan only links the OOH page for "how to become one" |
| **USAJOBS** (OPM) | Public data under an open licence: may be copied, stored, adapted and redistributed. Attribution encouraged. No implied OPM endorsement ([terms](https://developer.usajobs.gov/guides/terms-of-service)) | REST API with a key and required headers ([auth](https://developer.usajobs.gov/guides/authentication)). Up to 500 rows a page ([limits](https://developer.usajobs.gov/guides/rate-limiting)) | Live | Optional **NS-8**: federal openings that match a career goal's job family. Needs a key registered by the owner (an account, so the owner decides) |
| **NLx job postings** (via CareerOneStop and NLx Research Hub) | The Research Hub is paused, and authorised uses exclude ongoing products ([data access](https://nlxresearchhub.org/data-access)) | Data-use agreement | — | **Not usable.** Link to CareerOneStop's Job Finder and the state job bank instead |
| **CareerOneStop Web API** | Free if a CareerOneStop icon and link sit prominently near the data. No registration or payment may stand in front of the data. The key must stay secret ([API page](https://www.careeronestop.org/Developers/WebAPI/web-api.aspx); terms PDF found by search). Described as open data under DOL's Open Data Policy: **to verify** | Bearer token | Varies by dataset | Not in v1. Bulk downloads (below) need no key |

### 3.3 Licences, certifications, apprenticeships

| Source | Licence and terms | Access | Cadence | Fit |
|---|---|---|---|---|
| **Florida licence pathways** (ours) | Built from Florida DBPR, Board of Nursing and others | `catalog_license_pathway_versions` | 180-day source window | Already live. Reused as the licence checklist |
| **CareerOneStop licensed occupations** (state data gathered by the Analyst Resource Center) | Listed on data.gov as a DOL dataset ([data.gov](https://catalog.data.gov/dataset/state-federal-licensed-occupations-data)). Licence **to verify** in NS-0 | Download, flat or tall. The readme recommends Access ([downloads](https://www.careeronestop.org/Developers/Data/occupational-licenses.aspx)) | About every 4 months (March, July, November) | "Licences in your state" on an occupation: name, agency and official link. A full pathway is still built by hand, as in P2 |
| **CareerOneStop certifications** | data.gov DOL dataset ([data.gov](https://catalog.data.gov/dataset/national-certifications-data)). Licence **to verify** | Excel, with O*NET and NAICS codes ([downloads](https://www.careeronestop.org/Developers/Data/certifications.aspx)). Latest file seen: July 2025 | Periodic | Certifications linked to an occupation, through the O*NET code. Feeds catalog intake and is **not** auto-published (catalog plan rule: a list entry is not a verified requirement) |
| **Apprenticeship.gov** (RAPIDS) | Aggregate dashboards are public. Individual records are restricted ([data.gov RAPIDS](https://catalog.data.gov/dataset/registered-apprenticeship-partners-information-database-system-rapids-dataset)) | No public API found. Dashboard downloads ([dashboard](https://www.apprenticeship.gov/data-and-statistics/apprentices-by-state-dashboard)) | Monthly map refresh | **Link only**: the Apprenticeship Job Finder, plus the state apprenticeship office from CareerOneStop. Not every state reports to RAPIDS (New York, for one) |
| **American Job Centers** | CareerOneStop download (licence **to verify**) | Excel ([AJC downloads](https://www.careeronestop.org/Developers/Data/comprehensive-and-affiliate-american-job-centers.aspx)) | Twice a year | "Free help near you": WIOA training funds, résumé help, workshops. Lookup by state or ZIP **on the device**, so no location is sent |

### 3.4 Scholarships and financial aid

| Source | Reuse | Decision |
|---|---|---|
| **CareerOneStop Scholarship Finder** (9,500+ awards) | Part of the data is **licensed from Gale (Cengage)**, and sponsors change deadlines without notice ([finder help](https://www.careeronestop.org/Toolkit/Training/scholarship-finder-help.aspx)). No API was found | **Link only.** Never copied |
| Commercial scholarship sites | Proprietary | **Never** copied or scraped |
| **Federal aid** (Pell Grant, FSEOG, Federal Work-Study, federal loans) and the FAFSA | Federal works, so public domain; confirmed in a browser 2026-12-10 (`studentaid-gov.yaml`, `verified`) | **Hand-written short entries**, each with its official link and a check-by date (V3) |
| **State aid** (the family's state first) | State terms vary. Florida public records are generally reusable: **to verify** per state | Hand-written, one state at a time ([§11](#11-owner-decisions-needed), decision 4) |
| **FAFSA dates** | — | The 2027–28 FAFSA opened on **23 Sep 2026**, the earliest launch yet ([NASFAA](https://www.nasfaa.org/news-item/39879/FSA_Officially_Launches_2027-28_FAFSA), [news report](https://www.iheart.com/content/2026-09-23-fafsa-forms-release-earlier-than-usual/)). The federal deadline is **30 Jun 2028** (11:59 p.m. Central), and Florida's is **15 May 2027**, both confirmed on studentaid.gov's deadlines page on 2026-12-10 and offered as dates (§16). Class V3, check-by is the next cycle's opening |
| **Scam rules** | FTC consumer pages, federal works | "Never pay to apply for a scholarship"; no one can guarantee one; the FAFSA is always free; never share your FSA ID ([FTC](https://consumer.ftc.gov/articles/how-avoid-scholarship-and-financial-aid-scams)) |

### 3.5 Companies and employers

| Source | Licence | Decision |
|---|---|---|
| Employer reviews and ratings (Glassdoor, Indeed, LinkedIn) | Proprietary; scraping is barred by their terms | **Never** |
| **SEC EDGAR** | Public information, cite the SEC. No key; 10 requests a second; a declared User-Agent; no CORS ([EDGAR APIs](https://www.sec.gov/search-filings/edgar-application-programming-interfaces), [fair access](https://www.sec.gov/os/accessing-edgar-data)) | **Link only** in the "research an employer" lesson (filings of public companies) |
| State business registries (e.g. Florida Sunbiz) | State public records | Link only, to check a company is real |
| **Wikidata** | CC0 ([licensing](https://www.wikidata.org/wiki/Wikidata:Licensing)) | Not needed in v1. Candidate if we ever need employer identity (name, website) |
| Census County Business Patterns | Key required; must not imply Census endorsement ([terms](https://www.census.gov/data/developers/about/terms-of-service.html)) | Not needed. Area counts don't help one learner |

**Why no company catalogue:** a list of employers would need ratings or openings to be useful, and neither has a reusable free source. The honest, useful version is teaching how to check an employer (official registration, public filings, scam signs) and linking to official job sites.

---

## 4. Pathway catalogue (NS-5, NS-6, NS-7)

### 4.1 Where it shows

Nothing goes on Learn. In **Library → Discover**, one new **Next steps** group holds four entries: **Schools & programs**, **Paying for school**, **Training & apprenticeships** and **Getting the job** (the guide, §6). Each is hidden while its switch is off. The occupation page in the career explorer gains three sections: **Programs that lead here**, **Training & apprenticeships** and **Licences**. The goal page's finish line (GJ-3, GJ-5, GJ-6) links into the same places. `docs/ui/library.md` §5.4 changes in the same PR as the code.

### 4.2 Schools & programs (Scorecard)

- **Import:** a new `tool/catalog_scorecard.py` follows the P1 importer exactly: official URL only, SHA-256 of the zip, release date, metric period, private staging tables, service-role writes, `--validate` before `--import`, and a one-time guarded workflow.
- **What is stored:** for each program row, the institution (UNITID, name, city, state, official website), credential level, 4-digit CIP, and the published cost, completion, median debt and earnings fields with their cohort years. **Suppressed values stay null and say so** (the `verify_research.py` rule "unknown is null, never zero").
- **Size, against the free tier:** the field-of-study zip is 34 MB compressed. NS-5 measures the loaded size first and imports nationally only if it stays under 40 MB of database. Otherwise it imports the family's state(s) and links everything else to the Scorecard site. That is an engineering call, recorded in the PR.
- **Joins:** CIP 4-digit → our CIP nodes → the CIP–SOC crosswalk → occupation. "Programs that lead here" says plainly that the link is the federal crosswalk's: "These programs teach this field. Federal data links the field to this job. It is not a guarantee of the job."
- **Learner view:** one card per program: school, place, credential, typical cost, completion rate and, for adults only, earnings. Each card has the freshness label ("From College Scorecard, released 2 Nov 2026. Check by: the next release.") and the official school link. The learner can filter by state and sort by name; there is **no ranking** by "best".
- **Freshness:** class *yearly data*. Each release writes one `record_content_check` per import (checker `automatic`, "comparison with the College Scorecard release"). The daily job raises it when the check-by date passes.
- **Credit:** "Data: U.S. Department of Education, College Scorecard" under every card.

### 4.3 Paying for school

- A short list of **public** aid only: federal grants, work-study and loans; the FAFSA (dates, what you need, that it is free); the family's state programs. Each entry is a dated V3 fact with its official link, the freshness label and the report button.
- Links out to the free finders: CareerOneStop Scholarship Finder, the learner's school's financial aid office, and the state aid agency.
- The **scam rules** box (FTC), always shown.
- No private scholarship listings, no ranking, no "you qualify".

### 4.4 Training & apprenticeships

- For an occupation: the Apprenticeship Job Finder (link), the state apprenticeship office, American Job Centers near a state or ZIP the learner types (looked up on the device from the downloaded list), the OOH "How to become one" page, and certifications linked by O*NET code (from the CareerOneStop list once its terms are confirmed, labelled "listed by CareerOneStop; requirements not checked by us").
- ETPL: settled 2026-12-10, the national TrainingProviderResults.gov finder is linked; nothing is copied from state lists. Credential Engine: reuse allowed, but not linked while credentialfinder.org shows a bot-check page.

### 4.5 Licences

Already built for Florida (P2). NS-7 adds "Licences in your state" from the CareerOneStop licence list: name, agency and official link only, labelled as a list, not a requirement check. Building a new pathway stays the P2 hand process.

---

## 5. Résumé builder (NS-3, NS-4)

### 5.1 What a good résumé needs, and how the builder helps

| Need | Evidence | What the builder does |
|---|---|---|
| **No spelling errors** | In a vignette study with 445 recruiters, two errors cut the chance of an interview by 7.3 percentage points and five errors by 18.5 ([Sterkens et al. 2023, PLOS ONE](https://doi.org/10.1371/journal.pone.0283280)). **Moderate**: a hypothetical study, not field data | Uses the browser's spellcheck in every field. Before export, a short list: dates consistent, no empty sections, contact details present |
| **Skills shown with examples, not just listed** | Employers look on résumés for teamwork (85%), problem-solving and communication, and "want to see examples" (NACE Job Outlook 2026 Spring Update, 185 employers, Feb–Mar 2026; [NACE](https://naceweb.org/talent-acquisition/candidate-selection/the-key-skills-employers-seek-on-college-students-resumes)). 70% use skills-based hiring for entry-level hires (Job Outlook 2026, 183 employers, Aug–Sep 2025; [press release](https://naceweb.org/about-us/press/2026/skills-based-hiring-grows-but-college-students-dont-fully-understand-it)). *Corrected 2026-12-08 (NS-2): the earlier per-attribute figures (88.3%, 81.0%, 77.1%, 73.7%) appear only in a chart image and could not be read; NACE's own text gives teamwork as 85%. "More than half" referred to employers citing 10+ skills, not to wanting examples.* **Moderate**: what employers say | Each experience line prompts "What did you do, and what came of it?" |
| **Readable by the employer's software** | More than 90% of employers use a system to filter or rank applicants, and "negative" filters (no degree, a six-month gap) screen people out ([Hidden Workers, HBS and Accenture 2021](https://hbswk.hbs.edu/item/how-to-tap-the-talent-automated-hr-platforms-miss)). The popular "75% are rejected by software" claim has no credible primary source ([summary](https://itbrief.co.uk/story/study-reveals-ats-rarely-auto-rejects-cvs-debunks-75-myth); vendor-run survey, **weak**). University career centres advise one column, no graphics, standard section names, Word or PDF ([MIT CAPD](https://capd.mit.edu/resources/make-your-resume-ats-friendly/), [UVU](https://www.uvu.edu/career-internship/docs/career-services/creating-ats-friendly-resumes.pdf), [UCI](https://career.uci.edu/wp-content/uploads/2025/03/2025-Mastering-ATS-Career-Guide-8.5x11.pdf)). **Common practice** | One template only: single column, standard headings (Contact, Summary, Experience, Education, Skills, Certifications and licences), real text, no tables, images or text boxes, contact details in the body (not a page header). Reminds learners to state the posting's minimum requirements plainly |
| **Fits the posting** | Search quality predicts both getting a job and a good job; sheer volume does not predict job quality ([Van Hooft et al. 2021, J. Applied Psychology](https://carlsonschool-d8.prd.umn.edu/sites/carlsonschool.umn.edu/files/2021-06/VanHooftKammeyerMuellerWanbergKanferBasbug_JAP%202021.pdf)). **Moderate** (meta-analysis of correlations) | **Compare with a job ad** (NS-4): paste an ad, and the app shows which of its words appear in the résumé. On the device only; the ad is not stored unless the learner saves it |
| **Federal jobs: two pages at most** | OPM's Merit Hiring Plan: federal résumés on USAJOBS are limited to two pages, enforced since 27 Sep 2025 ([OPM guidance](https://www.opm.gov/policy-data-oversight/hiring-information/merit-hiring-plan-resources/agency-guidance-on-the-two-page-limit-on-resume-length), [USAJOBS help](https://help.usajobs.gov/faq/application/documents/resume/page-limit)). **Official rule**, V3 | A "federal job" option that warns past two pages |

### 5.2 Building it from what the learner did in the app (NS-4)

- **Suggestions only, edited by the learner.** The builder offers lines and the learner accepts, edits or ignores each one. Nothing is added silently.
- **Only claims the app can back, in honest words.** For example: "Studied College Algebra with LearningApp (CLEP preparation): 60 topics practised" or "Completed the LearningApp Excel course, including a checked practice workbook." Never "certified", "passed" or "mastered", and never a credential. A course is not a credential (catalog plan §2).
- **Exams and licences are typed by the learner.** "I passed" is a self-report and stays one (goal-journey plan). The builder never fills it in.
- **Skills words from O*NET:** for a career goal, the occupation's O*NET skills and tasks are shown as a list of words the learner may use **if they are true**. Credit line: "Includes information from O*NET 31.0 by USDOL/ETA, used under CC BY 4.0."
- **No AI writing.** Paid AI is off (BYOK latch). Any future AI help would be a separate, switched plan.

### 5.3 Formats and export

| Format | How | Why |
|---|---|---|
| PDF | Built on the device with the `pdf` package (Apache-2.0, pub.dev [licence](https://pub.dev/packages/pdf/license)), a new dependency whose notice joins the app's licences page | The usual upload format |
| Word (.docx) | Built on the device with the `archive` package already in `pubspec.yaml` (MIT), writing minimal WordprocessingML. No new dependency | Many systems and recruiters ask for Word. Learners can keep editing it |
| Plain text | Copy to clipboard | For application forms that want pasted text |
| JSON backup | [JSON Resume](https://jsonresume.org/schema) schema 1.11 (MIT), export and import | The only way to move a device-only résumé to another device; also readable by other tools |

Export runs in the browser and downloads a file. Nothing is uploaded.

### 5.4 Privacy (résumés are personal data)

| Question | Decision |
|---|---|
| Where is it stored? | **On this device only**, in the browser's storage (a Hive box, as the avatar and companion lists are). **No server table, no RPC, no sync.** A pgTAP test asserts that no résumé table or function exists, so the "server gate" is that nothing reaches the server at all |
| Who can see it? | Anyone using the same browser profile. The screen says so: "Saved in this browser only. Anyone who uses this browser can open it." Web storage encryption with a key kept in the same browser would not protect it, so we don't claim it does |
| Deleting it | **Delete my résumé** (one tap, with a confirmation) clears it from the device. **Delete my account** also clears it on that device. Signing out keeps it, with the shared-device line shown at sign-out if a résumé exists |
| Guests | Yes, because nothing is sent |
| Teenagers (13–17, stated age) | Yes. Teen tips: no home address (city and state are enough), no date of birth, school activities count as experience, plus the federal youth-work rules (§7.1) |
| Children's profiles (under 13) | **Not shown**, whether the latch is on or off. It needs no change to the children's-profiles plan |
| Fields we don't offer | Photo, date of birth, marital status, Social Security number. A typed nine-digit number shaped like an SSN gets a warning |
| Analytics | **None** in v1: no event and no content. If counts are wanted later, they use an existing kind of the analytics notice, and the notice stays at `kinds-2026-12-05` |
| Privacy policy | One sentence in §2.3 ("Information kept strictly on-device"). Learner-facing privacy text, approved by the owner 2026-12-08 and added |

---

## 6. Job-search guidance (NS-2)

### 6.1 Form

A bundled lesson, **Getting the job**, in the existing lesson format, so it has the freshness fields (FR-2), the footer label and the report button. Practice questions go through normal spaced review: interview questions to rehearse, scam spotting, matching a skill to an example. It shows in Library → Next steps and on a career goal's finish line, and a learner can start it as a context like any lesson. Each tip carries an evidence label, as the Manager-mode doc does: **strong** (meta-analysis or large experiment), **moderate** (single study or employer survey), **common practice** (advice without good research).

### 6.2 What it says, and why

| Tip | Evidence | Strength |
|---|---|---|
| Learning job-search skills **and** keeping motivation up both matter. Programs that taught skills, self-presentation, self-belief, being proactive, goal setting and getting support worked; overall they raised the odds of a job 2.67 times, and helped only when they built both skills and motivation | Liu, Huang & Wang 2014, *Psychological Bulletin* 140(4):1009–1041, meta-analysis of 47 experimental or quasi-experimental evaluations ([PubMed abstract](https://pubmed.ncbi.nlm.nih.gov/24588365/)) | Strong |
| Search **well**, not just a lot: plan, tailor and keep track. Effort alone is weakly linked to offers (r<sub>c</sub> = .14) and doesn't predict job quality; search quality went with interviews, offers, employment and job quality (r<sub>c</sub> .16–.22) | Van Hooft et al. 2021, *J. Applied Psychology* 106(5):674–713, 378 samples, N = 165,933 ([pdf](https://carlsonschool-d8.prd.umn.edu/sites/carlsonschool.umn.edu/files/2021-06/VanHooftKammeyerMuellerWanbergKanferBasbug_JAP%202021.pdf), full text read) | Moderate: a meta-analysis of correlations, and only 3–10 studies measured search quality (corrected from "Strong", 2026-12-08) |
| **Tell people you know**, including acquaintances. Referred applicants were more likely to be hired and less likely to quit. In LinkedIn experiments with over 20 million people, moderately weak ties (measured by mutual connections) led to the most job changes in more digital industries; strong ties helped more in less digital ones | Burks et al. 2015, *QJE* 130(2):805–839 ([doi](https://doi.org/10.1093/qje/qjv010)); Rajkumar et al. 2022, *Science* 377:1304–1310 ([PubMed](https://pubmed.ncbi.nlm.nih.gov/36107999/)) | Strong |
| **Searching online helps**: unemployed young adults (NLSY97) who searched online found work about 25% faster (US, 2005–08) | Kuhn & Mansour 2014, *Economic Journal* 124(581):1213–1233 ([doi](https://doi.org/10.1111/ecoj.12119); full text of IZA DP 5955 read) | Moderate |
| **Proofread**: errors cost interviews | Sterkens et al. 2023 (§5.1) | Moderate |
| **Show skills with examples** | NACE Job Outlook 2026 (§5.1) | Moderate |
| **Prepare stories for structured questions.** Structured interviews predict job performance best among common methods, so employers use them more. Practising (study groups, role play) went with higher interview scores | Sackett et al. 2022, *J. Applied Psychology* 107(11):2040–2068 ([PubMed abstract](https://pubmed.ncbi.nlm.nih.gov/34968080/); r = .42 from the [SIOP summary](https://www.siop.org/tip-article/is-cognitive-ability-the-best-predictor-of-job-performance)); Maurer et al. 2001, *J. Applied Psychology* 86(4):709–717 (213 police and fire promotion candidates; [PubMed abstract](https://pubmed.ncbi.nlm.nih.gov/11519654/)) | Strong / moderate. The STAR answer shape is common practice |
| **Meet the stated minimums in plain words.** More than 90% of employers filter or rank applicants with software (94% middle-skills, 92% high-skills); 48% filtered middle-skills applicants with a gap over six months; 88–94% believe they turn away qualified people who don't match the exact criteria | Hidden Workers 2021 (§5.1; full report read: 2,275 executives and 8,720 workers, US, UK, Germany) | Moderate |
| **Building skills pays off more slowly than job-search help**: training programs' gains grow two to three years after they end | Card, Kluve & Weber 2018, *JEEA* 16(3):894–931 ([NBER](https://www.nber.org/papers/w21431)) | Strong. Honest framing for the app's own value |
| **Never pay to get a job.** Fake cheques, reshipping and up-front "placement fees" are scams | FTC ([job scams](https://consumer.ftc.gov/articles/job-scams)) | Official |
| **Background checks need your written permission**, and you get a copy before a rejection based on one | FTC ([employer background checks](https://consumer.ftc.gov/articles/employer-background-checks-and-your-rights)) | Official (FCRA) |
| **Follow up and say thank you** | No good research found | Common practice. Said as such |
| **Free help exists**: about 2,300 American Job Centers help people search for jobs and find training; some services have eligibility rules | [DOL](https://www.dol.gov/agencies/eta/american-job-centers) (CareerOneStop refused automated reading; "résumé help, workshops, WIOA training funds" are not stated on the DOL pages, so not used) | Official |

**NS-2 source check (2026-12-08):** full text read for Van Hooft 2021, Kuhn & Mansour (IZA DP 5955), Burks et al. (IZA DP 7382), Card et al. (NBER w21431), Sterkens 2023, Hidden Workers 2021 and the OPM guidance; PubMed abstracts for Liu 2014, Rajkumar 2022, Sackett 2022 and Maurer 2001 (no open full text); the official FTC, DOL and NACE pages. Corrections are marked in the rows above and in §5.1. Sterkens: recruiters read errors as lower interpersonal skills, conscientiousness and mental ability (not agreeableness). The lesson is `content/gated_lessons/getting_the_job.json`; the independent review (D-16) is in `content/gated_lessons/reviews/`.

### 6.3 Keeping it current

| Claim type | Freshness class | Re-check |
|---|---|---|
| Research findings | V1 (24 months) | Search for newer meta-analyses; record a check even when nothing changes |
| Official rules (FTC, FCRA, OPM two-page limit, USAJOBS) | V3 | When the source changes, at the latest yearly; the links are in the monthly link check |
| Employer surveys (NACE) | Yearly data | Each new Job Outlook |

---

## 7. Readiness checklists (NS-1)

### 7.1 What a checklist holds

Each checklist is a **template**: content we author, check and version, never personal. A template is a list of items, each with what to bring or do, why, the official source link, and optional "only if" conditions (age under 18, federal job, applying to college). The draft items below come from official pages read on 2026-12-07. Items marked **to verify** are checked before publishing.

| Checklist | Items (draft) | Sources |
|---|---|---|
| **Starting a job** | Proof of identity and permission to work: one List A document, or one List B plus one List C. The employer checks them within 3 business days of the first paid day. References (common practice). Your rights on background checks. If under 18: hour limits at 14–15 (3 hours on a school day, 18 a school week, 7 a.m.–7 p.m., to 9 p.m. 1 June–Labor Day); at 16–17 any hours, but no jobs declared hazardous. A licence, if the job needs one (→ licences). State work-permit rules: **to verify** per state | [USCIS acceptable documents](https://www.uscis.gov/i-9-central/form-i-9-acceptable-documents), [Section 2 timing](https://www.uscis.gov/i-9-central/complete-correct-form-i-9/completing-section-2-employer-review-and-attestation), [DOL YouthRules 14–15](https://www.dol.gov/agencies/whd/youthrules/young-workers/non-ag-14-15), [16–17](https://www.dol.gov/agencies/whd/youthrules/young-workers/non-ag-16-17), FTC |
| **Applying for a job** | Résumé (→ builder), the posting saved, minimum requirements met in plain words, references asked first, interview practice (→ guide), the employer checked as real, scam signs checked | §5, §6, FTC |
| **Applying to college** (first-year) | Transcript (sent by the counsellor), activities list, test scores where the college asks (many are test-optional), recommendations (each college sets its own), essays (optional or required per college), parent or guardian information, the application fee or a fee waiver (**to verify**), each college's deadline (learner enters), the FAFSA, the state aid application | [Common App first-year](https://www.commonapp.org/apply/first-year-students), studentaid.gov (confirmed 2026-12-10) |
| **FAFSA** | An FSA ID for the student and each contributor (never shared); tax information; the school list; the deadlines. The 2027–28 form opened 23 Sep 2026; the deadlines are offered as dates (§16) | studentaid.gov (confirmed 2026-12-10), FTC |
| **A scholarship** | Its official page saved, eligibility read, essay, recommendations, transcript, deadline (learner enters), never pay a fee | FTC, the sponsor's page |
| **A training program or apprenticeship** | Eligibility (age: registered apprentices must be at least 16, confirmed at [29 CFR 29.5(b)(10)](https://www.ecfr.gov/current/title-29/subtitle-A/part-29/section-29.5) on 2026-12-10; eCFR showed pending changes to part 29, so the yearly re-check reads it again), a diploma or GED where the sponsor asks (the rule leaves entry requirements to each sponsor, confirmed the same day), any entry test, how to pay (an American Job Center for WIOA funds), the application | DOL, eCFR |
| **A professional licence** | **Reuse** the existing pathway checklist (P2h) where a pathway exists. Otherwise the agency's official link and the general steps | P2 pathways |

### 7.2 How a checklist attaches to a goal

- A goal's type and reason pick the suggested checklists: a career goal → *Applying for a job* and *Starting a job*; a goal with reason "School or college credit" → *Applying to college* and *FAFSA*; a licence goal → its pathway checklist. The learner can add or remove any checklist on the goal page. Nothing is added to Learn.
- **Ticks and personal dates stay on the device**, keyed by goal, like the P2h checklist (`PathwayReadinessService`). Guests can use it. No new personal table in v1.
- **Never readiness evidence.** Ticks are shown apart from knowledge readiness and never move it (the P2h rule).
- **No nagging.** Nothing reminds a learner unless they ask. Personal deadlines show on the goal page; since 2026-12-10 a learner may also add a date to *Dates to remember* (§15.2, opt-in, behind the study-reminders switch) and, with the date tools on, tap *Remind me* or *Add to calendar* next to a checked date (§16). No reminder is ever added for them.

### 7.3 How checklists are checked and dated

- Templates live in the database as versioned content (`readiness_checklist_versions`, public read of published versions only, service-role writes), in the same shape as the licence pathways. Each template version has a source edition, item sources and a freshness class: **V3** when any item states a rule or a date, V1 otherwise.
- Checks go through `record_content_check`. The label shows on the checklist (current, overdue, could not confirm) and the report button sits in its details (FR-5, FR-6). FR-1's item kinds gain `readiness_checklist`, `aid_program` and `pathway_link` in an additive migration.
- **Overdue stays visible** with its note (freshness decision 2). The licence pathways follow the same rule since migration `20261213240000` ([§12](#12-open-questions), question 6).
- Every official link joins the monthly link check (`tool/check_official_links.py`).
- A CI guard (extending `tool/verify_content_freshness.py`) fails a template without a source, a class or a check-by date.

---

## 8. Switches (FLAG-010)

All default **OFF**, are added to `lib/models/governance/site_feature_keys.dart` and the reviewed `private.site_feature_controls` seed, and are covered by `tool/verify_feature_registry.py`.

| Key | Covers | Real server gate | Risk and cost | OFF fallback |
|---|---|---|---|---|
| `learning.readiness_checklists` | NS-1 | `get_readiness_checklists` calls `private.site_feature_enabled(...)` and returns nothing while off | Low. Read-only public content | Goal page as today; the P2h licence checklist unchanged |
| `learning.job_search_guide` | NS-2 | The lesson's catalog row is published only when on; the read RPC checks the switch | Low | Hidden in Library |
| `learning.resume_builder` | NS-3 | **Nothing to gate on the server**, by design: no table, no RPC. pgTAP asserts that none exists. Client check only, the same as the avatar precedent | Low privacy risk (device-only); no cost | Entry hidden. A résumé already saved stays on the device and can still be deleted from Settings |
| `learning.resume_from_app` | NS-4 | **Nothing to gate on the server**: the O*NET words ship with the app and are searched on the device, the job ad is compared in memory, and the study lines use reads the app already makes. Client check only, and only where the résumé builder shows | Low; no cost (a 583 KB file, read only when the card opens) | The three cards are hidden; the builder is as in NS-3 |
| `content.schools_and_programs` | NS-5 | `get_programs_for_occupation` and `search_programs` check the switch; the staging tables are private | Database size: about 17 MB for the national import (measured in NS-5, under the 40 MB limit); no request cost | Occupation page as today |
| `content.pathway_directory` | NS-6, NS-7 (aid, training, apprenticeship, licence lists) | `get_pathway_directory` checks the switch | Low | Hidden |
| `learning.put_it_to_use` | NS-9 | `get_pathway_directory` returns the `jobs`, `school`, `licences`, `business` and `hobbies` topics only while it is on (and only while `content.pathway_directory` is). The rest is links to what exists, gated where it lives | Low; no cost (links and a copyable prompt; nothing is sent to an AI) | No page, no Learn link, no Library row or search result, no Help topic; Library keeps its Next steps list |
| `learning.learned_items` | NS-10 | `save_learned_item` needs the switch, a signed-in account (not a guest's anonymous sign-in) and not a child's profile; `delete_learned_item` needs only sign-in, so the learner can always remove what they gave us; the table is owner-read-only and has no direct writes | Low privacy risk (titles of what someone learned, at most 50 rows each, removed with the account); no cost | List hidden; saved rows kept until deleted |
| `content.federal_jobs` | NS-8 | The `usajobs-search` Edge Function reads the public switch snapshot on every call and refuses (503) while off, before USAJOBS is contacted; the key is a server secret | Needs the owner's free key; free calls; answers cached 30 minutes per function instance; nothing stored | Section hidden; the occupation page as before |
| `learning.deadline_reminders` | Date reminders (§15.2) | `save_deadline_reminder` needs this switch **and** `learning.study_reminders`, an account (not a guest) and not a child's profile; `claim_due_deadline_reminders` sends nothing unless both are on; `delete_deadline_reminder` always works; owner-read-only table, no direct writes | Low privacy risk (a short title and a date, at most 20, removed 30 days after the date and with the account); no cost (the existing push sender) | Section hidden; saved dates kept until deleted or expired, nothing sent |

Each gated RPC gets a pgTAP test that it refuses while off, for anon, guest and signed-in callers, and that the off path makes no write. Each is walked as a guest and signed in before its switch is turned on.

---

## 9. Phases and slices

One plan, built in batches; each batch is one PR, plus its guarded deploy where it has a migration.

| Step | What | Size | Depends on |
|---|---|---|---|
| **NS-0** ✅ | Source records: one `data/research/sources/*.yaml` per source in §3 with its rights state. Confirm every **to verify** in §3 in a real browser, including CareerOneStop's download licence, studentaid.gov reuse, the Credential Engine API, ETPL, and the Scorecard notice | S | — |
| **NS-1** ✅ (on 2026-12-08) | Checklist templates (table, RPC, switch), the first six templates in §7.1 checked against their sources, goal-page attachment, ticks on the device, freshness kinds, CI guard. UI rules in `docs/ui/` in the same PR | M | NS-0 for the aid items |
| **NS-2** ✅ (on 2026-12-08) | *Getting the job* lesson with evidence labels and practice items, full-text read of each paper, independent review (D-16) | M | — |
| **NS-3** ✅ (on 2026-12-08) | Résumé builder: device storage, one ATS-safe template, PDF, DOCX, text and JSON export and import, delete, shared-device notice, teen tips, hidden for children's profiles, the pgTAP "no server storage" test. Privacy policy sentence (owner's yes) | M–L | — |
| **NS-4** ✅ (on) | From the app: suggested lines from finished courses and readiness; O*NET skill words with the credit line; job-ad comparison on the device | M | NS-3; GJ-2 (goal reason) helps but isn't required |
| **NS-5** ✅ (on) | College Scorecard import (measure size first), "Programs that lead here", Library entry, freshness and credit | L | NS-0 |
| **NS-6** ✅ (on) | Paying for school: federal aid entries, the FAFSA, the family's state, finder links, scam box | S–M | NS-0; owner decision 4 |
| **NS-7** ✅ (on) | Training, apprenticeships, American Job Centers (lookup on the device), certification and licence lists | M | NS-0 |
| **NS-8** ✅ (built, off) | Federal jobs from USAJOBS on the occupation page (§15.1) | M | Owner registers a key; owner's yes on the words |
| **NS-9** ✅ (on 2026-12-10) | *Put it to use*: one page for after learning, six sections, ten new checked directory sections, a fallback line under every link, the AI hand-off (§14) | M | NS-1 to NS-7 |
| **NS-10** ✅ (on 2026-12-10) | *What I've learned*: the learner's own list, account or browser, feeding the page order, the AI words and the résumé (§14) | S–M | NS-9 |

**Recommended order:** NS-0 → NS-1 and NS-2 together → NS-3 → NS-4 → NS-5 → NS-6 → NS-7. Checklists and the guide are cheap, they are checked content, and they serve every goal. The résumé comes next because it uses what learners already finished. The big import comes last because it is the largest and needs NS-0's terms.

**Not in this plan:** AI writing, cover-letter generation, application tracking on a server, employer accounts, paid listings, private scholarship listings, company ratings, job-board scraping, and anything for children's profiles.

---

## 10. Cost (must be zero)

| Item | Cost |
|---|---|
| Scorecard, O*NET, BLS and CareerOneStop bulk files | Free, no key |
| Database growth | Inside the free tier. NS-5 measures it first and falls back to a state-only import above 40 MB |
| PDF and DOCX export | On the device. `pdf` is free (Apache-2.0); `archive` is already in use |
| USAJOBS (NS-8 only) | Free key; free Edge Function calls inside the free tier |
| AI | None |
| Accounts to create | None for v1. NS-8 needs a USAJOBS key that the owner registers |

---

## 11. Owner decisions needed

| # | Decision | Recommendation |
|---|---|---|
| 1 | Approve the scope, and the "link, don't copy" rule for scholarships, companies and job listings | Yes. The rights and scam risks are real, and the links still serve learners |
| 2 | The privacy policy sentence for the device-only résumé (§5.4) | Approve the wording when NS-3 is ready |
| 3 | Teenagers (13–17) get the résumé builder, checklists and guide, without pay or earnings figures | Yes. First jobs and college applications are teen-age needs |
| 4 | Which state(s) "Paying for school" and state-specific rules cover first | Florida first (the licence pathways are Florida), then any state a family member names |
| 5 | Learner-facing names and texts: "Next steps", "Schools & programs", "Paying for school", "Training & apprenticeships", "Getting the job", "Résumé", and each checklist and lesson text | Approve per batch, as with earlier plans |
| 6 | Turning each switch on in production | After each is walked as a guest and signed in |
| 7 | Build NS-8 (USAJOBS listings) at all | **Decided 2026-12-10: build it, switch off.** The owner has no USAJOBS key yet and will register one later; until then it stays off |
| 8 | The words of *Put it to use* and *What I've learned* (`lib/models/put_to_use/put_to_use_texts.dart`, the Help topic, the ten directory sections in `content/pathways/pathway_directory.json`) | Approve, then turn on **Approved 2026-12-10.** |
| 9 | The privacy policy sentence for *What I've learned* (§14.4) | Approve the wording before `learning.learned_items` goes on **Approved 2026-12-10.** |
| 10 | Turning `learning.put_it_to_use` and `learning.learned_items` on in production | After the owner's yes on 8 and 9; both were walked locally as a guest and signed in **Approved 2026-12-10.** |
| 11 | The words of *Federal jobs* and *Dates to remember* (`lib/models/pathways/federal_jobs.dart`, `lib/widgets/reminders/deadline_reminders_section.dart`, the notification text in `supabase/functions/send-study-reminders/dispatch.ts`, the new training entry) | Approve **Approved 2026-12-10.** |
| 12 | The privacy policy sentences in §15.3 | Approve the wording before either switch goes on **Approved 2026-12-10**, in the privacy policy §2.1 |
| 13 | Turning `learning.deadline_reminders` on, and `content.federal_jobs` once the key is set | After 11 and 12, and a walk as a guest and signed in. **Reminders approved 2026-12-10** (on, migration `20261213410000`); federal jobs waits for the key |
| 14 | The words of the date tools (`lib/models/reminders/date_tools_texts.dart`, the repeat and lead-time choices in `deadline_reminders_section.dart`, the *Dates to remember* Help topic in `lib/data/help_topics.dart`, the dates shown on the FAFSA, Florida aid and Bright Futures entries) | **Approved 2026-12-10** ("Approved the date tools and privacy-policy changes") |
| 15 | The privacy policy changes in §16.4 | **Approved 2026-12-10**; now in the privacy policy §2.1 |
| 16 | Turning `learning.date_tools` on in production | **Yes 2026-12-10** ("Can turn date tools on"): migration `20261213450000` |

---

## 12. Open questions

1. **Resolved in NS-0 (2026-12-08): CareerOneStop data may be reused with a citation** (its "Cite this website" page, read in a browser). Its Web API takes no new registrations, so downloads are the route. The Scholarship Finder is licensed from Gale and stays a link only. Records: `data/research/sources/careeronestop-*.yaml`.
2. **Resolved (2026-12-10): studentaid.gov** loaded in a browser on the retry. Its content is a U.S. government work in the public domain; we still state short facts in our own words with the official link, which is easier to read and date (`data/research/sources/studentaid-gov.yaml`, `verified`).
3. **Resolved in NS-5 (#589): Scorecard size and coverage.** Imported nationally, about 16 MB of database, field-of-study rows included at every credential level Scorecard publishes.
4. **Resolved (2026-12-10), the recommended terms:** state ETPL lists differ in format and terms, so nothing is copied; *Training & apprenticeships* links the national **TrainingProviderResults.gov** finder (programs approved for job-training funds, with completion and job results), with a fallback line (`trainingproviderresults-gov.yaml`). Credential Engine allows reuse, but credentialfinder.org showed a bot-check page in a real browser, so nothing links to it yet (`credential-engine-registry.yaml`).
5. **Apprenticeship.gov** offers no public API we could find. Links are enough for v1.
6. **Resolved (2026-12-07): licence pathways now stay visible when overdue.** Migration `20261213240000_license_pathways_stay_visible_when_overdue.sql` (being built in another session at the owner's request) recreates the read policy without the 180-day clause. Overdue pathways stay visible with the freshness note, as freshness decision 2 requires. Publishing a new revision still needs a source check from the last 180 days. The reused licence checklist follows the same rule.
7. **Resolved (2026-12-10): reminders for personal dates** are built opt-in, behind their own switch and the study-reminders switch (§15.2).

---

## 13. Risks

| Risk | Answer |
|---|---|
| Out-of-date deadlines or rules mislead someone | Every fact is dated and checked, shows "due for a re-check" when overdue, links the official source and can be reported (freshness plan) |
| "Programs that lead here" read as a job guarantee | Fixed wording names the federal crosswalk as the link; no ranking; earnings hidden for teens; "not a promise of a job or a wage" (goal-journey Part 4) |
| A résumé lost when browser data is cleared | Said on the screen; JSON backup and Word export offered; a reminder to export after big edits |
| A résumé seen on a shared device | Said on the screen and at sign-out; delete is one tap |
| The app inflating what a learner did | Suggested lines say "studied" or "completed a LearningApp course", never "certified"; credentials are typed by the learner |
| Scholarship or job scams reached through our links | Only official and government links; the FTC scam box on every aid and job screen; no private listings |
| Licence terms change upstream | Source records with rights state (NS-0); imports pin a release; a licence change raises a review item |
| Too much new surface | All in Library and on the goal page; nothing on Learn; each part behind its own switch |

---

---

## 14. Put it to use and What I've learned (NS-9, NS-10)

**What the owner asked (2026-12-09):** people who already finished a program, course or certificate, here or elsewhere, couldn't go straight to the résumé, the job guide, the checklists or the school and training finders. The owner chose **"A plus B, no C"**: one page with a row near the top of Library, search and Help words, and tools linking to each other (A), plus a Learn link and a list of what people learned "so people could possibly tell us what they have learnt for future reference an AI or even a non-AI flow could use that info to recommend or guide" (B). Heading: both **Put it to use** and **Use what you learned**, with a description under it. Sections, all in the first build: a job, school (including entrance tests), the licence after passing the exam, starting a business, hobbies and sport (leagues and events, pro and not), and helping someone learn. Trusted official links, each with a guide if the link doesn't work. The list is kept in the account when signed in. Any AI, with example links and an easy-to-copy prompt and link.

### 14.1 Where it shows

`/put-it-to-use`, reached from a Library row under Résumé, a small link on Learn's zero state, a Library search result (résumé, CV, job, interview, college, FAFSA, apprenticeship, licence, certificate, business, LLC, league and similar), and the Help topic *Use what you learned*. While it is on, Library's bottom *Next steps* list is hidden: all of it is on this page. UI rules: `docs/ui/library.md` §5.4, `learn.md` §5.1A, `progress.md` (v1.26, J13–J14).

### 14.2 The sections

Each section page lists what LearningApp already has for it (only where that thing's own switch is on), readiness checklists for its kind of goal (ticks on the device, as on a goal page), the checked directory sections for its topic, and the AI card. Ten new directory sections (revision 1, V3, AI-checked 2026-12-09, check by 2027-06-30, `content/pathways/pathway_directory.json`): `job-sites`, `florida-job-sites`, `entrance-tests`, `florida-school`, `licence-after-exam`, `florida-licences`, `start-a-business`, `florida-business`, `find-your-people`, `florida-hobbies`. Every linked entry has a `fallback` line ("If the link doesn't open, search for … on …"), shown under the link. Five links found dead during the check were replaced with the agency's current page. *Help someone learn* opens People (Manager mode) and shows only while it is on.

### 14.3 What I've learned

Title, kind, where, month finished, and finished / nearly finished / still learning; at most 50. Signed in with an account: `public.learner_learned_items` (owner-read-only RLS, no direct writes, removed with the account), written by `save_learned_item` and removed by `delete_learned_item` (the latter works with the switch off). Guests and anonymous sign-ins: this browser only (`learned_items_v1.` in SharedPreferences, removed by *Delete my account*), with **Move to my account** after logging in. Never on a child's profile. Self-reported: never checked and **never readiness evidence**. It orders the sections (licences and exams put *Get your licence* first, a hobby puts *Your hobby or sport* first), fills the AI words, and **Add to my résumé** copies an item to the device-only résumé for the learner to edit. No analytics.

### 14.4 Privacy policy sentence (approved 2026-12-10, in the privacy policy §2.1)

In §2.1 (it is kept in the account, so not §2.3, which is for what stays on the device):

> **What I've learned (when offered)**: if you list what you have learned, here or elsewhere (a title, its kind, where, the month you finished and whether it is finished), we keep it in your account when you are signed in, and only you can read it; as a guest it stays in this browser. We never check it, it never counts toward readiness, and it is not part of analytics. You can delete any item at any time, and deleting your account removes the list. The words offered for talking your plan through with an AI are made on your device: we send nothing to any AI, and what you paste into one is covered by that service's own terms.

### 14.5 Talk it through with an AI

The words are built on the device from the list and the section, shown in full and copied by the learner, with ChatGPT, Gemini, Claude and Microsoft Copilot as examples (Open and Copy link each) and "Or use any other AI you like". LearningApp makes no AI call and sends nothing, so there is no cost and no new data flow. The card warns that AI can be wrong, to check rules, money and deadlines on the official links, never to paste a Social Security number, passwords or ID numbers, and that each AI has its own rules, including age limits.

### 14.6 Overlap

The *Help me figure it out* redesign (another session) helps people who don't know what to learn yet; this page helps people who already learned it. Its "Start from a job" idea should link here rather than build a second set of job tools.


---

## 15. Federal jobs (NS-8) and date reminders (built 2026-12-10, switches off)

**What the owner said (2026-12-10):** "We can build NS-8 but leave off because I don't have a free USAJOBS key yet just note that so I can set up in the future … Reminders are opt-in of course so we could have that optional reminders."

### 15.1 Federal jobs (`content.federal_jobs`)

The occupation page gets a **Federal jobs** section under *Training, certifications and licenses*: up to five open postings that anyone may apply to (USAJOBS `WhoMayApply=public`) for the occupation's title, each with its agency, place and closing date and opening on usajobs.gov, then **See all on USAJOBS**. No pay figures (teenagers see the page too). When the function is off, not set up, or USAJOBS can't be reached, the section says the list isn't available and keeps the link. Hidden on a child's profile.

The `usajobs-search` Edge Function (`supabase/functions/usajobs-search/`) takes only a career name, checks the switch in the public snapshot, calls USAJOBS with the owner's key and the three headers USAJOBS asks for, keeps only links to usajobs.gov, and stores and logs nothing about the search. It uses no privileged key. Setup for the owner: [`docs/deployment/USAJOBS_FEDERAL_JOBS.md`](docs/deployment/USAJOBS_FEDERAL_JOBS.md).

### 15.2 Date reminders (`learning.deadline_reminders`, on since 2026-12-10)

Settings › Reminders (titled *Study reminders* until this is on) gets **Dates to remember**: a title (2–80 characters), a date up to three years ahead, and which days before to be reminded (on the day, 1 day, 3 days, 1 week, 2 weeks, 30 days; 1 week and 1 day by default). Reminders go out at 9 a.m. in the browser's time zone through the same web-push sender and browser subscription as study reminders, so they need study reminders on for this browser. The notification never names the date ("A date you saved in LearningApp is coming up"), so nothing personal shows on a lock screen. At most 20 dates; a date is removed 30 days after it passes. *Put it to use* links it from the job, school and licence sections. Accounts only (not guests, not children's profiles).

### 15.3 Privacy policy sentences (approved 2026-12-10, in the privacy policy §2.1)

In §2.1, after *What I've learned*:

> **Dates to remember (when offered)**: if you add a date you want to be reminded of, we keep its title, the date, the days you chose and your time zone in your account, only you can read it, and we use it only to send your reminders. A date is deleted 30 days after it passes, when you delete it, or with your account. The reminder itself doesn't say which date it is.

Also in §2.1:

> **USAJOBS (when offered)**: to show open federal jobs for a career, the app sends the career's name, and nothing about you, to USAJOBS, the U.S. Office of Personnel Management's job site. Applying happens on USAJOBS under its own terms.

### 15.4 Sources

USAJOBS [authentication](https://developer.usajobs.gov/guides/authentication) and [search API](https://developer.usajobs.gov/api-reference/get-api-search) (read 2026-12-10); [TrainingProviderResults.gov](https://www.trainingproviderresults.gov/); [studentaid.gov](https://studentaid.gov/) notices; [Credential Engine terms](https://credentialengine.org/terms-of-use).

## 16. Date tools (built and turned on 2026-12-10)

**What the owner said (2026-12-10):** "Do 1 2 and 3 together" (*Remind me* on dated facts, *Add to calendar*, repeating licence and certificate renewals), then "Yes go, do it all", then "Approved the date tools and privacy-policy changes. Can turn date tools on. Aid dates for states other than Florida should be there. The calendar button."

### 16.1 Checked dates (`learning.date_tools`)

A checklist item or a directory entry may carry up to three checked dates (`dates: [{title, date}]`, validated by `private.content_dates_valid` and by `tool/verify_content_freshness.py`). The first three, each checked on its official page on 2026-12-10:

| Where | Date | Source |
|---|---|---|
| *Paying for school* › Federal aid › FAFSA; the FAFSA checklist's deadlines item | Federal FAFSA deadline for 2027–28: 30 Jun 2028 | studentaid.gov, FAFSA deadlines page |
| *Paying for school* › Florida aid › Florida FAFSA deadline; the FAFSA checklist's deadlines item | Florida FAFSA deadline for 2027–28 aid: 15 May 2027 | studentaid.gov, FAFSA deadlines page (state list) |
| *Paying for school* › Florida aid › Bright Futures | Last day for 2027 graduates to file the FFAA: 31 Aug 2027 | Bright Futures Student Handbook, chapter 1 |

With the switch on, each date that hasn't passed shows its day and title with **Add to calendar** (everyone, guests too) and **Remind me** (when the learner can keep dates: signed in, study reminders on, not a child's profile), plus "Check the date on the official site before you rely on it." *Remind me* opens the *Dates to remember* dialog prefilled; nothing is saved until the learner taps Save. A passed date is hidden. The dates are re-checked with their sections (federal-aid and florida-aid revision 2, the FAFSA checklist revision 2, migration `20261213440000`).

**Every state's FAFSA date.** Two more *Paying for school* sections, *State aid deadlines: Alabama to Mississippi* and *Missouri to Wyoming, and territories* (52 entries: the states, DC, and one entry for the territories and freely associated states), copied from studentaid.gov's 2027–28 state list on 2026-12-10. A state that names a fixed date gets it as a checked date (44 dates; a program's own date is titled with the program); "as soon as possible after 1 October 2026" and "ask your school" get words only. Canadian provinces, which the list shows with no deadline, are left out. Publishing now takes each unchanged section's position from the manifest, so the new sections sit after Florida aid and the scam rules stay last (positions only; a published section's content still never changes).

### 16.2 Add to calendar

An iCalendar (`.ics`) file made **on the device** and saved as a download (`lib/services/reminders/calendar_file.dart`): one all-day event, with an alarm at 9 a.m. on each chosen day before it and, for a repeating date, a yearly rule. Nothing is sent to LearningApp or anyone else. Offered next to checked dates, on each saved date, and in the add/edit dialog.

### 16.3 Repeating dates and longer lead times

With the switch on, a saved date may repeat every 1, 2, 3 or 4 years (`repeat_months` 12–48), and the choices add *2 months before* and *3 months before* (at most six). The server refuses both while the switch is off. A repeating date is not deleted when it passes: the day after, the sender's claim moves it to its next time (skipping any it missed) and sets its next reminder. While the switch is off a repeating date is kept as it is. In *What I've learned*, a licence or certificate has **Remind me to renew** in its menu: the dialog is prefilled with "Renew: <title>", two years after the date earned (moved ahead of today), every 2 years, 3 months and 30 days before. The learner checks the real renewal date with the board that issued it.

### 16.4 Privacy policy changes (approved 2026-12-10, now in §2.1)

In §2.1, *Dates to remember*, replace the second sentence with:

> A date is deleted 30 days after it passes, when you delete it, or with your account; a date you set to repeat (like a licence renewal) moves to its next time instead, until you delete it.

and add after the first sentence: "If you choose, we also keep how often it repeats."

New bullet in §2.1:

> **Add to calendar (when offered)**: the calendar file is made on your device and saved where your downloads go. Nothing about it is sent to us or anyone else.

### 16.5 Engineering calls

- One switch for all three tools: they share the dates, the dialog and the reminders table, and each is small.
- Dates live in the checked content, not in code, so they are re-checked and re-dated with the facts around them.
- The existing `save_deadline_reminder` call (five arguments) still works: the new `p_repeat_months` has a default, and the app sends it only when set.
- Yearly re-check: the three dates, studentaid.gov's deadlines page and 29 CFR 29.5 (eCFR showed pending changes) are read again by the sections' check-by date, 2027-06-30; a passed date simply stops showing.
- Settings › Reminders shows a calendar-only card (*Add a date to your calendar*) to anyone who can't keep dates in LearningApp (guests, or study reminders off), never on a child's profile: the same dialog with only *Add to calendar*, nothing saved.
- The state list is re-read with the other dates by 2027-06-30; studentaid.gov usually posts the next year's list in the autumn.

## 17. Every state's offices (built and turned on 2026-12-10)

Owner 2026-12-10: "We need the other states don't wait". Built under `content.state_directory` (migration `20261213460000`, seeded **off**). **Turned on by `20261213470000`** after the owner approved the words below the same day: "Approve the state directory words, turn it on". Release order: with the switch on, an older app (no picker, sends no state) shows only the nationwide sections, so the web release that carries the picker ships with the deploy.

- **What a learner sees (switch on):** a *Your state* picker on *Paying for school*, *Training & apprenticeships* and the Put it to use pages. With a state picked, each topic shows the nationwide sections and that state's own section; the two all-states FAFSA lists are hidden, because the state's aid section carries its own FAFSA date. With no state picked, only the nationwide sections show. The choice is kept on the device (SharedPreferences), never on the server, so no privacy-policy change is needed.
- **Switch off:** no picker, and the read ignores any state: the nationwide and Florida sections, exactly as before. Florida's sections stay as they are; with the switch on, Florida is a state like any other.
- **Content:** seven sections for each of the other 49 states and DC (350 in all), each naming the national list it comes from:
  - *Aid*: the state's FAFSA date (as in the all-states list) and the state higher-education agency as listed by the U.S. Department of Education's state contacts. Where that listing named a body that doesn't run state aid or its link was dead (CO, GA, IL, LA, MS, NV, ID, ND, DC), the state's aid office is linked instead with plainer words; Hawaii has the date only.
  - *Training*: the state's apprenticeship office from Apprenticeship.gov. *Jobs*: the state job bank from CareerOneStop. *School*: the adult-education office from ed.gov (or ed.gov's state contacts page where the office's own page was dead). *Licences*: the nursing board(s) from NCSBN. *Business*: business registration (NASS) and the state tax agency (FTA). *Hobbies*: the state arts agency (NASAA).
  - Every link was opened on 2026-12-10, most by script and the rest in a real browser; redirects were replaced by their final address, and dead or wrong ones by the agency's current page. Pages behind a bot check were not solved: they were replaced (Pennsylvania business registration) or checked in a browser that passed without a challenge.
- **Words, approved by the owner 2026-12-10** (`lib/models/pathways/pathway_texts.dart` and the section templates): picker *Your state*, *Not chosen*, note "Pick your state to see its own offices. Your choice stays on this device."; the *Paying for school* subtitle and intro say "state aid" / "your state's own programs" instead of Florida while the switch is on; section titles follow Florida's (*Texas aid*, *Training help in Texas*, *Jobs in Texas*, *Finishing high school as an adult in Texas*, *Licences in Texas*, *Starting a business in Texas*, *The arts in Texas*), and each entry says which national list names the office. The all-states FAFSA list's Florida entry now ends "Florida's own programs, such as Bright Futures, have their own rules." instead of pointing to the Florida aid section (revision 2).
- **Engineering calls:** `get_pathway_directory(p_topic, p_region)` replaces the one-argument read (dropped, so PostgREST has one function); a bad state code is refused only while the switch is on. Sections sit after Florida's in the manifest, so a picked state's section comes where Florida's did. Same yearly re-check as the rest (check-by 2027-06-30). Licences cover nursing boards only; other licences stay with *Find what your licence needs*. Territories are not in the picker (their FAFSA dates stay in the all-states list).

## Sources read for this plan (2026-12-07)

Official data and terms: [College Scorecard data](https://collegescorecard.ed.gov/data/), [API](https://collegescorecard.ed.gov/data/api-documentation/), [changelog](https://collegescorecard.ed.gov/data/changelog/); [IPEDS](https://nces.ed.gov/ipeds/use-the-data); [NCES reuse](https://nces.ed.gov/help); [O*NET licence](https://www.onetcenter.org/license_db.html), [Web Services terms](https://services.onetcenter.org/terms), [tools licence](https://www.onetcenter.org/license_tools.html); [BLS copyright](https://www.bls.gov/opub/copyright-information.htm), [OOH FAQ](https://www.bls.gov/ooh/about/ooh-faqs.htm), [OEWS](https://www.bls.gov/oes/), [BLS API](https://www.bls.gov/developers/api_faqs.htm); [USAJOBS terms](https://developer.usajobs.gov/guides/terms-of-service); [NLx Research Hub](https://nlxresearchhub.org/data-access); [Credential Engine terms](https://credentialengine.org/terms-of-use); [SEC EDGAR APIs](https://www.sec.gov/search-filings/edgar-application-programming-interfaces); [Census API terms](https://www.census.gov/data/developers/about/terms-of-service.html); [Wikidata licensing](https://www.wikidata.org/wiki/Wikidata:Licensing); [JSON Resume](https://jsonresume.org/schema); [pdf package](https://pub.dev/packages/pdf/license). Rules: [USCIS I-9 documents](https://www.uscis.gov/i-9-central/form-i-9-acceptable-documents); [DOL YouthRules](https://www.dol.gov/agencies/whd/youthrules); [FTC job scams](https://consumer.ftc.gov/articles/job-scams); [FTC scholarship scams](https://consumer.ftc.gov/articles/how-avoid-scholarship-and-financial-aid-scams); [Common App](https://www.commonapp.org/apply/first-year-students); [OPM two-page résumé](https://www.opm.gov/policy-data-oversight/hiring-information/merit-hiring-plan-resources/agency-guidance-on-the-two-page-limit-on-resume-length). Pages that refused automated reading (careeronestop.org, apprenticeship.gov, studentaid.gov, ed.gov notices) are cited from search results and marked **to verify**.

