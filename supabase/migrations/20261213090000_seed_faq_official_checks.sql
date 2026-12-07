-- =============================================================================
-- Built-in FAQ answers checked against the official text (content freshness)
--
-- The regulated FAQ answers (OSHA, EPA and Florida licensing) were checked
-- against the official rules and statutes on 6 December 2026. Several were
-- wrong (for example the Florida cosmetology CE breakdown, the confined-space
-- toxic limits and the heat "mandates"). The corrected text and a record of
-- each check live in data/seed_faqs/seed_faqs_manifest.json and
-- lib/data/seed_faqs_catalog.dart.
--
-- Seed FAQs 001-018 are also published from the database. This migration:
--   1. Redefines public.seed_pilot_community_faqs with the manifest's text,
--      so a later run cannot bring the old answers back. Its logic, checks and
--      grants are unchanged from 20261030000000_harden_seed_pilot_matching.sql.
--   2. Updates the published seeded questions and accepted answers for the
--      checked FAQs in place, only where the text differs. Learner-written
--      answers are never touched.
-- =============================================================================

create or replace function public.seed_pilot_community_faqs(p_author_id uuid default null)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_author_id uuid;
  v_count integer := 0;
  v_q_id uuid;
  v_seed record;
begin
  -- Enforce authorization: caller must be a verified administrator or service role
  if auth.uid() is not null then
    if not private.is_admin() then
      raise exception 'Access denied: only administrators may invoke seed_pilot_community_faqs'
        using errcode = '42501';
    end if;
  elsif coalesce(auth.jwt()->>'role', '') <> 'service_role' and session_user <> 'postgres' then
    raise exception 'Access denied: only administrators may invoke seed_pilot_community_faqs'
      using errcode = '42501';
  end if;

  -- Resolve author id
  if p_author_id is not null then
    v_author_id := p_author_id;
  else
    select user_id into v_author_id
      from public.moderation_roles
     where role = 'admin'
     limit 1;
  end if;

  if v_author_id is null then
    return 0;
  end if;

  -- Check existence in auth.users
  if not exists (select 1 from auth.users where id = v_author_id) then
    return 0;
  end if;

  perform set_config('community.internal_counter_update', 'true', true);

  -- 18 pilot FAQs, generated from data/seed_faqs/seed_faqs_manifest.json
  -- (answer || ' Source: ' || citation). tool/verify_content_freshness.py keeps them equal.
  for v_seed in (
    select
      'seed-faq-001' as seed_key,
      'What is the CVC pattern in phonics and how is it taught?' as title,
      'What does the CVC acronym stand for, and why is it considered the foundational pattern in early phonics instruction?' as body,
      'literacy.cvc.basics' as concept_id,
      'CVC stands for Consonant-Vowel-Consonant (e.g., "cat", "pin", "sun", "bed", "fog"). In CVC words, the single vowel in the middle always makes its short vowel sound. Blending these three distinct phonemes (onset, vowel nucleus, and coda) is the core initial milestone in phonemic decoding before learners progress to consonant blends, vowel teams, or silent-e patterns. Source: National Reading Panel & Evidence-Based Reading Research. Verified October 2026. Note: Platform-curated educational reference.' as answer_body
    union all select
      'seed-faq-002',
      'How do sight words differ from decodable words?',
      'Why are high-frequency words often called sight words, and should learners sound them out or memorize them?',
      'literacy.sight_words',
      'Decodable words follow transparent phonetic rules that learners can sound out letter by letter using taught grapheme-phoneme correspondences. High-frequency "sight words" (such as "the", "was", "said", "of") often contain irregular or advanced spelling patterns. Modern evidence-based reading instruction recommends "orthographic mapping"—pointing out the regular sound parts while explicitly highlighting the irregular "heart" sounds, enabling instantaneous word retrieval without pure rote memorization. Source: National Reading Panel & Evidence-Based Reading Research. Verified October 2026. Note: Platform-curated educational reference.'
    union all select
      'seed-faq-003',
      'What is the difference between continuous blending and segmented blending?',
      'When teaching a struggling reader to blend letter sounds into words, what is continuous blending and why is it recommended?',
      'literacy.phonics.blending',
      'Segmented blending pauses between each individual sound (e.g., /s/ ... /a/ ... /t/), which places heavy demands on working memory. Continuous blending (also called additive or connected phonation) stretches continuous sounds smoothly into one another without pausing (e.g., "ssssaaaat"). Research indicates continuous blending significantly reduces memory drop-off and error rates for early and struggling readers. Source: National Reading Panel & Evidence-Based Reading Research. Verified October 2026. Note: Platform-curated educational reference.'
    union all select
      'seed-faq-004',
      'What is a consonant digraph versus a consonant blend?',
      'What distinguishes consonant digraphs like "sh" and "th" from consonant blends like "bl" and "st"?',
      'literacy.digraphs',
      'A consonant digraph consists of two letters that team together to represent a single, unique phoneme (e.g., "sh" in "ship", "th" in "thin", "ch" in "chin", "ck" in "duck"). In contrast, a consonant blend consists of two or three consonants where each letter retains its own distinct individual sound that can still be heard when spoken together (e.g., /b/ and /l/ in "black", /s/ and /t/ in "stop"). Source: National Reading Panel & Evidence-Based Reading Research. Verified October 2026. Note: Platform-curated educational reference.'
    union all select
      'seed-faq-005',
      'How does onset-rime awareness support phonological development?',
      'Why is dividing words into onset and rime beneficial for pre-readers and developing spellers?',
      'literacy.rhyming',
      'In phonological awareness, the "onset" is the initial consonant sound before the vowel (e.g., /c/ in "cat"), and the "rime" is the vowel and any subsequent consonants (e.g., "-at"). Recognizing common rimes (word families like "-at", "-in", "-op") accelerates reading fluency because learners can rapidly map and read dozens of new words by simply swapping the onset consonant. Source: National Reading Panel & Evidence-Based Reading Research. Verified October 2026. Note: Platform-curated educational reference.'
    union all select
      'seed-faq-006',
      'How does the silent-e (split digraph) change vowel sounds in English?',
      'What is the phonics principle behind the "magic e" or silent-e pattern in words like "hop" vs "hope"?',
      'literacy.silent_e',
      'In the VCe (Vowel-Consonant-e) pattern, the final silent "e" signals that the preceding vowel represents its long vowel sound (saying its name) rather than the short vowel sound heard in closed CVC syllables (e.g., "cap" becomes "cape", "pin" becomes "pine", "tub" becomes "tube"). Linguistically, this is a split vowel digraph, where the two vowel letters work together across the intervening consonant. Source: National Reading Panel & Evidence-Based Reading Research. Verified October 2026. Note: Platform-curated educational reference.'
    union all select
      'seed-faq-007',
      'What are the five levels of the Hierarchy of Controls in workplace safety?',
      'Under NIOSH and OSHA standards, how should employers prioritize hazard mitigation methods?',
      'workplace.safety.ppe',
      'The Hierarchy of Controls prioritizes hazard mitigation from most to least effective: 1) Elimination (physically remove the hazard); 2) Substitution (replace the hazard with a safer alternative); 3) Engineering Controls (isolate people from the hazard, e.g., machine guards, ventilation); 4) Administrative Controls (change the way people work through procedures, training, and signs); and 5) Personal Protective Equipment (PPE: gloves, respirators, hard hats, earplugs). PPE is the last line of defense, not the first. Source: NIOSH Hierarchy of Controls (CDC/NIOSH). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not replace employer site safety training.'
    union all select
      'seed-faq-008',
      'What information must be included on an OSHA-compliant GHS chemical safety label?',
      'What are the mandatory elements required on hazardous chemical container labels under OSHA''s Hazard Communication Standard?',
      'workplace.safety.hazcom',
      'Under OSHA''s Hazard Communication Standard (29 CFR 1910.1200, aligned with the Globally Harmonized System and updated by the final rule of May 20, 2024), labels on shipped containers of hazardous chemicals must include: 1) Product identifier; 2) Signal word (''Danger'' for the more severe hazards, ''Warning'' for the less severe); 3) Hazard statement(s); 4) Pictogram(s): a black hazard symbol on a white background inside a red square frame set on its point; 5) Precautionary statement(s); and 6) The name, U.S. address and U.S. telephone number of the chemical manufacturer, importer or other responsible party. The 2024 update is phased in: manufacturers, importers and distributors had until May 19, 2026 for substances and have until November 19, 2027 for mixtures; employers had until November 20, 2026 for substances and have until May 19, 2028 for mixtures. Source: OSHA Hazard Communication Standard (29 CFR 1910.1200(f)(1), (j) and Appendix C). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not replace employer site safety training.'
    union all select
      'seed-faq-009',
      'What is the PASS method for operating a portable fire extinguisher?',
      'What four-step sequence should workers follow when using a portable fire extinguisher during an incipient-stage fire?',
      'workplace.safety.fire',
      'OSHA''s portable fire extinguisher guidance uses the P.A.S.S. technique: 1) Pull the pin, which also breaks the tamper seal; 2) Aim low, pointing the nozzle (or its horn or hose) at the base of the fire; 3) Squeeze the handle to release the extinguishing agent; 4) Sweep from side to side at the base of the fire until it appears to be out, then watch the area and repeat steps 2 to 4 if it re-ignites. Only fight a fire in its incipient (beginning) stage: identify a safe evacuation path before approaching, never let the fire, heat or smoke come between you and that path, and evacuate immediately if the extinguisher runs empty, the fire grows beyond the incipient stage, or you have any doubt. Source: OSHA Evacuation Plans and Procedures eTool: Fire Extinguisher Use; OSHA 29 CFR 1910.157. Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not replace employer site safety training.'
    union all select
      'seed-faq-010',
      'What is Lockout/Tagout (LOTO) and why is it mandatory during machinery maintenance?',
      'Under OSHA standard 29 CFR 1910.147, what is the primary purpose of hazardous energy control procedures?',
      'workplace.safety.lockout_tagout',
      'Lockout/Tagout (29 CFR 1910.147) sets minimum requirements to prevent the unexpected energization, start-up or release of stored energy while machines and equipment are serviced or maintained. A lockout device uses a positive means, such as a key or combination lock, to hold an energy-isolating device in a safe position. A tagout device is a prominent warning tag, securely attached, showing that the equipment may not be operated until the tag is removed. Each lock or tag must be removed by the employee who applied it; the standard allows the employer to direct removal only under specific documented procedures when that employee is not available. Source: OSHA Standard 29 CFR 1910.147. Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not replace employer site safety training.'
    union all select
      'seed-faq-011',
      'What are the primary OSHA walking-working surface requirements for housekeeping?',
      'How should walkways, aisles, and floors be maintained in commercial and industrial workspaces to prevent fall injuries?',
      'workplace.safety.slips_trips_falls',
      'Under OSHA 29 CFR 1910.22, all places of employment, passageways, storerooms, service rooms and walking-working surfaces must be kept clean, orderly and sanitary. Each workroom floor must be kept clean and, to the extent feasible, dry. Where wet processes are used, drainage must be maintained and, to the extent feasible, dry standing places such as false floors, platforms and mats must be provided. Walking-working surfaces must be kept free of hazards such as sharp or protruding objects, loose boards, corrosion, leaks, spills, snow and ice. Source: OSHA Standard 29 CFR 1910.22. Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not replace employer site safety training.'
    union all select
      'seed-faq-012',
      'What core components are required in an OSHA Emergency Action Plan (EAP)?',
      'When an employer is required to have an Emergency Action Plan under 29 CFR 1910.38, what procedures must be documented?',
      'workplace.safety.emergency_action',
      'Under 29 CFR 1910.38(c), an OSHA Emergency Action Plan must include at least: 1) Procedures for reporting a fire or other emergency; 2) Procedures for emergency evacuation, including the type of evacuation and exit route assignments; 3) Procedures for employees who remain to operate critical plant operations before they evacuate; 4) Procedures to account for all employees after evacuation; 5) Procedures for employees performing rescue or medical duties; and 6) The name or job title of every employee who may be contacted for more information about the plan or an explanation of their duties under it. The plan must be in writing, kept in the workplace and available to employees for review; an employer with 10 or fewer employees may communicate it orally. Source: OSHA Standard 29 CFR 1910.38. Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not replace employer site safety training.'
    union all select
      'seed-faq-013',
      'What are the continuing education (CE) requirements for Florida Cosmetology license renewal?',
      'How many continuing education hours are required by the Florida Board of Cosmetology for biennial license renewal?',
      'licensure.cosmetology.ce',
      'Under Section 477.019, Florida Statutes, and Rule 61G5-32.001, Florida Administrative Code, Florida cosmetologists must complete 10 hours of Board-approved continuing education each two-year renewal period. Licenses fall into two renewal groups: Group 1 expires October 31 of odd-numbered years and Group 2 expires October 31 of even-numbered years. The 10 hours are: 1 hour HIV/AIDS; 3 hours sanitation and sterilization; 0.5 hour OSHA regulations; 0.5 hour workers'' compensation; 2 hours state and federal laws and rules; 1 hour chemical makeup as it relates to hair, skin and nails; 1 hour environmental issues; and 1 hour elective related to cosmetology. The Board proposed an update to this rule in March 2026, so check the Board''s current requirements before renewing. Source: Florida Board of Cosmetology (Rule 61G5-32.001, F.A.C.; § 477.019, Fla. Stat.). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not constitute legal counsel or regulatory endorsement.'
    union all select
      'seed-faq-014',
      'What are the work and in-service training requirements to renew a Florida CNA certificate?',
      'How does a Certified Nursing Assistant maintain an active license with the Florida Board of Nursing?',
      'licensure.cna.renewal',
      'Under Section 464.203, Florida Statutes, and Rule 64B9-15.011, F.A.C., a Florida Certified Nursing Assistant must complete at least 24 hours of in-service training each two-year renewal period (prorated at 1 hour per month for someone certified partway through). The hours must include: bloodborne pathogens and infection control; domestic violence; medical record documentation and legal aspects for nursing assistants; resident rights; communication with cognitively impaired clients; CPR skills; and medical error prevention and safety. Certification can be renewed unless 24 consecutive months pass without nursing-related services for pay; after that, the person must complete a new training and competency evaluation program or a new competency evaluation program. Keep in-service records for 4 years; do not send certificates to the Board. Source: Florida Board of Nursing (Rule 64B9-15.011, F.A.C.; § 464.203, Fla. Stat.). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not constitute legal counsel or regulatory endorsement.'
    union all select
      'seed-faq-015',
      'What is the first-renewal post-licensing requirement for Florida Real Estate Sales Associates?',
      'What coursework must a newly licensed Florida real estate sales associate complete before their initial license expiration date?',
      'licensure.real_estate.post_licensing',
      'Under Section 475.17(3), Florida Statutes, and Rule 61J2-3.020, F.A.C., a newly licensed sales associate must complete the Commission-prescribed post-licensing education, which may not exceed 45 classroom hours of 50 minutes each including the end-of-course exam (a grade of 75% or higher is needed), before the first renewal after initial licensure. If it is not completed in time, the license is considered null and void; to practice again, the person must complete the pre-licensing course and pass the state exam again. The Commission may allow up to 6 extra months only for individual physical hardship, and the requirement does not apply to someone with a 4-year or higher degree in real estate from an accredited institution. Source: Florida Real Estate Commission (Rule 61J2-3.020, F.A.C.; § 475.17, Fla. Stat.). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not constitute legal counsel or regulatory endorsement.'
    union all select
      'seed-faq-016',
      'How does license reciprocity work for Florida Certified Electrical Contractors?',
      'Does the Florida Electrical Contractors'' Licensing Board (ECLB) grant reciprocal recognition to electrical licenses from other states?',
      'licensure.electrical.reciprocity',
      'Florida law offers certification by endorsement, not reciprocity, for electrical and alarm system contractors licensed elsewhere (Section 489.511(5), Florida Statutes). An applicant may qualify in one of three ways: 1) passing a national, regional, state or U.S. territorial licensing exam substantially equivalent to Florida''s; 2) holding a valid license from another state or territory whose issuing criteria were substantially equivalent to Florida''s certification criteria at the time; or 3) having held a valid, current license from another state or territory for at least 10 years before applying, for the same or a similar license, and applying while it is active or within 2 years after it was last active. Endorsement applicants must still meet the section''s other certification requirements, and electrical and alarm system contractors must complete a 2-hour course on the Florida Building Code. Source: Florida Electrical Contractors'' Licensing Board (§ 489.511, Fla. Stat.). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not constitute legal counsel or regulatory endorsement.'
    union all select
      'seed-faq-017',
      'What training hours are required for the Florida Class D Security Officer License?',
      'Under Florida Chapter 493, what curriculum and hours must an applicant complete to earn a Class D Security Officer License?',
      'licensure.security_guard.class_d',
      'Under Section 493.6303, Florida Statutes, an applicant for a Class ''D'' Security Officer License must complete at least 40 hours of professional training at a school or training facility licensed by the Florida Department of Agriculture and Consumer Services (FDACS); live online instruction is allowed. Rule 5N-1.140, F.A.C., sets the subjects through FDACS''s Security Officer Training Curriculum Guide and ends the course with a test of at least 2 hours and 170 questions (128 correct answers to pass). The license is renewed every two years (Section 493.6113). Someone whose license has been expired for a year or more must complete the 40 hours again before a new license is issued. Source: Florida Department of Agriculture and Consumer Services (§ 493.6303, Fla. Stat.; Rule 5N-1.140, F.A.C.). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not constitute legal counsel or regulatory endorsement.'
    union all select
      'seed-faq-018',
      'What experience qualifications are required for the Florida Certified General Contractor (CGC) exam?',
      'What combination of education and four years of commercial construction experience is required by the Florida CILB?',
      'licensure.construction.general_contractor',
      'Under Section 489.111, Florida Statutes, and Rule 61G4-15.001, F.A.C., a Certified General Contractor applicant qualifies for the exam through one of these routes: 1) a 4-year degree in engineering, architecture or building construction plus 1 year of proven experience; 2) 4 years of active experience as a skilled worker or foreman, including at least 1 year as a foreman; or 3) a combination of college credits and experience, such as 1 year as a foreman plus 3 years of college credits. At least 1 year of the experience must be in building structures at least four stories high, and the commercial experience must cover four or more of these areas: foundations or slabs over 20,000 square feet; masonry walls; steel erection; elevated slabs; column erection; and formwork for structural reinforced concrete. Certified residential and building contractors have separate upgrade routes. Source: Florida Construction Industry Licensing Board (§ 489.111, Fla. Stat.; Rule 61G4-15.001, F.A.C.). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not constitute legal counsel or regulatory endorsement.'
  ) loop
    -- Robust match: check seed_key first, then concept_id for seeded questions, then title strictly for seeded questions
    select id into v_q_id
      from public.community_questions
     where seed_key = v_seed.seed_key
        or (is_seeded = true and concept_id = v_seed.concept_id)
        or (is_seeded = true and title = v_seed.title)
     order by (seed_key = v_seed.seed_key) desc,
              (is_seeded = true and concept_id = v_seed.concept_id) desc
     limit 1;

    if v_q_id is null then
      insert into public.community_questions (
        author_id, title, body_markdown, status, is_seeded, seed_key,
        concept_id, view_count, upvote_count, answer_count
      ) values (
        v_author_id, v_seed.title, v_seed.body, 'published', true, v_seed.seed_key,
        v_seed.concept_id, 0, 0, 0
      ) returning id into v_q_id;

      insert into public.community_answers (
        question_id, author_id, body_markdown, is_ai_generated,
        is_accepted, status, is_seeded, seed_key, upvote_count
      ) values (
        v_q_id, v_author_id, v_seed.answer_body, false,
        true, 'published', true, v_seed.seed_key, 0
      );

      v_count := v_count + 1;
    else
      -- Existing question: update in-place with latest title, body, concept_id, seed_key, is_seeded
      update public.community_questions
         set title = v_seed.title,
             body_markdown = v_seed.body,
             concept_id = v_seed.concept_id,
             seed_key = v_seed.seed_key,
             is_seeded = true,
             updated_at = now()
       where id = v_q_id;

      -- Update accepted answer with verified source attribution, is_seeded, seed_key
      if exists (select 1 from public.community_answers where question_id = v_q_id and is_accepted = true) then
        update public.community_answers
           set body_markdown = v_seed.answer_body,
               is_seeded = true,
               seed_key = v_seed.seed_key,
               updated_at = now()
         where question_id = v_q_id
           and is_accepted = true;
      else
        insert into public.community_answers (
          question_id, author_id, body_markdown, is_ai_generated,
          is_accepted, status, is_seeded, seed_key, upvote_count
        ) values (
          v_q_id, v_author_id, v_seed.answer_body, false,
          true, 'published', true, v_seed.seed_key, 0
        );
      end if;
    end if;
  end loop;

  return v_count;
end;
$$;

with corrected(seed_key, title, body, answer_body) as (
  values
    ('seed-faq-007', 'What are the five levels of the Hierarchy of Controls in workplace safety?', 'Under NIOSH and OSHA standards, how should employers prioritize hazard mitigation methods?', 'The Hierarchy of Controls prioritizes hazard mitigation from most to least effective: 1) Elimination (physically remove the hazard); 2) Substitution (replace the hazard with a safer alternative); 3) Engineering Controls (isolate people from the hazard, e.g., machine guards, ventilation); 4) Administrative Controls (change the way people work through procedures, training, and signs); and 5) Personal Protective Equipment (PPE: gloves, respirators, hard hats, earplugs). PPE is the last line of defense, not the first. Source: NIOSH Hierarchy of Controls (CDC/NIOSH). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not replace employer site safety training.'),
    ('seed-faq-008', 'What information must be included on an OSHA-compliant GHS chemical safety label?', 'What are the mandatory elements required on hazardous chemical container labels under OSHA''s Hazard Communication Standard?', 'Under OSHA''s Hazard Communication Standard (29 CFR 1910.1200, aligned with the Globally Harmonized System and updated by the final rule of May 20, 2024), labels on shipped containers of hazardous chemicals must include: 1) Product identifier; 2) Signal word (''Danger'' for the more severe hazards, ''Warning'' for the less severe); 3) Hazard statement(s); 4) Pictogram(s): a black hazard symbol on a white background inside a red square frame set on its point; 5) Precautionary statement(s); and 6) The name, U.S. address and U.S. telephone number of the chemical manufacturer, importer or other responsible party. The 2024 update is phased in: manufacturers, importers and distributors had until May 19, 2026 for substances and have until November 19, 2027 for mixtures; employers had until November 20, 2026 for substances and have until May 19, 2028 for mixtures. Source: OSHA Hazard Communication Standard (29 CFR 1910.1200(f)(1), (j) and Appendix C). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not replace employer site safety training.'),
    ('seed-faq-009', 'What is the PASS method for operating a portable fire extinguisher?', 'What four-step sequence should workers follow when using a portable fire extinguisher during an incipient-stage fire?', 'OSHA''s portable fire extinguisher guidance uses the P.A.S.S. technique: 1) Pull the pin, which also breaks the tamper seal; 2) Aim low, pointing the nozzle (or its horn or hose) at the base of the fire; 3) Squeeze the handle to release the extinguishing agent; 4) Sweep from side to side at the base of the fire until it appears to be out, then watch the area and repeat steps 2 to 4 if it re-ignites. Only fight a fire in its incipient (beginning) stage: identify a safe evacuation path before approaching, never let the fire, heat or smoke come between you and that path, and evacuate immediately if the extinguisher runs empty, the fire grows beyond the incipient stage, or you have any doubt. Source: OSHA Evacuation Plans and Procedures eTool: Fire Extinguisher Use; OSHA 29 CFR 1910.157. Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not replace employer site safety training.'),
    ('seed-faq-010', 'What is Lockout/Tagout (LOTO) and why is it mandatory during machinery maintenance?', 'Under OSHA standard 29 CFR 1910.147, what is the primary purpose of hazardous energy control procedures?', 'Lockout/Tagout (29 CFR 1910.147) sets minimum requirements to prevent the unexpected energization, start-up or release of stored energy while machines and equipment are serviced or maintained. A lockout device uses a positive means, such as a key or combination lock, to hold an energy-isolating device in a safe position. A tagout device is a prominent warning tag, securely attached, showing that the equipment may not be operated until the tag is removed. Each lock or tag must be removed by the employee who applied it; the standard allows the employer to direct removal only under specific documented procedures when that employee is not available. Source: OSHA Standard 29 CFR 1910.147. Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not replace employer site safety training.'),
    ('seed-faq-011', 'What are the primary OSHA walking-working surface requirements for housekeeping?', 'How should walkways, aisles, and floors be maintained in commercial and industrial workspaces to prevent fall injuries?', 'Under OSHA 29 CFR 1910.22, all places of employment, passageways, storerooms, service rooms and walking-working surfaces must be kept clean, orderly and sanitary. Each workroom floor must be kept clean and, to the extent feasible, dry. Where wet processes are used, drainage must be maintained and, to the extent feasible, dry standing places such as false floors, platforms and mats must be provided. Walking-working surfaces must be kept free of hazards such as sharp or protruding objects, loose boards, corrosion, leaks, spills, snow and ice. Source: OSHA Standard 29 CFR 1910.22. Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not replace employer site safety training.'),
    ('seed-faq-012', 'What core components are required in an OSHA Emergency Action Plan (EAP)?', 'When an employer is required to have an Emergency Action Plan under 29 CFR 1910.38, what procedures must be documented?', 'Under 29 CFR 1910.38(c), an OSHA Emergency Action Plan must include at least: 1) Procedures for reporting a fire or other emergency; 2) Procedures for emergency evacuation, including the type of evacuation and exit route assignments; 3) Procedures for employees who remain to operate critical plant operations before they evacuate; 4) Procedures to account for all employees after evacuation; 5) Procedures for employees performing rescue or medical duties; and 6) The name or job title of every employee who may be contacted for more information about the plan or an explanation of their duties under it. The plan must be in writing, kept in the workplace and available to employees for review; an employer with 10 or fewer employees may communicate it orally. Source: OSHA Standard 29 CFR 1910.38. Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not replace employer site safety training.'),
    ('seed-faq-013', 'What are the continuing education (CE) requirements for Florida Cosmetology license renewal?', 'How many continuing education hours are required by the Florida Board of Cosmetology for biennial license renewal?', 'Under Section 477.019, Florida Statutes, and Rule 61G5-32.001, Florida Administrative Code, Florida cosmetologists must complete 10 hours of Board-approved continuing education each two-year renewal period. Licenses fall into two renewal groups: Group 1 expires October 31 of odd-numbered years and Group 2 expires October 31 of even-numbered years. The 10 hours are: 1 hour HIV/AIDS; 3 hours sanitation and sterilization; 0.5 hour OSHA regulations; 0.5 hour workers'' compensation; 2 hours state and federal laws and rules; 1 hour chemical makeup as it relates to hair, skin and nails; 1 hour environmental issues; and 1 hour elective related to cosmetology. The Board proposed an update to this rule in March 2026, so check the Board''s current requirements before renewing. Source: Florida Board of Cosmetology (Rule 61G5-32.001, F.A.C.; § 477.019, Fla. Stat.). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not constitute legal counsel or regulatory endorsement.'),
    ('seed-faq-014', 'What are the work and in-service training requirements to renew a Florida CNA certificate?', 'How does a Certified Nursing Assistant maintain an active license with the Florida Board of Nursing?', 'Under Section 464.203, Florida Statutes, and Rule 64B9-15.011, F.A.C., a Florida Certified Nursing Assistant must complete at least 24 hours of in-service training each two-year renewal period (prorated at 1 hour per month for someone certified partway through). The hours must include: bloodborne pathogens and infection control; domestic violence; medical record documentation and legal aspects for nursing assistants; resident rights; communication with cognitively impaired clients; CPR skills; and medical error prevention and safety. Certification can be renewed unless 24 consecutive months pass without nursing-related services for pay; after that, the person must complete a new training and competency evaluation program or a new competency evaluation program. Keep in-service records for 4 years; do not send certificates to the Board. Source: Florida Board of Nursing (Rule 64B9-15.011, F.A.C.; § 464.203, Fla. Stat.). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not constitute legal counsel or regulatory endorsement.'),
    ('seed-faq-015', 'What is the first-renewal post-licensing requirement for Florida Real Estate Sales Associates?', 'What coursework must a newly licensed Florida real estate sales associate complete before their initial license expiration date?', 'Under Section 475.17(3), Florida Statutes, and Rule 61J2-3.020, F.A.C., a newly licensed sales associate must complete the Commission-prescribed post-licensing education, which may not exceed 45 classroom hours of 50 minutes each including the end-of-course exam (a grade of 75% or higher is needed), before the first renewal after initial licensure. If it is not completed in time, the license is considered null and void; to practice again, the person must complete the pre-licensing course and pass the state exam again. The Commission may allow up to 6 extra months only for individual physical hardship, and the requirement does not apply to someone with a 4-year or higher degree in real estate from an accredited institution. Source: Florida Real Estate Commission (Rule 61J2-3.020, F.A.C.; § 475.17, Fla. Stat.). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not constitute legal counsel or regulatory endorsement.'),
    ('seed-faq-016', 'How does license reciprocity work for Florida Certified Electrical Contractors?', 'Does the Florida Electrical Contractors'' Licensing Board (ECLB) grant reciprocal recognition to electrical licenses from other states?', 'Florida law offers certification by endorsement, not reciprocity, for electrical and alarm system contractors licensed elsewhere (Section 489.511(5), Florida Statutes). An applicant may qualify in one of three ways: 1) passing a national, regional, state or U.S. territorial licensing exam substantially equivalent to Florida''s; 2) holding a valid license from another state or territory whose issuing criteria were substantially equivalent to Florida''s certification criteria at the time; or 3) having held a valid, current license from another state or territory for at least 10 years before applying, for the same or a similar license, and applying while it is active or within 2 years after it was last active. Endorsement applicants must still meet the section''s other certification requirements, and electrical and alarm system contractors must complete a 2-hour course on the Florida Building Code. Source: Florida Electrical Contractors'' Licensing Board (§ 489.511, Fla. Stat.). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not constitute legal counsel or regulatory endorsement.'),
    ('seed-faq-017', 'What training hours are required for the Florida Class D Security Officer License?', 'Under Florida Chapter 493, what curriculum and hours must an applicant complete to earn a Class D Security Officer License?', 'Under Section 493.6303, Florida Statutes, an applicant for a Class ''D'' Security Officer License must complete at least 40 hours of professional training at a school or training facility licensed by the Florida Department of Agriculture and Consumer Services (FDACS); live online instruction is allowed. Rule 5N-1.140, F.A.C., sets the subjects through FDACS''s Security Officer Training Curriculum Guide and ends the course with a test of at least 2 hours and 170 questions (128 correct answers to pass). The license is renewed every two years (Section 493.6113). Someone whose license has been expired for a year or more must complete the 40 hours again before a new license is issued. Source: Florida Department of Agriculture and Consumer Services (§ 493.6303, Fla. Stat.; Rule 5N-1.140, F.A.C.). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not constitute legal counsel or regulatory endorsement.'),
    ('seed-faq-018', 'What experience qualifications are required for the Florida Certified General Contractor (CGC) exam?', 'What combination of education and four years of commercial construction experience is required by the Florida CILB?', 'Under Section 489.111, Florida Statutes, and Rule 61G4-15.001, F.A.C., a Certified General Contractor applicant qualifies for the exam through one of these routes: 1) a 4-year degree in engineering, architecture or building construction plus 1 year of proven experience; 2) 4 years of active experience as a skilled worker or foreman, including at least 1 year as a foreman; or 3) a combination of college credits and experience, such as 1 year as a foreman plus 3 years of college credits. At least 1 year of the experience must be in building structures at least four stories high, and the commercial experience must cover four or more of these areas: foundations or slabs over 20,000 square feet; masonry walls; steel erection; elevated slabs; column erection; and formwork for structural reinforced concrete. Certified residential and building contractors have separate upgrade routes. Source: Florida Construction Industry Licensing Board (§ 489.111, Fla. Stat.; Rule 61G4-15.001, F.A.C.). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not constitute legal counsel or regulatory endorsement.')
),
questions as (
  update public.community_questions q
     set title = c.title,
         body_markdown = c.body,
         updated_at = now()
    from corrected c
   where q.seed_key = c.seed_key
     and q.is_seeded = true
     and (q.title is distinct from c.title or q.body_markdown is distinct from c.body)
  returning q.id
)
update public.community_answers a
   set body_markdown = c.answer_body,
       updated_at = now()
  from corrected c, public.community_questions q
 where q.seed_key = c.seed_key
   and q.is_seeded = true
   and a.question_id = q.id
   and a.is_seeded = true
   and a.is_accepted = true
   and a.body_markdown is distinct from c.answer_body;
