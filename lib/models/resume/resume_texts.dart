/// Every learner-facing word of the résumé builder (NS-3), in one place so
/// the owner can approve them together (plan §11, decision 5). Changing one
/// is a wording change that needs the owner's yes.
abstract final class ResumeTexts {
  // Library entry.
  static const libraryTitle = 'Résumé';
  static const librarySubtitle =
      'Write one and save it as PDF, Word or text. Kept in this browser only.';

  // Screen.
  static const screenTitle = 'Résumé';
  static const sharedDevice =
      'Saved in this browser only. Anyone who uses this browser can open it.';
  static const backupReminder =
      "Clearing this browser's data deletes it too. After big changes, save "
      'a backup or a Word copy.';
  static const templateNote =
      'One column, standard headings and plain text, so hiring software can '
      'read it.';

  // Section headings, also used in the exported files (ATS-safe names).
  static const contact = 'Contact';
  static const summary = 'Summary';
  static const experience = 'Experience';
  static const education = 'Education';
  static const skills = 'Skills';
  static const certifications = 'Certifications and licences';

  // Contact.
  static const name = 'Full name';
  static const headline = 'Job title or headline (optional)';
  static const email = 'Email';
  static const phone = 'Phone';
  static const city = 'City';
  static const region = 'State';
  static const link = 'Web link (optional), for example LinkedIn';
  static const noAddress =
      'City and state are enough. Leave out your street address, date of '
      'birth and photo.';

  // Summary.
  static const summaryHint =
      'Two or three lines: what you do well and the job you want.';

  // Experience.
  static const jobTitle = 'Job title';
  static const employer = 'Employer or organisation';
  static const location = 'Location (optional)';
  static const start = 'Start (year-month, like 2024-05)';
  static const end = 'End (leave empty if you still do it)';
  static const whatYouDid = 'What did you do, and what came of it?';
  static const whatYouDidHint =
      'One point per line. Start with a verb, for example: Trained 4 new '
      'staff; order mistakes fell.';
  static const addExperience = 'Add experience';
  static const present = 'Present';

  // Education.
  static const school = 'School or college';
  static const credential = 'Diploma, degree or certificate';
  static const area = 'Field of study (optional)';
  static const addEducation = 'Add education';

  // Skills.
  static const skillsLabel = 'Skills, one per line or separated by commas';
  static const skillsHint =
      'Choose ones you can give an example of. If you meet a job ad\'s '
      'minimum requirements, say so in its own words.';

  // Certifications and licences.
  static const certName = 'Certification or licence';
  static const certIssuer = 'Who issued it';
  static const certDate = 'Date (year-month)';
  static const certNote =
      'Only ones you hold. A course you studied in LearningApp is not a '
      'certification.';
  static const addCertification = 'Add a certification or licence';

  static const remove = 'Remove';

  // Federal option.
  static const federal = 'Applying for a US federal job';
  static const federalNote = 'Federal job résumés may be at most two pages.';
  static String federalTooLong(int pages) =>
      'This is $pages pages. Federal job résumés may be at most two pages.';

  // Social Security number warning.
  static const ssnWarning =
      "This looks like a Social Security number. Don't put it on a résumé.";

  // Teen tips.
  static const teenTipsTitle = 'Tips for a first résumé';
  static const teenTips = [
    'City and state are enough. Leave out your home address.',
    'Leave out your date of birth.',
    'School clubs, sports, volunteering, babysitting and helping neighbours '
        'count as experience.',
    'Under 18? Federal rules limit the hours and kinds of work you can do. '
        'The U.S. Department of Labor explains them on its YouthRules pages.',
  ];
  static const youthRulesLink = 'YouthRules (U.S. Department of Labor)';
  static const youthRulesUrl = 'https://www.dol.gov/agencies/whd/youthrules';

  // Checks before export.
  static const checksTitle = 'Before you send it';
  static const checksClear = 'Nothing to fix. Read it once more for spelling.';
  static const checkName = 'Add your name.';
  static const checkContact = 'Add an email or a phone number.';
  static String checkEntry(String section, int n) =>
      '$section $n: add the missing title or name.';
  static String checkDateFormat(String section, int n) =>
      '$section $n: write dates as year-month, like 2024-05.';
  static const dateFormat = 'Write it as year-month, like 2024-05.';
  static String checkDateOrder(String section, int n) =>
      '$section $n: the start is after the end.';
  static const checkSsn =
      'Something looks like a Social Security number. Take it out.';

  // Export and import.
  static const exportTitle = 'Save or copy';
  static const exportPdf = 'Save as PDF';
  static const exportDocx = 'Save as Word (.docx)';
  static const copyText = 'Copy as plain text';
  static const exportJson = 'Save a backup (JSON Resume)';
  static const importJson = 'Open a backup';
  static const copied = 'Copied. Paste it into the application form.';
  static const downloaded = 'Saved to your downloads. Nothing was uploaded.';
  static const downloadFailed = "This browser didn't save the file.";
  static const importReplaceTitle = 'Replace your résumé?';
  static const importReplaceBody =
      'The backup replaces what is here now. This cannot be undone.';
  static const importReplace = 'Replace';
  static const imported = 'Backup opened.';
  static String importedSkipped(List<String> parts) =>
      'Backup opened. Not kept: ${parts.join(', ')}.';
  static const importFailed = "That file isn't a JSON Resume backup.";

  // Deleting.
  static const delete = 'Delete my résumé';
  static const deleteTitle = 'Delete your résumé?';
  static const deleteBody =
      'This removes it from this browser. It cannot be undone. Files you '
      'saved stay where you saved them.';
  static const deleteConfirm = 'Delete';
  static const deleted = 'Your résumé was deleted from this browser.';
  static const cancel = 'Cancel';

  // A résumé started without signing in.
  static const guestFound =
      'You started a résumé in this browser without signing in.';
  static const guestUse = 'Use it here';

  // Settings (shown whenever a résumé is saved, switch on or off).
  static const settingsSubtitle = 'A résumé is saved in this browser';

  // From the app (NS-4, behind learning.resume_from_app).
  static const fromAppTitle = 'From what you studied here';
  static const fromAppIntro =
      'Lines the app can back up. Add one, then change it as you like. '
      "Exams and licences you passed are yours to type: the app doesn't "
      'fill them in.';
  static const fromAppEmpty =
      'Nothing here yet. A line appears once you have practiced topics for '
      'a goal.';
  static const studyInstitution = 'LearningApp (online self-study)';
  static String studyLinePrefix(String title) => 'Studied $title:';
  static String studyLine(String title, int practiced, int total) =>
      'Studied $title: $practiced of $total topics practiced';
  static const addToEducation = 'Add to Education';
  static const addedToEducation = 'In your Education';

  // Words for a job (O*NET).
  static const jobWordsTitle = 'Words for a job';
  static const jobWordsIntro =
      'Skills and tasks that U.S. Department of Labor data lists for a job. '
      'Use only the ones that are true for you, and say what you did.';
  static const jobWordsSearch = 'Job title, for example Cashier';
  static const jobWordsNone =
      'No job with that name. Try a shorter or more general title.';
  static const jobWordsSkills = 'Skills: tap one to add it to your Skills';
  static const jobWordsTasks = 'What people in this job do: tap one to copy it';
  static const skillAdded = 'Added to your Skills.';
  static const taskCopied =
      'Copied. Paste it into Experience and make it about what you did.';
  static const jobWordsFailed = "The list of jobs didn't open.";
  static const onetLicense = 'CC BY 4.0 license';
  static const onetLicenseUrl = 'https://creativecommons.org/licenses/by/4.0/';

  // Compare with a job ad.
  static const adTitle = 'Compare with a job ad';
  static const adIntro =
      'Paste a job ad to see which of its words your résumé already uses. '
      'The ad stays on this screen and is not saved.';
  static const adField = 'Job ad text';
  static const adCompare = 'Compare';
  static const adFound = 'Already in your résumé';
  static const adMissing = 'Not in your résumé yet';
  static const adMissingNote =
      "Add a word only if it is true for you. If you meet the ad's minimum "
      'requirements, say so in its words.';
  static const adNothing = 'No words to compare. Paste more of the ad.';
  static const adNone = 'None';

  // Sign-out reminder.
  static const signOutTitle = 'Your résumé stays in this browser';
  static const signOutDeleteAndSignOut = 'Delete it and sign out';
  static const signOut = 'Sign out';
}
