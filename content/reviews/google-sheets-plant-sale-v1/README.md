# Independent AI review: Google Sheets lesson and task `google-sheets-plant-sale-v1` (2026-12-04)

Reviewer: Claude Sonnet 5.5 (`claude-sonnet-5-5`), a separate model from the author (Claude Opus 5.5), run as independent subagents under decision D-16. No person reviewed the lesson. Checklist: Google Sheets facts, consistency, clarity, honesty (no verification, credit or affiliation implied), completeness of the rubric, accessibility and originality. Scope: the lesson's blocks, flashcards, terms and concepts in `content/google_sheets_fundamentals.yaml`. The questions were reviewed separately (`content/held_out/reviews/google_sheets_fundamentals/`).

- `review.json`: first pass, changes required. Clarity and accessibility failed: no way out of the version history was given, nor how to move between cells, nor a warning to press Esc before clicking another cell; and the lesson did not say that no keyboard or screen reader route through the version history is known, or what a learner who can't use it should do.
- `review2.json`: second pass by a fresh reviewer, changes required. The button for a new spreadsheet has more than one name, the version view hides unchanged rows until you ask for them, and the check on names needed the same way out as the checks on the version history.
- `review3.json`: the same reviewer after those changes. Approved. Its optional wording notes were not applied.

After the approval one tag was changed, `spreadsheet` to `formulas`, because the old one offered an Excel help lesson on percentages here. No text a learner reads was changed.

**Nobody has tried the lesson in Google Sheets**, on any computer, phone or screen reader. The author and the reviewers had no Google account to use. The reviewers read eight or nine of Google's help pages, which describe the steps. These points are on no page they read and rest on the author's and the reviewers' knowledge:

- that the newest entry in the version list can be named, and stays as it was when the spreadsheet changes afterwards (the help describes naming an earlier version);
- the back arrow that leaves the version history (the lesson also gives another way back);
- that Esc leaves a cell as it was, and that clicking another cell while a formula is open can add it to the formula;
- that SUM leaves out words, and that words sit at the left of a cell and numbers at the right;
- that a copy can be deleted in Google Drive, and that a work or school organization may be able to see a file.

The first of these matters most, because the hands-on task depends on it. If it is wrong, the rubric's check on the restored version shows it and tells the learner to type the formula again.
