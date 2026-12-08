# Independent AI review: "Getting the job" (next steps NS-2)

Reviewer: Claude Sonnet 5.5 (`claude-sonnet-5-5`), a different model from the author (Claude Opus 5.5). It ran as an independent subagent on 2026-12-08 under decision D-16 and had not seen any earlier review. No person reviewed this.

**What it reviewed.** All 36 items in `content/gated_lessons/getting_the_job.json`: 15 tips, 8 flashcards and 13 practice questions.

**What it checked.** For each tip, it checked every number, sample, finding, date and legal duty against the cited source, which it read itself (`sources_read.md`). It also checked whether the wording overstates the evidence and whether the evidence label fits. For each card, it checked accuracy. For each question, it checked that the marked answer is right, that no other option is also right, and that the explanation matches the source.

**First pass: 28 approved, 8 needed changes (`review.json`).** The author made all 8 changes:

| Item | Problem | Change |
|---|---|---|
| Tip 103, telling people you know | "More likely to be hired" covers three of the nine firms. The LinkedIn experiments varied which contacts the site suggested; they did not test telling people you're looking. | Names the quit result for all nine firms and the hiring result where records existed. Describes the experiment accurately, frames the advice as drawn from it, and changes the label to **moderate**. |
| Tip 104, searching online | The working paper uses the 2008–09 survey wave of 24–28-year-olds. "Found a job 25% faster" should be about 25% less time out of work. | "Young adults in their mid-twenties in the late 2000s" (the published abstract and the working paper give different years, so none are named). "Out of work about 25% less time." |
| Tip 106, skills with examples | Both NACE surveys are of employers hiring college graduates. | Says so. |
| Tip 108, structured interviews | "So many employers use them" is not in either source. "Practice helps" states a cause from a study that was not an experiment. | Removed. Now says practice *goes with* higher scores, and that the study was not an experiment. |
| Tip 109, STAR | The study was of "what would you do" interviews, so it does not support STAR. | Says the study did not test STAR or "tell me about a time" questions. |
| Tip 110, learning pays off slowly | The study was of government programs, not self-study, and results for young people were less positive. | Adds the young-people result. No longer equates the app with those programs. |
| Tip 115, American Job Centers | The page never says the services are free. | Drops "free" and says to ask what anything costs. |
| Question 310 | "Tailored" is not in Van Hooft. | Removed. |

The author also took two of the optional notes. Tip 101 explains "odds" in plain words, and the three rehearsal cards now point at the STAR tip.

**Re-check: 36 approved, 0 needing changes.** The reviewer re-read the ten changed items against the same sources. Its one caveat: its tool could not show the DOL sentence on finding training. The author then read the DOL topic page in a browser on 2026-12-08: American Job Centers "help people search for jobs, find training". That page is now a second source on tip 115.

**Who checked what** is also recorded in the lesson's `freshness.checks`: the author's source reading, then this review (result `changed`).
