import 'package:learning_pwa/models/community/community_question.dart';
import 'package:learning_pwa/models/community/community_answer.dart';

/// Authoritative catalog of curated, evidence-verified seed FAQs (ECO-01, Priority 5).
///
/// Contains 36 high-quality FAQs spanning:
/// - Adult Basic Education & Foundational Literacy (12 FAQs)
/// - Workplace Safety & Health / OSHA (12 FAQs)
/// - Florida Licensure & Professional Regulations (12 FAQs)
class SeedFaqsCatalog {
  /// When each answer was added, when it was last checked, who checked it,
  /// against what, and when it is due again. Mirrors `freshness` in
  /// `data/seed_faqs/seed_faqs_manifest.json`; `seed_faqs_catalog_test.dart`
  /// keeps the two equal. The October 2026 checks are recorded as the FAQ set
  /// recorded them: marked verified, with no note of what was compared. The
  /// regulated answers were checked against the official text on 6 Dec 2026.
  static final Map<String, SeedFaqFreshness> freshness = {
    'seed-faq-001': _research(
        "National Reading Panel & Evidence-Based Reading Research"),
    'seed-faq-002': _research(
        "National Reading Panel & Evidence-Based Reading Research"),
    'seed-faq-003': _research(
        "National Reading Panel & Evidence-Based Reading Research"),
    'seed-faq-004': _research(
        "National Reading Panel & Evidence-Based Reading Research"),
    'seed-faq-005': _research(
        "National Reading Panel & Evidence-Based Reading Research"),
    'seed-faq-006': _research(
        "National Reading Panel & Evidence-Based Reading Research"),
    'seed-faq-007': _checked(
        "NIOSH Hierarchy of Controls (CDC/NIOSH)",
        url: "https://www.cdc.gov/niosh/hierarchy-of-controls/about/index.html",
        checkBy: DateTime.utc(2027, 12, 31),
        changed: false),
    'seed-faq-008': _checked(
        "OSHA 29 CFR 1910.1200 Hazard Communication",
        url: "https://www.osha.gov/laws-regs/regulations/standardnumber/1910/1910.1200",
        checkBy: DateTime.utc(2027, 11, 1),
        changed: true),
    'seed-faq-009': _checked(
        "OSHA eTool: Portable Fire Extinguishers - Fire Extinguisher Use",
        url: "https://www.osha.gov/etools/evacuation-plans-procedures/emergency-standards/portable-extinguishers/use",
        checkBy: DateTime.utc(2027, 12, 31),
        changed: true),
    'seed-faq-010': _checked(
        "OSHA 29 CFR 1910.147 The control of hazardous energy",
        url: "https://www.osha.gov/laws-regs/regulations/standardnumber/1910/1910.147",
        checkBy: DateTime.utc(2027, 12, 31),
        changed: true),
    'seed-faq-011': _checked(
        "OSHA 29 CFR 1910.22 Walking-working surfaces: general requirements",
        url: "https://www.osha.gov/laws-regs/regulations/standardnumber/1910/1910.22",
        checkBy: DateTime.utc(2027, 12, 31),
        changed: true),
    'seed-faq-012': _checked(
        "OSHA 29 CFR 1910.38 Emergency action plans",
        url: "https://www.osha.gov/laws-regs/regulations/standardnumber/1910/1910.38",
        checkBy: DateTime.utc(2027, 12, 31),
        changed: true),
    'seed-faq-013': _checked(
        "Rule 61G5-32.001, F.A.C. (Continuing Education)",
        url: "https://www.flrules.org/gateway/ruleNo.asp?id=61G5-32.001",
        checkBy: DateTime.utc(2027, 3, 31),
        changed: true),
    'seed-faq-014': _checked(
        "Rule 64B9-15.011, F.A.C. (In-service training)",
        url: "https://www.flrules.org/gateway/ruleNo.asp?id=64B9-15.011",
        checkBy: DateTime.utc(2027, 7, 31),
        changed: true),
    'seed-faq-015': _checked(
        "Section 475.17, Florida Statutes (2026)",
        url: "https://www.leg.state.fl.us/statutes/index.cfm?App_mode=Display_Statute&URL=0400-0499/0475/Sections/0475.17.html",
        checkBy: DateTime.utc(2027, 7, 31),
        changed: true),
    'seed-faq-016': _checked(
        "Section 489.511, Florida Statutes (2026)",
        url: "https://www.leg.state.fl.us/statutes/index.cfm?App_mode=Display_Statute&URL=0400-0499/0489/Sections/0489.511.html",
        checkBy: DateTime.utc(2027, 7, 31),
        changed: true),
    'seed-faq-017': _checked(
        "Section 493.6303, Florida Statutes (2026)",
        url: "https://www.leg.state.fl.us/statutes/index.cfm?App_mode=Display_Statute&URL=0400-0499/0493/Sections/0493.6303.html",
        checkBy: DateTime.utc(2027, 7, 31),
        changed: true),
    'seed-faq-018': _checked(
        "Section 489.111, Florida Statutes (2026)",
        url: "https://www.leg.state.fl.us/statutes/index.cfm?App_mode=Display_Statute&URL=0400-0499/0489/Sections/0489.111.html",
        checkBy: DateTime.utc(2027, 7, 31),
        changed: true),
    'seed-faq-019': _research(
        "Linnea Ehri & National Reading Panel Research"),
    'seed-faq-020': _research(
        "Orton-Gillingham Academy & National Reading Panel"),
    'seed-faq-021': _research(
        "Evidence-Based Reading Research Register"),
    'seed-faq-022': _research(
        "Linguistics in Reading Instruction, Chall & Adams"),
    'seed-faq-023': _research(
        "Mark Seidenberg (Language at the Speed of Sight) & NRP"),
    'seed-faq-024': _research(
        "Institute of Education Sciences (IES) Adult Literacy Practice Guide"),
    'seed-faq-025': _checked(
        "OSHA 29 CFR 1910.1030 Bloodborne pathogens",
        url: "https://www.osha.gov/laws-regs/regulations/standardnumber/1910/1910.1030",
        checkBy: DateTime.utc(2027, 12, 31),
        changed: true),
    'seed-faq-026': _checked(
        "OSHA 29 CFR 1910.134 Respiratory protection",
        url: "https://www.osha.gov/laws-regs/regulations/standardnumber/1910/1910.134",
        checkBy: DateTime.utc(2027, 12, 31),
        changed: true),
    'seed-faq-027': _checked(
        "OSHA 29 CFR 1910.146 Permit-required confined spaces",
        url: "https://www.osha.gov/laws-regs/regulations/standardnumber/1910/1910.146",
        checkBy: DateTime.utc(2027, 12, 31),
        changed: true),
    'seed-faq-028': _checked(
        "OSHA Fall Protection",
        url: "https://www.osha.gov/fall-protection",
        checkBy: DateTime.utc(2027, 12, 31),
        changed: true),
    'seed-faq-029': _checked(
        "OSHA Heat Exposure: Rulemaking",
        url: "https://www.osha.gov/heat-exposure/rulemaking",
        checkBy: DateTime.utc(2027, 3, 31),
        changed: true),
    'seed-faq-030': _checked(
        "OSHA 29 CFR 1910.1200 Hazard Communication",
        url: "https://www.osha.gov/laws-regs/regulations/standardnumber/1910/1910.1200",
        checkBy: DateTime.utc(2027, 11, 1),
        changed: true),
    'seed-faq-031': _checked(
        "Section 468.8313, Florida Statutes (2026)",
        url: "https://www.leg.state.fl.us/statutes/index.cfm?App_mode=Display_Statute&URL=0400-0499/0468/Sections/0468.8313.html",
        checkBy: DateTime.utc(2027, 7, 31),
        changed: true),
    'seed-faq-032': _checked(
        "EPA Section 608 Technician Certification Requirements",
        url: "https://www.epa.gov/section608/section-608-technician-certification-requirements",
        checkBy: DateTime.utc(2027, 12, 31),
        changed: false),
    'seed-faq-033': _checked(
        "Rule 61E14-1.001, F.A.C. (Prelicensure education)",
        url: "https://www.flrules.org/gateway/ruleNo.asp?id=61E14-1.001",
        checkBy: DateTime.utc(2027, 7, 31),
        changed: true),
    'seed-faq-034': _checked(
        "Section 476.114, Florida Statutes (2026)",
        url: "https://www.leg.state.fl.us/statutes/index.cfm?App_mode=Display_Statute&URL=0400-0499/0476/Sections/0476.114.html",
        checkBy: DateTime.utc(2027, 7, 31),
        changed: true),
    'seed-faq-035': _checked(
        "Section 475.617, Florida Statutes (2026)",
        url: "https://www.leg.state.fl.us/statutes/index.cfm?App_mode=Display_Statute&URL=0400-0499/0475/Sections/0475.617.html",
        checkBy: DateTime.utc(2027, 7, 31),
        changed: true),
    'seed-faq-036': _checked(
        "Section 112.011, Florida Statutes (2026)",
        url: "https://www.leg.state.fl.us/statutes/index.cfm?App_mode=Display_Statute&URL=0100-0199/0112/Sections/0112.011.html",
        checkBy: DateTime.utc(2027, 7, 31),
        changed: true),
  };

  static final DateTime _added = DateTime.utc(2026, 11, 6);

  static SeedFaqFreshness _research(String source) => SeedFaqFreshness(
        volatilityClass: 'V1',
        added: _added,
        lastChanged: _added,
        checkBy: DateTime.utc(2028, 10, 31),
        checkedAt: DateTime.utc(2026, 10, 31),
        checkerKind: 'ai',
        checkerLabel: 'AI assistant',
        checkedAgainst: source,
        comparisonRecorded: false,
      );

  static final DateTime _checkedOn = DateTime.utc(2026, 12, 6);

  // Regulations and licensing rules (V3), checked against the official text
  // on 6 Dec 2026. `changed` answers were corrected on that day.
  static SeedFaqFreshness _checked(
    String source, {
    required String url,
    required DateTime checkBy,
    required bool changed,
  }) =>
      SeedFaqFreshness(
        volatilityClass: 'V3',
        added: _added,
        lastChanged: changed ? _checkedOn : _added,
        checkBy: checkBy,
        checkedAt: _checkedOn,
        checkerKind: 'ai',
        checkerLabel: 'AI assistant (Claude Opus 5.5)',
        checkedAgainst: source,
        checkedAgainstUrl: url,
        comparisonRecorded: true,
      );

  static final List<({
    String id,
    String domain,
    String conceptId,
    String title,
    String body,
    String answer,
    String citation,
  })> _rawFaqs = [
    (
      id: 'seed-faq-001',
      domain: 'adult_literacy',
      conceptId: 'literacy.cvc.basics',
      title: 'What is the CVC pattern in phonics and how is it taught?',
      body: 'What does the CVC acronym stand for, and why is it considered the foundational pattern in early phonics instruction?',
      answer: 'CVC stands for Consonant-Vowel-Consonant (e.g., "cat", "pin", "sun", "bed", "fog"). In CVC words, the single vowel in the middle always makes its short vowel sound. Blending these three distinct phonemes (onset, vowel nucleus, and coda) is the core initial milestone in phonemic decoding before learners progress to consonant blends, vowel teams, or silent-e patterns.',
      citation: 'National Reading Panel & Evidence-Based Reading Research. Verified October 2026. Note: Platform-curated educational reference.',
    ),
    (
      id: 'seed-faq-002',
      domain: 'adult_literacy',
      conceptId: 'literacy.sight_words',
      title: 'How do sight words differ from decodable words?',
      body: 'Why are high-frequency words often called sight words, and should learners sound them out or memorize them?',
      answer: 'Decodable words follow transparent phonetic rules that learners can sound out letter by letter using taught grapheme-phoneme correspondences. High-frequency "sight words" (such as "the", "was", "said", "of") often contain irregular or advanced spelling patterns. Modern evidence-based reading instruction recommends "orthographic mapping"—pointing out the regular sound parts while explicitly highlighting the irregular "heart" sounds, enabling instantaneous word retrieval without pure rote memorization.',
      citation: 'National Reading Panel & Evidence-Based Reading Research. Verified October 2026. Note: Platform-curated educational reference.',
    ),
    (
      id: 'seed-faq-003',
      domain: 'adult_literacy',
      conceptId: 'literacy.phonics.blending',
      title: 'What is the difference between continuous blending and segmented blending?',
      body: 'When teaching a struggling reader to blend letter sounds into words, what is continuous blending and why is it recommended?',
      answer: 'Segmented blending pauses between each individual sound (e.g., /s/ ... /a/ ... /t/), which places heavy demands on working memory. Continuous blending (also called additive or connected phonation) stretches continuous sounds smoothly into one another without pausing (e.g., "ssssaaaat"). Research indicates continuous blending significantly reduces memory drop-off and error rates for early and struggling readers.',
      citation: 'National Reading Panel & Evidence-Based Reading Research. Verified October 2026. Note: Platform-curated educational reference.',
    ),
    (
      id: 'seed-faq-004',
      domain: 'adult_literacy',
      conceptId: 'literacy.digraphs',
      title: 'What is a consonant digraph versus a consonant blend?',
      body: 'What distinguishes consonant digraphs like "sh" and "th" from consonant blends like "bl" and "st"?',
      answer: 'A consonant digraph consists of two letters that team together to represent a single, unique phoneme (e.g., "sh" in "ship", "th" in "thin", "ch" in "chin", "ck" in "duck"). In contrast, a consonant blend consists of two or three consonants where each letter retains its own distinct individual sound that can still be heard when spoken together (e.g., /b/ and /l/ in "black", /s/ and /t/ in "stop").',
      citation: 'National Reading Panel & Evidence-Based Reading Research. Verified October 2026. Note: Platform-curated educational reference.',
    ),
    (
      id: 'seed-faq-005',
      domain: 'adult_literacy',
      conceptId: 'literacy.rhyming',
      title: 'How does onset-rime awareness support phonological development?',
      body: 'Why is dividing words into onset and rime beneficial for pre-readers and developing spellers?',
      answer: 'In phonological awareness, the "onset" is the initial consonant sound before the vowel (e.g., /c/ in "cat"), and the "rime" is the vowel and any subsequent consonants (e.g., "-at"). Recognizing common rimes (word families like "-at", "-in", "-op") accelerates reading fluency because learners can rapidly map and read dozens of new words by simply swapping the onset consonant.',
      citation: 'National Reading Panel & Evidence-Based Reading Research. Verified October 2026. Note: Platform-curated educational reference.',
    ),
    (
      id: 'seed-faq-006',
      domain: 'adult_literacy',
      conceptId: 'literacy.silent_e',
      title: 'How does the silent-e (split digraph) change vowel sounds in English?',
      body: 'What is the phonics principle behind the "magic e" or silent-e pattern in words like "hop" vs "hope"?',
      answer: 'In the VCe (Vowel-Consonant-e) pattern, the final silent "e" signals that the preceding vowel represents its long vowel sound (saying its name) rather than the short vowel sound heard in closed CVC syllables (e.g., "cap" becomes "cape", "pin" becomes "pine", "tub" becomes "tube"). Linguistically, this is a split vowel digraph, where the two vowel letters work together across the intervening consonant.',
      citation: 'National Reading Panel & Evidence-Based Reading Research. Verified October 2026. Note: Platform-curated educational reference.',
    ),
    (
      id: 'seed-faq-007',
      domain: 'workplace_safety',
      conceptId: 'workplace.safety.ppe',
      title: 'What are the five levels of the Hierarchy of Controls in workplace safety?',
      body: 'Under NIOSH and OSHA standards, how should employers prioritize hazard mitigation methods?',
      answer: 'The Hierarchy of Controls prioritizes hazard mitigation from most to least effective: 1) Elimination (physically remove the hazard); 2) Substitution (replace the hazard with a safer alternative); 3) Engineering Controls (isolate people from the hazard, e.g., machine guards, ventilation); 4) Administrative Controls (change the way people work through procedures, training, and signs); and 5) Personal Protective Equipment (PPE: gloves, respirators, hard hats, earplugs). PPE is the last line of defense, not the first.',
      citation: 'NIOSH Hierarchy of Controls (CDC/NIOSH). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not replace employer site safety training.',
    ),
    (
      id: 'seed-faq-008',
      domain: 'workplace_safety',
      conceptId: 'workplace.safety.hazcom',
      title: 'What information must be included on an OSHA-compliant GHS chemical safety label?',
      body: 'What are the mandatory elements required on hazardous chemical container labels under OSHA\'s Hazard Communication Standard?',
      answer: 'Under OSHA\'s Hazard Communication Standard (29 CFR 1910.1200, aligned with the Globally Harmonized System and updated by the final rule of May 20, 2024), labels on shipped containers of hazardous chemicals must include: 1) Product identifier; 2) Signal word (\'Danger\' for the more severe hazards, \'Warning\' for the less severe); 3) Hazard statement(s); 4) Pictogram(s): a black hazard symbol on a white background inside a red square frame set on its point; 5) Precautionary statement(s); and 6) The name, U.S. address and U.S. telephone number of the chemical manufacturer, importer or other responsible party. The 2024 update is phased in: manufacturers, importers and distributors had until May 19, 2026 for substances and have until November 19, 2027 for mixtures; employers had until November 20, 2026 for substances and have until May 19, 2028 for mixtures.',
      citation: 'OSHA Hazard Communication Standard (29 CFR 1910.1200(f)(1), (j) and Appendix C). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not replace employer site safety training.',
    ),
    (
      id: 'seed-faq-009',
      domain: 'workplace_safety',
      conceptId: 'workplace.safety.fire',
      title: 'What is the PASS method for operating a portable fire extinguisher?',
      body: 'What four-step sequence should workers follow when using a portable fire extinguisher during an incipient-stage fire?',
      answer: 'OSHA\'s portable fire extinguisher guidance uses the P.A.S.S. technique: 1) Pull the pin, which also breaks the tamper seal; 2) Aim low, pointing the nozzle (or its horn or hose) at the base of the fire; 3) Squeeze the handle to release the extinguishing agent; 4) Sweep from side to side at the base of the fire until it appears to be out, then watch the area and repeat steps 2 to 4 if it re-ignites. Only fight a fire in its incipient (beginning) stage: identify a safe evacuation path before approaching, never let the fire, heat or smoke come between you and that path, and evacuate immediately if the extinguisher runs empty, the fire grows beyond the incipient stage, or you have any doubt.',
      citation: 'OSHA Evacuation Plans and Procedures eTool: Fire Extinguisher Use; OSHA 29 CFR 1910.157. Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not replace employer site safety training.',
    ),
    (
      id: 'seed-faq-010',
      domain: 'workplace_safety',
      conceptId: 'workplace.safety.lockout_tagout',
      title: 'What is Lockout/Tagout (LOTO) and why is it mandatory during machinery maintenance?',
      body: 'Under OSHA standard 29 CFR 1910.147, what is the primary purpose of hazardous energy control procedures?',
      answer: 'Lockout/Tagout (29 CFR 1910.147) sets minimum requirements to prevent the unexpected energization, start-up or release of stored energy while machines and equipment are serviced or maintained. A lockout device uses a positive means, such as a key or combination lock, to hold an energy-isolating device in a safe position. A tagout device is a prominent warning tag, securely attached, showing that the equipment may not be operated until the tag is removed. Each lock or tag must be removed by the employee who applied it; the standard allows the employer to direct removal only under specific documented procedures when that employee is not available.',
      citation: 'OSHA Standard 29 CFR 1910.147. Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not replace employer site safety training.',
    ),
    (
      id: 'seed-faq-011',
      domain: 'workplace_safety',
      conceptId: 'workplace.safety.slips_trips_falls',
      title: 'What are the primary OSHA walking-working surface requirements for housekeeping?',
      body: 'How should walkways, aisles, and floors be maintained in commercial and industrial workspaces to prevent fall injuries?',
      answer: 'Under OSHA 29 CFR 1910.22, all places of employment, passageways, storerooms, service rooms and walking-working surfaces must be kept clean, orderly and sanitary. Each workroom floor must be kept clean and, to the extent feasible, dry. Where wet processes are used, drainage must be maintained and, to the extent feasible, dry standing places such as false floors, platforms and mats must be provided. Walking-working surfaces must be kept free of hazards such as sharp or protruding objects, loose boards, corrosion, leaks, spills, snow and ice.',
      citation: 'OSHA Standard 29 CFR 1910.22. Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not replace employer site safety training.',
    ),
    (
      id: 'seed-faq-012',
      domain: 'workplace_safety',
      conceptId: 'workplace.safety.emergency_action',
      title: 'What core components are required in an OSHA Emergency Action Plan (EAP)?',
      body: 'When an employer is required to have an Emergency Action Plan under 29 CFR 1910.38, what procedures must be documented?',
      answer: 'Under 29 CFR 1910.38(c), an OSHA Emergency Action Plan must include at least: 1) Procedures for reporting a fire or other emergency; 2) Procedures for emergency evacuation, including the type of evacuation and exit route assignments; 3) Procedures for employees who remain to operate critical plant operations before they evacuate; 4) Procedures to account for all employees after evacuation; 5) Procedures for employees performing rescue or medical duties; and 6) The name or job title of every employee who may be contacted for more information about the plan or an explanation of their duties under it. The plan must be in writing, kept in the workplace and available to employees for review; an employer with 10 or fewer employees may communicate it orally.',
      citation: 'OSHA Standard 29 CFR 1910.38. Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not replace employer site safety training.',
    ),
    (
      id: 'seed-faq-013',
      domain: 'florida_licensure',
      conceptId: 'licensure.cosmetology.ce',
      title: 'What are the continuing education (CE) requirements for Florida Cosmetology license renewal?',
      body: 'How many continuing education hours are required by the Florida Board of Cosmetology for biennial license renewal?',
      answer: 'Under Section 477.019, Florida Statutes, and Rule 61G5-32.001, Florida Administrative Code, Florida cosmetologists must complete 10 hours of Board-approved continuing education each two-year renewal period. Licenses fall into two renewal groups: Group 1 expires October 31 of odd-numbered years and Group 2 expires October 31 of even-numbered years. The 10 hours are: 1 hour HIV/AIDS; 3 hours sanitation and sterilization; 0.5 hour OSHA regulations; 0.5 hour workers\' compensation; 2 hours state and federal laws and rules; 1 hour chemical makeup as it relates to hair, skin and nails; 1 hour environmental issues; and 1 hour elective related to cosmetology. The Board proposed an update to this rule in March 2026, so check the Board\'s current requirements before renewing.',
      citation: 'Florida Board of Cosmetology (Rule 61G5-32.001, F.A.C.; § 477.019, Fla. Stat.). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not constitute legal counsel or regulatory endorsement.',
    ),
    (
      id: 'seed-faq-014',
      domain: 'florida_licensure',
      conceptId: 'licensure.cna.renewal',
      title: 'What are the work and in-service training requirements to renew a Florida CNA certificate?',
      body: 'How does a Certified Nursing Assistant maintain an active license with the Florida Board of Nursing?',
      answer: 'Under Section 464.203, Florida Statutes, and Rule 64B9-15.011, F.A.C., a Florida Certified Nursing Assistant must complete at least 24 hours of in-service training each two-year renewal period (prorated at 1 hour per month for someone certified partway through). The hours must include: bloodborne pathogens and infection control; domestic violence; medical record documentation and legal aspects for nursing assistants; resident rights; communication with cognitively impaired clients; CPR skills; and medical error prevention and safety. Certification can be renewed unless 24 consecutive months pass without nursing-related services for pay; after that, the person must complete a new training and competency evaluation program or a new competency evaluation program. Keep in-service records for 4 years; do not send certificates to the Board.',
      citation: 'Florida Board of Nursing (Rule 64B9-15.011, F.A.C.; § 464.203, Fla. Stat.). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not constitute legal counsel or regulatory endorsement.',
    ),
    (
      id: 'seed-faq-015',
      domain: 'florida_licensure',
      conceptId: 'licensure.real_estate.post_licensing',
      title: 'What is the first-renewal post-licensing requirement for Florida Real Estate Sales Associates?',
      body: 'What coursework must a newly licensed Florida real estate sales associate complete before their initial license expiration date?',
      answer: 'Under Section 475.17(3), Florida Statutes, and Rule 61J2-3.020, F.A.C., a newly licensed sales associate must complete the Commission-prescribed post-licensing education, which may not exceed 45 classroom hours of 50 minutes each including the end-of-course exam (a grade of 75% or higher is needed), before the first renewal after initial licensure. If it is not completed in time, the license is considered null and void; to practice again, the person must complete the pre-licensing course and pass the state exam again. The Commission may allow up to 6 extra months only for individual physical hardship, and the requirement does not apply to someone with a 4-year or higher degree in real estate from an accredited institution.',
      citation: 'Florida Real Estate Commission (Rule 61J2-3.020, F.A.C.; § 475.17, Fla. Stat.). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not constitute legal counsel or regulatory endorsement.',
    ),
    (
      id: 'seed-faq-016',
      domain: 'florida_licensure',
      conceptId: 'licensure.electrical.reciprocity',
      title: 'How does license reciprocity work for Florida Certified Electrical Contractors?',
      body: 'Does the Florida Electrical Contractors\' Licensing Board (ECLB) grant reciprocal recognition to electrical licenses from other states?',
      answer: 'Florida law offers certification by endorsement, not reciprocity, for electrical and alarm system contractors licensed elsewhere (Section 489.511(5), Florida Statutes). An applicant may qualify in one of three ways: 1) passing a national, regional, state or U.S. territorial licensing exam substantially equivalent to Florida\'s; 2) holding a valid license from another state or territory whose issuing criteria were substantially equivalent to Florida\'s certification criteria at the time; or 3) having held a valid, current license from another state or territory for at least 10 years before applying, for the same or a similar license, and applying while it is active or within 2 years after it was last active. Endorsement applicants must still meet the section\'s other certification requirements, and electrical and alarm system contractors must complete a 2-hour course on the Florida Building Code.',
      citation: 'Florida Electrical Contractors\' Licensing Board (§ 489.511, Fla. Stat.). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not constitute legal counsel or regulatory endorsement.',
    ),
    (
      id: 'seed-faq-017',
      domain: 'florida_licensure',
      conceptId: 'licensure.security_guard.class_d',
      title: 'What training hours are required for the Florida Class D Security Officer License?',
      body: 'Under Florida Chapter 493, what curriculum and hours must an applicant complete to earn a Class D Security Officer License?',
      answer: 'Under Section 493.6303, Florida Statutes, an applicant for a Class \'D\' Security Officer License must complete at least 40 hours of professional training at a school or training facility licensed by the Florida Department of Agriculture and Consumer Services (FDACS); live online instruction is allowed. Rule 5N-1.140, F.A.C., sets the subjects through FDACS\'s Security Officer Training Curriculum Guide and ends the course with a test of at least 2 hours and 170 questions (128 correct answers to pass). The license is renewed every two years (Section 493.6113). Someone whose license has been expired for a year or more must complete the 40 hours again before a new license is issued.',
      citation: 'Florida Department of Agriculture and Consumer Services (§ 493.6303, Fla. Stat.; Rule 5N-1.140, F.A.C.). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not constitute legal counsel or regulatory endorsement.',
    ),
    (
      id: 'seed-faq-018',
      domain: 'florida_licensure',
      conceptId: 'licensure.construction.general_contractor',
      title: 'What experience qualifications are required for the Florida Certified General Contractor (CGC) exam?',
      body: 'What combination of education and four years of commercial construction experience is required by the Florida CILB?',
      answer: 'Under Section 489.111, Florida Statutes, and Rule 61G4-15.001, F.A.C., a Certified General Contractor applicant qualifies for the exam through one of these routes: 1) a 4-year degree in engineering, architecture or building construction plus 1 year of proven experience; 2) 4 years of active experience as a skilled worker or foreman, including at least 1 year as a foreman; or 3) a combination of college credits and experience, such as 1 year as a foreman plus 3 years of college credits. At least 1 year of the experience must be in building structures at least four stories high, and the commercial experience must cover four or more of these areas: foundations or slabs over 20,000 square feet; masonry walls; steel erection; elevated slabs; column erection; and formwork for structural reinforced concrete. Certified residential and building contractors have separate upgrade routes.',
      citation: 'Florida Construction Industry Licensing Board (§ 489.111, Fla. Stat.; Rule 61G4-15.001, F.A.C.). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not constitute legal counsel or regulatory endorsement.',
    ),
    (
      id: 'seed-faq-019',
      domain: 'adult_literacy',
      conceptId: 'literacy.phonics.syllable_division',
      title: 'How does syllable division (VC/CV vs V/CV) help in decoding multisyllabic words?',
      body: 'How should an adult reader break down longer unfamiliar words into manageable syllables?',
      answer: 'Syllable division provides reliable roadmaps for chunking words. In the VC/CV pattern (e.g., "nap-kin", "den-tist"), the word divides between the two consonants, closing the first syllable and signaling a short vowel. In the V/CV pattern (e.g., "ro-bot", "mu-sic"), the word typically divides before the consonant, leaving an open syllable with a long vowel. Mastered syllable division prevents guessing and builds word independence.',
      citation: 'Linnea Ehri & National Reading Panel Research. Verified October 2026. Note: Platform-curated educational reference.',
    ),
    (
      id: 'seed-faq-020',
      domain: 'adult_literacy',
      conceptId: 'literacy.phonics.diphthongs',
      title: 'What are vowel diphthongs and how are they pronounced?',
      body: 'What is the difference between regular vowel teams and diphthongs like "oi/oy" and "ou/ow"?',
      answer: 'A diphthong is a complex speech sound that begins with one vowel sound and glides smoothly into another within the same syllable (e.g., /oi/ spelled "oi" in "coin" or "oy" in "boy", and /ow/ spelled "ou" in "cloud" or "ow" in "cow"). The mouth noticeably changes shape during pronunciation. In contrast, simple vowel teams like "ee" in "tree" or "ai" in "rain" produce a single monophthong vowel sound.',
      citation: 'Orton-Gillingham Academy & National Reading Panel. Verified October 2026. Note: Platform-curated educational reference.',
    ),
    (
      id: 'seed-faq-021',
      domain: 'adult_literacy',
      conceptId: 'literacy.phonics.r_controlled',
      title: 'How do r-controlled vowels affect vowel pronunciation?',
      body: 'Why do vowels followed by the letter "r" sound neither long nor short?',
      answer: 'When a vowel is immediately followed by the letter "r" in the same syllable, the "r" modifies or "controls" the vowel sound, creating a unique acoustic quality that is neither typically short nor long (e.g., "ar" in "car", "or" in "fork", and the identical sound /er/ spelled "er" in "her", "ir" in "bird", or "ur" in "turn"). These are treated as a distinct syllable category in evidence-based decoding programs.',
      citation: 'Evidence-Based Reading Research Register. Verified October 2026. Note: Platform-curated educational reference.',
    ),
    (
      id: 'seed-faq-022',
      domain: 'adult_literacy',
      conceptId: 'literacy.morphology.inflectional_suffixes',
      title: 'What are the three different pronunciations of the past-tense suffix "-ed"?',
      body: 'Why does "-ed" sound like /t/ in "jumped", /d/ in "played", and /id/ in "landed"?',
      answer: 'The past-tense suffix "-ed" has three distinct phonetic realizations depending on the final sound of the base verb: 1) /id/ after base words ending in /t/ or /d/ ("landed", "wanted"); 2) /t/ after unvoiced consonant sounds like /p/, /k/, /s/, /sh/, /ch/ ("jumped", "kicked"); and 3) /d/ after all voiced sounds and vowels ("played", "called"). Teaching these regular phonological rules eliminates spelling and reading hesitation.',
      citation: 'Linguistics in Reading Instruction, Chall & Adams. Verified October 2026. Note: Platform-curated educational reference.',
    ),
    (
      id: 'seed-faq-023',
      domain: 'adult_literacy',
      conceptId: 'literacy.fluency.decodable_texts',
      title: 'Why are decodable texts preferred over leveled guessing texts in early literacy?',
      body: 'How do decodable readers build confidence and prevent poor reading habits in adult learners?',
      answer: 'Decodable readers contain words composed exclusively of previously taught phonics concepts and high-frequency mapped words. This forces the learner to practice authentic sounding-out rather than relying on picture guessing or context memorization. Once accuracy reaches 95%+, decodable texts establish the orthographic mapping foundation necessary to transition smoothly into general trade books and technical training manuals.',
      citation: 'Mark Seidenberg (Language at the Speed of Sight) & NRP. Verified October 2026. Note: Platform-curated educational reference.',
    ),
    (
      id: 'seed-faq-024',
      domain: 'adult_literacy',
      conceptId: 'literacy.morphology.roots_and_affixes',
      title: 'How does morphological analysis expand adult vocabulary and spelling?',
      body: 'How can studying prefixes, Latin roots, and suffixes help adults understand technical words?',
      answer: 'Morphology studies meaningful word parts: prefixes, base roots, and suffixes. Because over 60% of multisyllabic English words (especially in science, healthcare, and trades) derive from Latin and Greek roots (e.g., "struct" = build, "port" = carry, "dict" = speak), mastering common affixes (un-, re-, -tion, -able) enables adult learners to infer the meanings and correct spellings of thousands of advanced workplace words.',
      citation: 'Institute of Education Sciences (IES) Adult Literacy Practice Guide. Verified October 2026. Note: Platform-curated educational reference.',
    ),
    (
      id: 'seed-faq-025',
      domain: 'workplace_safety',
      conceptId: 'safety.osha.bloodborne_pathogens',
      title: 'What are Universal Precautions under the OSHA Bloodborne Pathogens Standard?',
      body: 'How must employees handle potential exposure to blood or other potentially infectious materials (OPIM)?',
      answer: 'Under 29 CFR 1910.1030, Universal Precautions is an approach to infection control in which all human blood and certain human body fluids are treated as if known to be infectious for HIV, HBV and other bloodborne pathogens. The standard requires engineering and work practice controls (such as sharps disposal containers, needleless systems and sharps with engineered injury protection), personal protective equipment (such as gloves, gowns and eye protection), post-exposure evaluation and follow-up, and the hepatitis B vaccine series made available at no cost to every employee with occupational exposure, after training and within 10 working days of initial assignment.',
      citation: 'OSHA Bloodborne Pathogens Standard 29 CFR 1910.1030. Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not replace employer site safety training.',
    ),
    (
      id: 'seed-faq-026',
      domain: 'workplace_safety',
      conceptId: 'safety.osha.respiratory_protection',
      title: 'What are the medical evaluation and fit-testing rules for tight-fitting respirators?',
      body: 'Can an employee wear an N95 or half-mask elastomeric respirator without prior evaluation or fit testing?',
      answer: 'Under 29 CFR 1910.134, the employer must provide a medical evaluation, by a physician or other licensed health care professional, to determine whether an employee can use a respirator before the employee is fit tested or required to use one; the medical questionnaire is administered confidentially. Employees who use tight-fitting facepiece respirators (negative or positive pressure) must pass a qualitative or quantitative fit test before first use, whenever a different respirator facepiece (size, style, model or make) is used, and at least annually after that, using the same make, model, style and size they will wear.',
      citation: 'OSHA Respiratory Protection Standard 29 CFR 1910.134. Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference.',
    ),
    (
      id: 'seed-faq-027',
      domain: 'workplace_safety',
      conceptId: 'safety.osha.confined_spaces',
      title: 'What is the mandatory atmospheric testing sequence for permit-required confined spaces?',
      body: 'In what order must internal atmospheres be tested before workers enter a permit confined space?',
      answer: 'Under 29 CFR 1910.146, when a permit space is tested for several possible hazards, test first for oxygen, then for combustible gases and vapors, and then for toxic gases and vapors. The standard treats these as hazardous atmospheres: oxygen below 19.5% or above 23.5%; flammable gas or vapor above 10% of its lower flammable limit (LFL); and an airborne toxic substance above its OSHA permissible exposure limit. Oxygen comes first because many combustible gas meters need enough oxygen to read correctly.',
      citation: 'OSHA Permit-Required Confined Spaces Standard 29 CFR 1910.146. Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference.',
    ),
    (
      id: 'seed-faq-028',
      domain: 'workplace_safety',
      conceptId: 'safety.osha.fall_protection',
      title: 'What are the trigger heights for fall protection across industry sectors?',
      body: 'At what elevated working height must employers provide fall protection systems under OSHA rules?',
      answer: 'OSHA\'s fall protection trigger heights are: general industry 4 feet (29 CFR 1910.28), shipyards 5 feet, construction 6 feet (29 CFR 1926.501) and longshoring operations 8 feet. In general industry, work above dangerous equipment needs protection at any height: below 4 feet, a guardrail or travel restraint system unless the equipment is covered or guarded; at 4 feet or more, a guardrail, safety net, travel restraint or personal fall arrest system.',
      citation: 'OSHA Fall Protection (29 CFR 1910.28; 29 CFR 1926.501). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference.',
    ),
    (
      id: 'seed-faq-029',
      domain: 'workplace_safety',
      conceptId: 'safety.osha.heat_illness',
      title: 'What are the core components of an OSHA heat illness prevention program?',
      body: 'How should outdoor and indoor hot workplace environments protect workers from heat exhaustion and stroke?',
      answer: 'Federal OSHA has no specific heat standard yet. A Heat Injury and Illness Prevention rule was proposed on August 30, 2024; its public hearing ended July 2, 2025 and post-hearing comments closed October 30, 2025. Until a final rule takes effect, OSHA addresses heat under the General Duty Clause and its National Emphasis Program on Outdoor and Indoor Heat-Related Hazards (directive CPL 03-00-024, dated April 10, 2026), and its sanitation standards already require potable drinking water. OSHA\'s guidance, rather than a legal requirement, centers on water, rest and shade: provide cool water in sufficient quantity, require breaks when heat stress is high, give workers a cool place to recover, and build new workers up gradually (about 20 percent of the usual exposure on the first day, adding about 20 percent a day; some need up to 14 days). Some states, such as California, have their own heat rules.',
      citation: 'OSHA Heat Exposure: rulemaking, standards and guidance (CPL 03-00-024). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference.',
    ),
    (
      id: 'seed-faq-030',
      domain: 'workplace_safety',
      conceptId: 'safety.osha.sds_sections',
      title: 'What are the 16 standardized sections of a GHS Safety Data Sheet (SDS)?',
      body: 'How is chemical safety information structured on an SDS under OSHA\'s Hazard Communication Standard?',
      answer: 'Under OSHA\'s Hazard Communication Standard (29 CFR 1910.1200(g)(2) and Appendix D), a safety data sheet must use these 16 section headings in this order: 1) Identification; 2) Hazard(s) identification; 3) Composition/information on ingredients; 4) First-aid measures; 5) Fire-fighting measures; 6) Accidental release measures; 7) Handling and storage; 8) Exposure controls/personal protection; 9) Physical and chemical properties; 10) Stability and reactivity; 11) Toxicological information; 12) Ecological information; 13) Disposal considerations; 14) Transport information; 15) Regulatory information; and 16) Other information, including the date of preparation or last revision. Sections 12 to 15 must be included for consistency with the GHS, but OSHA does not enforce their content because those areas are outside its jurisdiction.',
      citation: 'OSHA Hazard Communication Standard (29 CFR 1910.1200(g)(2), Appendix D). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference.',
    ),
    (
      id: 'seed-faq-031',
      domain: 'florida_licensure',
      conceptId: 'licensure.home_inspector.prelicensing',
      title: 'What are the Florida pre-licensing education requirements for Home Inspectors?',
      body: 'How many hours of Board-approved study are required by DBPR before sitting for the Home Inspector exam?',
      answer: 'Under Section 468.8313, Florida Statutes, a Florida home inspector applicant must complete a course of study of at least 120 hours covering eight components of a home: structure, electrical system, HVAC system, roof covering, plumbing system, interior components, exterior components, and site conditions that affect the structure. Applicants must pass a licensing exam approved by the Department of Business and Professional Regulation (DBPR does not give the exam itself; approved exams come from nationally recognized entities) and submit electronic fingerprints for a state and FBI criminal history check. Once licensed, a home inspector must maintain commercial general liability insurance of at least \$300,000 (Section 468.8322).',
      citation: 'Florida DBPR Home Inspectors (§ 468.8313 and § 468.8322, Fla. Stat.). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference.',
    ),
    (
      id: 'seed-faq-032',
      domain: 'florida_licensure',
      conceptId: 'licensure.hvac.epa_608',
      title: 'What are the four certification types under EPA Section 608 for HVAC technicians?',
      body: 'Which equipment classes are covered under Type I, Type II, Type III, and Universal certifications?',
      answer: 'Section 608 of the Clean Air Act mandates certification for technicians servicing stationary refrigeration and air conditioning equipment: 1) Type I: Small appliances holding five pounds or less of refrigerant; 2) Type II: High-pressure appliances (split systems, heat pumps, commercial chillers); 3) Type III: Low-pressure appliances (low-pressure chillers); and 4) Universal: Certification covering all three equipment types. Technicians must pass a Core exam plus the relevant specialty sections at an EPA-approved testing organization.',
      citation: 'EPA Section 608 Technician Certification (40 CFR Part 82 Subpart F). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference.',
    ),
    (
      id: 'seed-faq-033',
      domain: 'florida_licensure',
      conceptId: 'licensure.cam.requirements',
      title: 'What are the licensing and renewal rules for Florida Community Association Managers (CAM)?',
      body: 'What pre-licensing hours and biennial continuing education are required under Chapter 468?',
      answer: 'Under Part VIII of Chapter 468, Florida Statutes, managing community associations for pay needs a CAM license when the association or associations served have more than 10 units or an annual budget over \$100,000 (Section 468.431). Applicants must complete at least 16 hours of pre-licensure education, in person or through interactive real-time instruction, within 12 months before the exam (Rule 61E14-1.001, F.A.C.), and pass the state exam. Licensees complete 15 hours of continuing education each two-year renewal cycle (Rule 61E14-4.001): 3 hours legal update; 3 hours insurance and financial management; 3 hours operation of the association\'s physical property; 3 hours human resources; and 3 more hours in those areas or a directly related course. Managers who serve homeowners\' associations must also complete 5 hours specific to homeowners\' associations, 3 of them on recordkeeping (Section 468.4337).',
      citation: 'Florida Regulatory Council of Community Association Managers (Part VIII, Ch. 468, Fla. Stat.; Rules 61E14-1.001 and 61E14-4.001, F.A.C.). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference.',
    ),
    (
      id: 'seed-faq-034',
      domain: 'florida_licensure',
      conceptId: 'licensure.barbering.examination',
      title: 'What is the difference between a Florida Barber license and a Restricted Barber license?',
      body: 'What training hour thresholds and service scopes apply to barbers under Florida Chapter 476?',
      answer: 'Under Section 476.114, Florida Statutes, a Florida barber license requires being at least 16, completing at least 900 hours of training as set by the Board (a school may certify a student for the exam after 600 actual school hours), and passing the required examination set by Board rule. Section 476.144(6) also provides a restricted barber license: the applicant either completes a Board-approved restricted course or has held an active license in another state or country within the previous 5 years, and passes a written exam on Florida barbering laws and rules. A restricted license limits practice to the specific areas in which the applicant has shown competence, as set by Board rule (Chapter 61G3, F.A.C.).',
      citation: 'Florida Barbers\' Board (§ 476.114 and § 476.144, Fla. Stat.). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference.',
    ),
    (
      id: 'seed-faq-035',
      domain: 'florida_licensure',
      conceptId: 'licensure.appraisal.trainee',
      title: 'What are the entry requirements for a Florida Registered Trainee Real Estate Appraiser?',
      body: 'What pre-requisite courses and supervisory oversight are needed before beginning appraisal practice?',
      answer: 'Under Section 475.617, Florida Statutes, a registered trainee appraiser applicant must complete at least 100 hours of Board-approved qualifying education in subjects related to real estate appraisal, including coverage of the Uniform Standards of Professional Appraisal Practice (USPAP); the Board may raise this to no more than 125 hours. A registered trainee may accept appraisal assignments only from a primary or secondary supervisory appraiser and works under the direct supervision of a certified residential or certified general appraiser (Section 475.611). The Board sets by rule how many trainees each supervisor may have.',
      citation: 'Florida Real Estate Appraisal Board (§ 475.611 and § 475.617, Fla. Stat.). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference.',
    ),
    (
      id: 'seed-faq-036',
      domain: 'florida_licensure',
      conceptId: 'licensure.dbpr.background_disclosure',
      title: 'How does Florida DBPR review applicant background disclosures and criminal history?',
      body: 'Are criminal records automatic disqualifiers for professional licensing under Chapter 455?',
      answer: 'A past criminal record is not an automatic bar to licensure in Florida. Under Section 112.011, Florida Statutes, a person may be denied a license because of a felony or first-degree misdemeanor only if the crime is directly related to the standards needed to protect public health, safety and welfare for that occupation. For barbers, cosmetologists, certain construction contractors and other DBPR professions offered as training to inmates, Section 455.213(3) adds that a conviction more than 5 years before the application may not be grounds for denial (except certain serious crimes listed in the statute, when they relate to the profession), and a board may not deny an application solely because the applicant is currently confined or under supervision. Lying on an application is separate grounds for discipline: Section 455.227(1)(h) covers obtaining or trying to obtain a license by fraudulent misrepresentation.',
      citation: 'Florida DBPR General Licensing Provisions (§ 112.011, § 455.213 and § 455.227, Fla. Stat.). Checked against the official text on 6 December 2026 by an AI assistant. Note: Platform-curated educational reference; does not constitute legal counsel.',
    ),
  ];

  /// Returns all 36 seed questions formatted as [CommunityQuestion] domain entities.
  static List<CommunityQuestion> get allQuestions {
    return _rawFaqs.map((faq) {
      return CommunityQuestion(
        id: faq.id,
        authorId: 'offline-demo',
        title: faq.title,
        bodyMarkdown: faq.body,
        status: 'published',
        isSeeded: true,
        conceptId: faq.conceptId,
        viewCount: 0,
        upvoteCount: 0,
        answerCount: 1,
        createdAt: freshness[faq.id]!.added,
        updatedAt: freshness[faq.id]!.lastChanged,
      );
    }).toList();
  }

  /// Returns the corresponding [CommunityAnswer] for a given [questionId].
  static List<CommunityAnswer> getAnswersForQuestion(String questionId) {
    final match = _rawFaqs.where((f) => f.id == questionId).firstOrNull;
    if (match == null) return const [];

    return [
      CommunityAnswer(
        id: '${match.id}-ans-01',
        questionId: match.id,
        authorId: 'offline-demo',
        bodyMarkdown: '${match.answer}\n\nSource: ${match.citation}',
        isAiGenerated: false,
        isAccepted: true,
        status: 'published',
        upvoteCount: 0,
        createdAt: freshness[match.id]!.added,
        updatedAt: freshness[match.id]!.lastChanged,
      ),
    ];
  }

  /// Looks up seed FAQs filtered by domain.
  static List<CommunityQuestion> getByDomain(String domain) {
    return _rawFaqs
        .where((f) => f.domain == domain)
        .map((f) => CommunityQuestion(
              id: f.id,
              authorId: 'offline-demo',
              title: f.title,
              bodyMarkdown: f.body,
              status: 'published',
              isSeeded: true,
              conceptId: f.conceptId,
              viewCount: 0,
              upvoteCount: 0,
              answerCount: 1,
              createdAt: freshness[f.id]!.added,
              updatedAt: freshness[f.id]!.lastChanged,
            ))
        .toList();
  }
}

/// The dates and checker of one built-in FAQ answer
/// (docs/product/CONTENT_FRESHNESS_FOR_LEARNERS.md, Part 2).
class SeedFaqFreshness {
  const SeedFaqFreshness({
    required this.volatilityClass,
    required this.added,
    required this.lastChanged,
    required this.checkBy,
    required this.checkedAt,
    required this.checkerKind,
    required this.checkerLabel,
    required this.checkedAgainst,
    this.checkedAgainstUrl,
    required this.comparisonRecorded,
  });

  /// V0 timeless to V3 regulated.
  final String volatilityClass;
  final DateTime added;
  final DateTime lastChanged;
  final DateTime checkBy;
  final DateTime checkedAt;

  /// 'ai', 'person' or 'automatic'.
  final String checkerKind;
  final String checkerLabel;
  final String checkedAgainst;

  /// Link to [checkedAgainst], when the check recorded one.
  final String? checkedAgainstUrl;

  /// False for the October 2026 marks, which say only that the answer was
  /// marked verified, not what it was compared with.
  final bool comparisonRecorded;
}
