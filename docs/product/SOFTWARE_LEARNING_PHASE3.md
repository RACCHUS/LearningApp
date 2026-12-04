# Software learning plan, Phase 3: record

**Started:** 2026-12-02, after Phase 2 went live ([EXCEL_WORKBOOK_CHECK.md](EXCEL_WORKBOOK_CHECK.md)).
**Plan:** [SOFTWARE_LEARNING_PLAN.md](../../SOFTWARE_LEARNING_PLAN.md) §12, Phase 3 (controlled course expansion).
**Status:** first slice (Word) published to production on 2026-12-03 (UTC). A second version of the Word and Excel courses adds a third concept so learners can take the readiness checks. The second slice (PowerPoint) was published on 2026-12-04. The third slice (Google Sheets) was published on 2026-12-04. Phase 3 is **not** complete: one of its three exit criteria is only partly shown.

**Who decided what.** The owner said "Proceed with plan" on 2026-12-02. Every choice below was made by the AI developer (Claude) under the owner's delegation of plan decisions (2026-11-24) and has had no human review.

## Slice 1: Microsoft Word Fundamentals (`WORD-PILOT-1`)

### What a learner gets

One lesson, *Headings in Word*, in the target `software-word-fundamentals`:

- instructions for building a ten-line "Team Update" document in the real Word application and giving it a heading structure (Title, Heading 1, Heading 2, Normal);
- ten practice questions and five flashcards;
- a self-checked hands-on task with a ten-point rubric, whose main check is the Navigation pane's list of headings;
- six held-out check questions meant to count toward readiness. In `WORD-PILOT-1` a learner could not take them; `WORD-PILOT-2` adds six more and a third concept so that they can. See "Found while checking signed in" and "The fix" below.

Nothing is uploaded. LearningApp does not see the document.

### Decisions

| Decision | Reason |
|---|---|
| Word first | The plan's order is Word, PowerPoint, Google Sheets |
| One lesson on heading styles | The smallest Word skill that is transferable, checkable by the learner in the application itself, and useful to every later Word topic |
| No `.docx` checker | A second file parser would run inside the Edge Function that holds the service key, which is already a narrower isolation than the plan asked for. That is not justified for a title with no measured learner demand in the app. The plan allows a transparent rubric with limited trust claims for this case |
| Self-checked rubric, awarding nothing | The task says so on the page: it does not count toward readiness or award skills. Readiness comes only from the held-out checks |
| Two new concepts, named without the product | `document-heading-styles` and `document-heading-hierarchy`. A Google Docs lesson would reuse them. Production had no concept about headings, documents or styles before this (checked 2026-12-02) |
| No feature switch | The slice adds content only: no new server call, write or cost. AGENTS.md asks for a switch for new functionality, not for a new course |

### Validation strategy

- **Facts.** Statements about Word were checked against Microsoft Support pages (reference only; no text copied) and, for style behaviour, in desktop Word 16 for Windows by automation: a style applied with the cursor in a line covers the whole line; Title and Normal carry no heading level; changing the Heading 1 style recolours every Heading 1 and no Heading 2.
- **Independent AI review (D-16).** A different model (Claude Sonnet 5.5) reviewed the lesson and task, and separately the sixteen questions, answering each question blind before seeing the keys. Evidence: `content/reviews/word-team-update-headings-v1/` and `content/held_out/reviews/word_fundamentals/`.
- **Mechanical checks.** Manifest linter, dry-run ingestion, held-out and practice verifiers (conceptual mode), source-rights check, research check.
- **Demand.** `data/research/opportunities/word-fundamentals.yaml`: Microsoft Word was listed in 956,468 of 46,885,153 US job postings in 2025 (O*NET OnLine). Only 35% of the priority weight is known, so the score is not usable for ranking. Word was chosen because the plan names it.

### Not tested

- Word for Mac and Word for the web. Their steps are taken from Microsoft Support or worded cautiously, and the rubric says where a check is for desktop Word only.
- A real screen reader. The lesson gives keyboard routes and a non-visual way to read a line's style in Word for Windows, but nobody has tried them with assistive technology. On a Mac and in Word for the web the lesson says it has no keyboard-only route for the Title style.
- The Apply Styles box (Ctrl+Shift+S). Microsoft's shortcut list names the pane; that its Style Name box shows the current style and applies a typed one rests on the reviewers' and the author's knowledge. An attempt to read the pane by automation failed.
- Any learner. No one has used the lesson yet.

### Published

Merged in RACCHUS/LearningApp#494 and published through the controlled curriculum ingestion workflow from main, with the held-out file. The owner said "Proceed" in chat; the AI developer approved the production gate for both runs under the owner's standing delegation.

| Step | Run | Result |
|---|---|---|
| Dry run | 47005551339 | Passed, no writes |
| Publish | 47005699762 | Passed: draft, held-out checks, review-ready, published |

Checked in production afterwards (read-only queries): target `software-word-fundamentals` is published and public; version `WORD-PILOT-1` is published; one public lesson with five blocks, ten questions and five flashcards; one domain and one objective; both concepts active; six held-out checks, each recorded as approved by an AI reviewer.

Checked on the live site as a guest, in one desktop browser: the course is found by Library search; its page shows the version, readiness as "Not Yet Assessed" and the notice that the checks were written and reviewed by AI; the lesson shows the table, the instructions, the accessibility note, the ten-point rubric with its "isn't independently verified" line, and the questions; one question was answered and showed its explanation. No console errors. Not checked: signed in, a phone, or the held-out check session itself.

### Found while checking: the Library calls the course a "Certification"

The Library and the course page label this course, and Excel Fundamentals, "Certification". Neither is one, and each course's description says so. The cause is older than this slice: a manifest that names no target type is stored as `certification`, and the allowed types (career, academic program, certification, licensure exam, standardized exam, curriculum standard, professional license) have none for a plain course. Ten published targets carry the label. Three are real certifications. The other seven are not: the two software courses, Programming Fundamentals, the two open textbooks, and the two CLEP exams (which are exams, not certifications).

Fixing it needs a new target type in the database and a label for it in the app, so it is engine work and was not done in this content-only slice. It should be fixed before a third software title is added.

**Fix (2026-12-03, migration `20261207010000_course_target_type.sql`):**

- There is now a `course` target type, shown as "Course" with its own icon. The Library's "Courses & Lessons" chip lists course targets.
- The seven rows were corrected by slug in the migration:

  | Target | Was | Now |
  |---|---|---|
  | `software-excel-fundamentals`, `software-word-fundamentals`, `programming-fundamentals` | certification | course |
  | `open-openstax-college-algebra-1e`, `open-openstax-prealgebra-1e` | certification | course |
  | `clep-college-algebra`, `clep-introductory-psychology` | certification | standardized_exam |

  The CLEP entries are College Board exams, so they now sit with the other exams and appear under the Library's "Exams" chip. `cert-aws-solutions-architect`, `cert-comptia-a-plus` and `cert-comptia-security-plus` are real certifications and were not changed.
- A manifest must declare `target.target_type`. The schema, the linter (rule `target-type`) and the ingestion function each refuse a manifest without a known type, and there is no default. A manifest cannot change the type of a target that already exists; that needs a migration.
- Every manifest under `content/` declares its type. `program-adult-literacy-foundations`, which is not in production, is declared a course.

A new software title therefore declares `target_type: course` in its manifest and needs nothing else for its label. It does need a subject (`computer-sciences`, like Excel and Word since migration `20261211020000`), or no subject page in the Library lists it: see "Subject" in `docs/content_intelligence/CONTENT_INGESTION_RUNBOOK.md`.

**Released 2026-12-03 (UTC):**

| Step | Record |
|---|---|
| Pull request | #496, merged as `c512529c`; Flutter CI run 47010508386 passed |
| Web release | Built from the merged tree, preview channel `course-type`, cloned to live; live `main.dart.js` hash `b9af4679` (was `a7b32c11`). Released before the migration, because the old app shows a type it does not know as "Career" |
| Migration | Guarded deploy from `c512529c`, deployment id `2026-12-03T01:31:13.074020Z`; one migration applied, production 212/212 with exact parity |

Checked afterwards:

- **Production rows:** the only published targets typed `certification` are the three real ones. Five are `course` and the two CLEP entries are `standardized_exam`. The ingestion function in production requires a type and no longer reads `target_kind`.
- **Live site as a guest, one desktop browser:** searching "Microsoft" lists Word and Excel Fundamentals as "Course · Catalog"; the Word course page badge says "Course"; "Courses & Lessons" lists the five courses; "Certifications" lists only CompTIA Security+, CompTIA A+ and AWS Certified Solutions Architect, each "Certification · Catalog"; "Exams" shows CLEP Introductory Psychology as "Standardized Exam". No console errors.
- **Signed in:** at release, checked in the database only: read as a signed-in role, the 23 catalog rows carry the same types as for a guest. The Library was opened in a browser with a signed-in account later the same day (see "Checked signed in" below). No phone was used.

Not done: the `mcp-public` Edge Function was not redeployed, so its `category` filter does not yet accept `course` (`mcp.remote` is off; results already report the stored type).

### Checked signed in (2026-12-03)

The owner signed in to the live site in their own Chrome and asked for a test. One desktop browser, one account, no phone.

- **Library:** searching "Fundamentals" lists Programming Fundamentals, Microsoft Word Fundamentals and Microsoft Excel Fundamentals, each as "Course". "Certifications" lists only the three real certifications. "Exams" lists seven entries. "Courses & Lessons" lists the five courses and, under them, the Word and Excel lessons.
- **Course page:** the badge says "Course"; version `WORD-PILOT-1`; readiness "Not Yet Assessed" with the AI-review notice; the objective shows "Not started".
- **Lesson:** renders as it does for a guest. One practice question was answered and showed its explanation. The rubric boxes were left unticked. No console errors.
- **Learning record:** answering that practice question added no row to `public.learning_events`. That table holds one row in total, the Excel workbook-check evidence, so in-lesson practice answers do not appear to be recorded there for any lesson. Not looked into further.

### Found while checking signed in: the readiness checks cannot be taken

The course page offers no way to start the six held-out checks, and opening the diagnostic address directly shows "Diagnostic not available yet".

The cause is a rule in the app, not a fault in the content. A diagnostic is offered only when a published version has at least six check items **and at least three concepts** (`DiagnosticAssessmentService.minimumItemCount` and `minimumConceptCount`). `WORD-PILOT-1` has six items on two concepts. The diagnostic is the only place a learner meets a course's held-out checks.

`EXCEL-PILOT-6` has the same counts (six items, two concepts), so by the same rule its checks cannot be taken either. That was not opened in a browser. It has been true since the Excel course was first published.

What this means today:

- Readiness for Word stays "Not Yet Assessed" whatever a learner does.
- For Excel, the workbook check still records verified evidence on one of its two concepts. How the course page's readiness figure treats that evidence was not checked.
- The six approved checks in each course are stored and counted as coverage, but no learner has been able to answer one.

The two honest fixes were to give each software course a third concept with its own reviewed checks (content work), or to change the three-concept rule for small courses (a change to the shared engine, which was set that way so a diagnostic is not offered on thin evidence). The owner chose the first ("Yes, add concepts").

### The fix: a third concept and six more checks in each course

Reading the diagnostic code for the fix showed the rule is stricter than the paragraph above says. The diagnostic serves only **single-choice and multi-select** items; typed-number items are stored but never offered. So a version needs at least six single-choice or multi-select items on at least three core concepts. Word had six such items; Excel had two (its other four are typed numbers).

| Course | New version | Third concept | New checks |
|---|---|---|---|
| Word | `WORD-PILOT-2` | `document-heading-navigation`: using the headings as a list to see the outline and move to a section | `wd-ho-1-1-g` to `-l`, six single-choice |
| Excel | `EXCEL-PILOT-7` | `spreadsheet-formula-recalculation`: a formula's result updates when a cell it refers to changes | `xl-ho-1-1-g` to `-l`, six single-choice |

Each course now has twelve approved held-out checks: Word twelve single-choice, Excel eight single-choice and four typed-number. The lesson text of both courses is unchanged. Both lessons already taught the third idea (the Navigation pane's list of headings; why a formula's total follows the data), so each third concept names something the lesson covers, and the existing flashcards and practice questions about it are now tagged with it. Word also has one new flashcard.

Two limits to know:

- In these two versions every check of an objective is linked to all of that objective's concepts, so a diagnostic result is evidence about the objective as a whole, not about one concept at a time. `WORD-PILOT-3` and `EXCEL-PILOT-8` fix this; see "The second fix" below.
- The Word navigation concept is narrow: its six checks are all about one list.

**Review.** A different model (Claude Sonnet 5.5) reviewed the twelve new checks in three passes, answering blind before seeing the keys each time. The first pass approved all twelve. A second reviewer, given the six items changed after the first pass, required changes to three: two could be guessed from the pattern of the options and one was a near-copy of a practice question. Those three were rewritten, and a third reviewer approved all six. No reviewer read a Microsoft page or ran Word or Excel. Evidence and the notes that were not acted on: `content/held_out/reviews/software_third_concept/`.

**A guard so this is caught before publishing.** `tool/verify_held_out_items.py`, which CI runs, now fails when a target's held-out checks could not be taken: fewer than six single-choice or multi-select items, or fewer than three concepts. The two numbers are copied from `DiagnosticAssessmentService` and a test compares them with the Dart file.

The guard found one more course with the same problem: the open textbook **Prealgebra** (`open-openstax-prealgebra-1e`) has five single-choice items, the rest typed numbers, so its diagnostic is not offered either. It is listed in the verifier as a known gap and is not fixed here. The other three courses with held-out checks pass.

### The fix, published (2026-12-03)

Merged in RACCHUS/LearningApp#499. The owner said "Check and publish" in chat; the AI developer approved the production gate for each run.

| Course | Dry run | Publish | Result |
|---|---|---|---|
| Word | 47139274358 | 47140029036 | `WORD-PILOT-2` published, `WORD-PILOT-1` retired |
| Excel | 47139549798 | 47140559901 | `EXCEL-PILOT-7` published, `EXCEL-PILOT-6` retired |

Checked in production (read-only queries): each course has three core concepts and twelve held-out checks, each with a recorded review. The diagnostic can serve twelve of them for Word and eight for Excel.

Checked on the live site, in desktop browsers:

- **As a guest:** both course pages now show "Take Diagnostic" (Word "12 eligible items across 3 core concepts", Excel "8 eligible items across 3 core concepts"). Both diagnostics were taken to the end with some answers deliberately wrong. The scores matched the keys: 7 of 8 for Word, 4 of 8 for Excel. No console errors.
- **Signed in, in the owner's Chrome:** both pages offer the diagnostic. The Excel page still counts the earlier verified workbook check under the new version ("1 of 3 core concepts assessed").

**Not checked: whether a signed-in learner's diagnostic result is saved.** The diagnostic was not taken on the owner's account, because it would have put made-up results in their learning record. At the time of writing `learning_events` holds no `concept_evidence` row from anyone, so the saving step has never been seen to work in production for any course.

### Found while checking live: the results page says more than the checks show

Every held-out check of an objective is linked to all of that objective's concepts (the first limit above). On screen that looks like this:

- All three concepts always get the same score, each "across 8 items · high confidence". Eight answers are shown as if each concept had been tested eight times.
- The label above a question names one concept for the whole session, whatever the question is about. "Which of these is a valid cell reference?" is labelled "Spreadsheet Range Summation".
- The same would go into a signed-in learner's record: one answer is sent as evidence on all three concepts.

The overall score is right. The breakdown by concept is not meaningful for these two courses. It is probably blurred in the two CLEP courses too: 126 of 180 College Algebra checks and 151 of 245 Psychology checks are linked to two or three concepts. Their results pages were not opened. The two open textbooks have one concept per check and are not affected. The fix is to let each held-out check name the concepts it really tests and to load that instead of the objective's whole list. It touches the held-out loader and verifier and needs a new version of each course. That is the next section.

A smaller point: a guest sees "concept evidence could not be saved to your learner profile" in red. That is expected, since a guest has no profile, but it reads like a fault.

Still not tested: a phone, a screen reader, Word for Mac or the web.

### The second fix: each check names the concept it tests

The owner said "Yes, fix it" (2026-12-03). New versions: `WORD-PILOT-3` and `EXCEL-PILOT-8`. Lesson text, flashcards and practice questions are unchanged.

- **Content.** Every held-out check in the two courses has a `concepts:` list naming the one concept it tests. Excel had only one servable check on cell references and one on range summation, so three single-choice checks were added (`xl-ho-1-1-m`, `-n`, `-o`).

  | Course | Servable checks per concept |
  |---|---|
  | Word (12 checks, all servable) | styles 3, hierarchy 4, navigation 5 |
  | Excel (15 checks, 11 servable) | cell references 3, range summation 2, recalculation 6 |

- **Loader.** `tool/ingest_curriculum.dart` links a check only to the concepts it names and refuses a name outside its objective. A check that names none is still linked to all of its objective's concepts, so the other courses load as before. No migration and no app change.
- **Verifier.** `tool/verify_held_out_items.py` fails when a check of an objective with several concepts names none, or when a concept of such a course has fewer than two servable checks. The two CLEP courses are listed as known and are not fixed here.
- **Review.** A different model (Claude Sonnet 5.5) chose a concept for all 27 checks without seeing the author's links: 25 matched, and it wanted none changed. It approved the three new checks after answering them blind. Evidence: `content/held_out/reviews/software_check_concepts/`.

**A signed-in result is saved (local copy).** Both courses were published with the production ingestion tool into a separate local database, and a throwaway learner took the Excel diagnostic in a browser, answering cell references right, range summation wrong and recalculation two out of three. The results page showed 100% across 3 items, 0% across 2 and 67% across 3, and each question's label matched what it asked. Eight `concept_evidence` rows were stored, one per answer, and the learner's concept records held the same three scores. The course page then showed "3 of 3 core concepts assessed". Word was not taken there. No signed-in diagnostic has been taken in production as part of this work, so the saving step has not been seen there.

**Published (2026-12-03).** Merged in RACCHUS/LearningApp#506. The owner said "Check and publish" in chat; the AI developer approved the production gate for each run.

| Course | Dry run | Publish | Result |
|---|---|---|---|
| Word | 47166258212 | 47167179409 | `WORD-PILOT-3` published, `WORD-PILOT-2` retired |
| Excel | 47166703268 | 47167660702 | `EXCEL-PILOT-8` published, `EXCEL-PILOT-7` retired |

Checked in production (read-only query): every check in both versions is linked to exactly one concept and has a recorded review, and the servable counts are those in the table above.

Checked on the live site as a guest, in one desktop browser: both diagnostics were taken to the end with a planned mix of right and wrong answers. Every question's label named the concept it tests, the per-concept scores matched the answers, and there were no console errors.

| Course | Scores shown |
|---|---|
| Word (4 of 8) | styles 100% of 2, hierarchy 0% of 3, navigation 67% of 3 |
| Excel (4 of 8) | range summation 100% of 2, cell references 0% of 3, recalculation 67% of 3 |

A guest still sees the red "could not be saved" line described above.

## Slice 2: Microsoft PowerPoint Fundamentals (`POWERPOINT-PILOT-1`)

Started 2026-12-04 on the owner's "Yes, PowerPoint" and published the same day.

### What a learner gets

One lesson, *Slide Titles and Layouts in PowerPoint*, in the new target `software-powerpoint-fundamentals` (type `course`):

- instructions for building a four-slide "Community Garden Open Day" presentation in the real PowerPoint application, with the layouts Title Slide, Title and Content, and Two Content;
- ten practice questions and six flashcards;
- a self-checked hands-on task with a nine-point rubric (three points optional), whose main check is Outline View;
- twelve held-out check questions, all single-choice, four on each of three concepts, so the diagnostic can be taken from the first version and scores each concept on its own.

Nothing is uploaded. LearningApp does not see the presentation.

### Decisions

| Decision | Reason |
|---|---|
| One lesson on layouts, titles and the outline | The PowerPoint counterpart of Word's headings: text typed in the right place is recorded as structure, a learner can check it in the application itself, and later PowerPoint topics build on it |
| Three new concepts, named without the product | `presentation-slide-layouts`, `presentation-slide-titles` and `presentation-outline`. A Google Slides lesson would reuse them. Production had no concept about slides or presentations (checked 2026-12-04) |
| Not Word's heading concepts | A slide title is not a heading level and an outline of slides is not a document's headings. Counting one as evidence of the other would overstate what a learner has shown |
| No `.pptx` checker, self-checked rubric that awards nothing, no feature switch | The same reasons as for Word |
| The subject is set after publishing | A migration can only give a subject to a course that exists, so it follows the publish run (see "Subject" in the ingestion runbook) |

### Validation strategy

- **Facts.** Statements about PowerPoint were checked against Microsoft Support pages (reference only; no text copied) and in desktop PowerPoint 16 for Windows by automation, on the lesson's own four slides: the outline lists titles, subtitles and the text of content placeholders, in slide order; text in a drawn text box or shape is not listed; a slide whose title is only in a text box has no title; changing a layout keeps the text; Reset restores a placeholder's place and text size and keeps its words; a title moved off the slide, or made very small, is still the title; a duplicated slide has the same title; New Slide gives Title and Content after a Title Slide, and otherwise the layout of the slide before.
- **Independent AI review (D-16).** A different model (Claude Sonnet 5.5) reviewed the questions and, separately, the lesson and task. Evidence: `content/held_out/reviews/powerpoint_fundamentals/` and `content/reviews/powerpoint-open-day-slides-v1/`.
- **Mechanical checks.** The same as for Word.
- **In the app.** Published with the real ingestion steps into a separate local database on 2026-12-04 and opened as a guest in a browser. The course page, lesson, table, rubric and questions display correctly. A diagnostic with planned answers (5 of 8 right) scored each concept on its own: slide layouts 0%, slide titles 100%, outline 67%. With its subject set by hand there, the course is listed under Computing & Information Technology in the Library. Not tried signed in.
- **Demand.** `data/research/opportunities/powerpoint-fundamentals.yaml`: Microsoft PowerPoint was listed in 1,618,650 of 46,885,153 US job postings in 2025 (O*NET OnLine), more than Word. Only 35% of the priority weight is known, so the score is not usable for ranking.

### Not tested

- PowerPoint for Mac and PowerPoint for the web. Microsoft's guide to views does not describe an Outline View for the web, so the lesson sends web learners to the Accessibility Checker for titles and says where looking at the slides is the only check it gives.
- A real screen reader. The lesson gives keyboard routes for the required steps in PowerPoint for Windows and a non-visual check through the Selection pane there. On a Mac and on the web it says that some checks need the learner to see the slide.
- Any learner. No one has used the lesson yet.

### Published (2026-12-04)

Merged in RACCHUS/LearningApp#526 (`98466ef6`) and published through the controlled curriculum ingestion workflow from main, with the held-out file. The owner said "Check and publish" in chat; the AI developer approved the production gate for both runs.

| Step | Run | Result |
|---|---|---|
| Dry run | 47371200355 | Passed, no writes |
| Publish | 47371452412 | Passed: draft, held-out checks, review-ready, published |

Checked in production afterwards (read-only queries): target `software-powerpoint-fundamentals` and version `POWERPOINT-PILOT-1` are published; one lesson (`2d35d1fc-8b55-46ad-a4d3-cfa6e1ae3f6e`) with six blocks, ten questions and three concepts; twelve held-out checks, four on each concept.

Checked on the live site as a guest, in one desktop browser: the course page offers the diagnostic ("12 eligible items across 3 core concepts") and the lesson opens. A diagnostic taken to the end with planned answers (4 of 8 right) scored each concept as answered: slide titles 0%, outline 50%, slide layouts 100%. There were no console errors. Not tried signed in or on a phone.

**Subject:** migration `20261211030000_powerpoint_course_subject.sql` (RACCHUS/LearningApp#527) gives the course `computer-sciences`. Guarded deploy from `c3df5341` on 2026-12-04 on the owner's "Check and deploy", deployment id `2026-12-04T16:32:26.042425Z`, one migration applied, production 221/221 with exact parity. On the live site, as a guest, the Library's "Computing & Information Technology" page lists PowerPoint beside Excel, Word and Programming Fundamentals. No published catalog target is without a subject. No web release was needed.

## Slice 3: Google Sheets Fundamentals (`SHEETS-PILOT-1`)

Started 2026-12-04 on the owner's "Yes, Google Sheets". Published the same day.

### What a learner gets

One lesson, *Reliable Totals in Google Sheets*, in the new target `software-google-sheets-fundamentals` (type `course`):

- instructions for building a small plant-sale table in the real Google Sheets, totalling it with SUM, naming a version, spoiling a total on purpose and restoring the version;
- twelve practice questions and six flashcards;
- a self-checked hands-on task with a nine-point rubric (one point optional);
- sixteen held-out check questions, all single-choice, four on each of four concepts.

Nothing is uploaded and no Google account is connected. LearningApp does not see the spreadsheet.

### Decisions

| Decision | Reason |
|---|---|
| Three concepts are Excel's, word for word: `spreadsheet-cell-reference`, `spreadsheet-range-summation`, `spreadsheet-formula-recalculation` | The knowledge is the same, so there is one record of it. This is the first time two courses share a concept |
| One new concept, `document-version-history`, named without the product | Excel's lesson doesn't teach it, and it matters most in software that saves by itself. A later Google Docs or Word for the web lesson can reuse it |
| Four concepts, not three | Results are stored per concept, so a learner's Excel results count in this course too. With three of four concepts shared, Excel results alone cover 75% of it, and the top band needs 80%. A learner can't be shown as strong in Google Sheets without answering anything on version history |
| No `.xlsx` check for this course | The workbook check is wired to one exercise and one application. The earlier plan for this slice needed engine work and files exported by a Google account; the owner asked for the self-checked form instead |
| A self-checked rubric that awards nothing, no feature switch, subject set after publishing | The same reasons as for Word and PowerPoint |
| The lesson is tagged `formulas`, not `spreadsheet` | The tag `spreadsheet` attaches the short help lesson "Showing percentages in Excel". A test keeps it off |

### Validation strategy

- **Facts.** The steps were checked against Google Docs Editors Help (reference only; no text copied): version history, formulas, SUM, quick sums, naming a file, sheet tabs, keyboard shortcuts and screen reader use. **Nobody ran Google Sheets.** What no page confirmed is listed in `content/reviews/google-sheets-plant-sale-v1/README.md`. The most important item: that naming the newest version keeps it as it was while the spreadsheet changes.
- **Independent AI review (D-16).** A different model (Claude Sonnet 5.5) reviewed the questions, comparing them with the Excel course's too, and, separately, the lesson and task. Evidence: `content/held_out/reviews/google_sheets_fundamentals/` and `content/reviews/google-sheets-plant-sale-v1/`.
- **Mechanical checks.** The same as for Word. Six questions have computed answers. New tests: the three concepts are the same in both manifests, and a concept that appears in two manifests must be written the same way in both, because ingestion keeps the definition it stored first.
- **On a separate local database** with all 221 migrations and both the Excel and the Google Sheets course published: each of the four concepts exists once; the Excel course is unchanged (11 servable checks on three concepts); each course's diagnostic serves only its own questions. A signed-in test learner took the Excel diagnostic (8 of 8 correct). The Google Sheets course then showed three of four concepts assessed and its objective as "Building". The learner then took the Google Sheets diagnostic with the two version history questions wrong: 0% on that concept, 100% on the other three, and the answers of both diagnostics added up per concept.
- **In the app.** "Learning help" in the Google Sheets lesson offers the Excel lesson as another lesson on the topic. The lesson was also opened at phone width.
- **Demand.** `data/research/opportunities/google-sheets-fundamentals.yaml`: Google Sheets was listed in 53,396 of 46,885,153 US job postings in 2025 (O*NET OnLine), about one for every 60 that list Excel. The course was built because the plan names it and it tests concept sharing, not because of demand.

### Published (2026-12-04)

Merged in RACCHUS/LearningApp#529 (`f900512e`) and published through the controlled curriculum ingestion workflow from main (`0e6cabe9`), with the held-out file. The owner said "Check and publish" in chat; the AI developer approved the production gate for both runs.

| Step | Run | Result |
|---|---|---|
| Dry run | 47392788265 | Passed, no writes |
| Publish | 47393048396 | Passed: draft, held-out checks, review-ready, published |

Checked in production before and after (read-only queries): target `software-google-sheets-fundamentals` and version `SHEETS-PILOT-1` are published; one lesson (`075a357e-a71e-446e-8c82-91715e486fd2`) with twelve questions and four concepts; sixteen held-out checks, four on each concept. The three concepts shared with Excel are the same rows as before, unchanged, and no second copy exists. `EXCEL-PILOT-8` still has its fifteen checks.

Checked on the live site as a guest, in headless Chromium at desktop width: the Library lists the course, its page offers the diagnostic ("16 eligible items across 4 core concepts") and the lesson opens. A diagnostic taken to the end with both version history questions wrong on purpose scored that concept 0% and the other three 100%. "Close report" returned to the course page. There were no console errors. Not tried signed in or on a phone, so adding up a learner's Excel and Google Sheets results was seen on the local database only.

**Subject:** migration `20261212020000_google_sheets_course_subject.sql` (RACCHUS/LearningApp#531) gives the course `computer-sciences`. Guarded deploy from `8b2866a8` on 2026-12-04 on the owner's "Check and deploy", deployment id `2026-12-04T18:36:46.734821Z`, two migrations applied (this one and `20261212010000`, see "Found on the way"), production 223/223 with exact parity. On the live site, as a guest, the Library's "Computing & Information Technology" page lists Google Sheets beside Excel, PowerPoint, Word and Programming Fundamentals, and a search for "google sheets" finds the course and its lesson. No published catalog target is without a subject. No web release was needed. Tested before that on a separate local database with all 223 migrations: the course gets the subject, no other course changes, a subject that is already set is kept, and the migration stops with an error if the subject does not exist.

### Not tested

- Google Sheets itself, on any computer or phone.
- A real screen reader. The lesson says that no keyboard or screen reader route through the version history is known and what to leave out.
- Any learner. No one has used the lesson yet.

### Found on the way

After a first diagnostic with every answer correct, the course page's overall label said "Needs Reinforcement", although no concept was in that group. It was the same for Excel and not caused by this course: the overall score gives a concept full weight only after five answers, and anything under 0.60 got that label. **Fixed separately (RACCHUS/LearningApp#530) and in production since 2026-12-04:** with migration `20261212010000_readiness_little_evidence.sql` a low score means "Needs Reinforcement" only when the answers given average under 60%. Otherwise the label is "Developing". In production the function was read back and its grants are unchanged; the new label was seen on a local database only, not with a real account. The app's own calculation for exam parts follows the same rule since the web release below.

Two display faults seen while testing these courses were fixed in RACCHUS/LearningApp#533. Signed out, the Skills page showed the raw error "User must be authenticated"; it now asks the visitor to log in, and the results load again when the user changes. The Learn page called the outline of every goal an "Exam outline"; it now says "Outline".

**Web release (2026-12-04, 19:48 UTC)** from `36857f88` on the owner's "Check and release", `main.dart.js` `db58e527` (before: `d30753f9`). The same build was tested on a preview address first. On the preview and on the live site, as a guest in headless Chromium: Learn, Skills, Library, the Google Sheets lesson and course page, Learn with that course as the goal, and its outline. The app's read of `user_curriculum_resources` is refused for guests (401), as it was before this release; the app expects that. Signing in was tried on a local database only.

## Phase 3 exit criteria

| Criterion | Where it stands |
|---|---|
| A new software title can be added through seed, config and content changes with **zero changes to the shared learning engine** | **Shown for a content-only title.** The Word slice touches `content/`, `data/` and `docs/`, plus one line in a test's list of manifests. No file under `lib/`, `supabase/` or the ingestion tools changed. PowerPoint was added the same way, apart from the one-row subject migration that every new course needs. **Not shown for a title with a checked file:** the workbook check is wired to one exercise (the attempt table's `exercise_id` constraint, the function and the lesson card all name `excel-budget-total-v1`), so a second checked exercise needs engine work |
| No duplicate skill nodes because an equivalent skill appears in another product | **Shown in production (2026-12-04).** Google Sheets reuses three of Excel's concepts. With both courses published, each concept exists once. That a learner's checks from both courses add to the same record was seen on a local database only (slice 3). A result per concept doesn't say which application the answers came from: it says "can sum a range", never "can use Google Sheets". The application is recorded only for Excel's workbook check |
| Every competency claim can be traced to accepted evidence and an identified assessment method | **Holds today.** The only verified claims are Excel workbook-check rows, each carrying the activity, its version, the source kind, the software context and the file's fingerprint. Word, PowerPoint and Google Sheets make no verified claim. Readiness for these titles is meant to come from held-out checks whose reviews are recorded per item, and a learner could not take those checks until each course had a third concept (see "The fix"). From `WORD-PILOT-3` and `EXCEL-PILOT-8` each check is evidence on the one concept it tests |

## What comes next

0. ~~Make the readiness checks reachable for Word and Excel.~~ Done and live (2026-12-03). Prealgebra has the same gap and belongs to the open-textbook work. Each check now names the concept it tests (see "The second fix"). The two CLEP courses were given the same fix afterwards ([HELD_OUT_CHECKS_DESIGN.md](../content_intelligence/HELD_OUT_CHECKS_DESIGN.md)).
1. **PowerPoint:** done (slice 2 above).
2. **Google Sheets:** done (slice 3 above). A checked file for Google Sheets would still need engine work (more than one exercise per attempt, the software context taken from the exercise) and fixtures exported by real Google Sheets, so a Google account, which is the owner's to provide.
3. A `.docx` check for Word only if learners use the Word lesson.

None of these is promised by a date.
