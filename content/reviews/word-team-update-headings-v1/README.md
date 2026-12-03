# Independent AI review: Word lesson and task `word-team-update-headings-v1` (2026-12-02)

Reviewer: Claude Sonnet 5.5 (`claude-sonnet-5-5`), a separate model from the author (Claude Fable 5.2), run as independent subagents under decision D-16. No person reviewed the lesson. Checklist: Word facts, consistency, clarity, honesty (no verification, credit or affiliation implied), completeness of the rubric, accessibility and originality. Scope: the lesson's blocks, flashcards, terms and concepts in `content/word_fundamentals.yaml`. The questions were reviewed separately (`content/held_out/reviews/word_fundamentals/`).

- `review.json`: first pass, changes required. All five Microsoft pages were fetched. Accessibility failed: the four style checks relied on seeing a style outlined in the gallery; the only shortcuts were for Windows and Title had no keyboard route; the restyle check was required but needs desktop Word; "More arrow" was Windows wording. Suggestions taken: a check that the ten lines are present in order, saying a style applies to the whole line, naming the file in Word for the web, softer wording in the callout and "leaves a gap in the outline".
- `review2.json`: second pass by a fresh reviewer, changes required. The four changes were applied, but the non-visual check and the Title keyboard route exist only in Word for Windows, and the lesson did not say so.
- `review3.json`: the same reviewer after that was stated in the lesson. Approved. Two wording notes from it were applied afterwards: step 8 of the fallback text now says "the start of that heading", as the criterion does, and the new paragraph says "outlines" where it said "marks".

What the reviewers could not confirm from Microsoft's pages, with the second reviewer's own confidence:
- the Style Name box in the Apply Styles pane shows the style the cursor is in, and typing a style name there and pressing Enter applies it (about 90%). Microsoft's shortcut list gives Ctrl+Shift+S as "Display the Apply Styles task pane". The author tried to read the pane in desktop Word 16 by automation and could not;
- in Word for the web a document is named by selecting its name at the top of the window (about 85%);
- selecting a heading in the Navigation pane puts the cursor at the start of that heading (about 80%);
- Word for the web has a headings pane on the View tab (about 70%); the lesson says only that it "can look different there".

What the author checked in desktop Word 16 for Windows, by automation: a style applied with the cursor in a line and nothing selected covers the whole line; Title and Normal have no heading level, while Heading 1 and Heading 2 have levels 1 and 2; changing the Heading 1 style's colour recolours every Heading 1 paragraph and no Heading 2 paragraph.

Nobody has tried the lesson in Word for Mac, in Word for the web or with a screen reader.
