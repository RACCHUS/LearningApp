# FIO-13 independent review (2026-12-11)

Reviewer: claude-sonnet-5-5. Author: claude-opus-5-5. Scope: 120 USCIS civics items, 26 CFPB credit items, the lesson text of the civics, credit and health manifests.

## Method

1. Blind pass. I answered all 146 items from keyless copies (the prompt and options only) and saved the answers (`blind_answers_civics.json`, `blind_answers_cfpb.json`) before opening any keyed file or manifest.
2. Keyed pass. For each civics item I compared the key with the official answers for that question in `data/source_texts/uscis-civics-2025-m1778.json`, checked every distractor against that question's full official list and against general history and law, and checked that the stem asks what the official question asks. For CFPB items I fetched en-309, en-315, en-318, en-5 and en-314 myself and compared key, distractors and explanation with them. The fetch tool returns summaries and quotes of at most 125 characters, so long passages could be checked for meaning and short phrases, not word for word.
3. Lessons were read against the official list, the USCIS study-for-the-test and test-updates pages, the CFPB pages and the three MedlinePlus summaries. The first-aid summary was fetched sentence by sentence.

## Findings

Blind result: my blind answer matched the key on all 146 items (120 civics, 26 CFPB). Every civics key is on the official list for its question. Keys are spread evenly by position in civics (30 each); the key is the single longest option in 38 of 120 civics items (32 percent, against 25 percent expected) and the single shortest in 28, a mild lean toward long keys, not enough to give answers away. In the CFPB items the key is never strictly the longest.

Two items need a change. `civ25-q098` ("When did all men get the right to vote?"): the distractor "After World War II" is arguable, since Native American men became citizens in 1924, Asian immigrant men could naturalize only from 1952 and Black men in the South were kept from the polls until the 1960s. `cfpb-cs-1-h` (30 percent of credit limit): "less than 50/75/90 percent" is also literally true of a person who uses less than 30 percent, so the stem should ask for the guideline figure, not a "less than" bound. A few approved items carry notes (q036, q102, cs-1-g, cs-1-i, cs-1-j).

Lessons: three need fixes. The civics "Congress" practice answers point to senate.gov and house.gov, which USCIS lists for the 2008 test; for the 2025 test it links congress.gov/members. The first civics lesson says the 65/20 test needs 6 right; the USCIS page I fetched gives 10 questions but no pass mark for it. The health "Keeping food safe" lesson says safe steps "prevent most of it" (the summary says "can prevent foodborne illness") and its practice answer adds a "use a different board" instruction that is not in the summary; this is a T3 lesson and must not go beyond the summary. The first-aid and sun lessons are faithful to their summaries, the health manifest has no graded question, flashcard or image, all 128 civics flashcard fronts equal the official questions, and the eight changing answers (23, 29, 30, 38, 39, 57, 61, 62) are never given as a fixed answer or graded.

Source records (Part A) are in `data/external_resources/reviews/2026-12-11_fio13-sources.json`: the quoted terms match what I could confirm, but the MedlinePlus quote is a spliced list with a stray ".;", and the MedlinePlus url prefixes miss the Spanish images path and the legacy www.nlm.nih.gov/medlineplus address.

## Pass 2

Verdict: approved. I answered civ25-q098 and cfpb-cs-1-h blind first (2 and 3); both match the keys. I checked each pass-1 fix against the official list, the CFPB page, the USCIS pages and the MedlinePlus pages. The civics 65/20 line, the congress.gov/members answers, the food safety lesson, the source records and the audit edits are all correct. uscis, cfpb and medlineplus are approved with a decided_by line, as I read their terms. I could not see the browser-only checks (tabs, images); nothing I fetched contradicts them. `verify_content_sources.py` passes and the civics manifest tests pass.
