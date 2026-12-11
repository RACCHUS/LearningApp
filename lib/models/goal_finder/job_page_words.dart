import 'plan_card.dart';

/// Plain words for the job pages (figure-it-out plan FIO-7, behind
/// `learning.goal_finder`): the occupation page and the job explorer list
/// say how much preparation a job usually needs instead of "Job Zone", and
/// keep the SOC and CIP codes in a small details line. The words need the
/// owner's yes before switch-on (plan §15.6). Pay waits for GJ-4.
abstract final class JobPageWords {
  static const appBarTitle = 'About this job';
  static const whatYoudDo = "What you'd do";
  static const preparationHeading = 'How much preparation it needs';
  static const preparationUnknown =
      "We don't know yet how much preparation this job needs.";

  static const fieldsHeading = 'Fields of study for this job';
  static const fieldsIntro =
      'Federal data links these fields of study to this job:';
  static const fieldsNone = 'No field of study is linked to this job yet.';
  static const crosswalkNote =
      'These links come from federal data (NCES and BLS). Studying a field '
      'does not guarantee the job.';

  // Explorer list.
  static const jobsTab = 'Jobs';
  static const fieldsTab = 'Fields of study';
  static const anyPreparation = 'Any preparation';
  static const noFieldsListed = 'No fields of study to show.';
  static const noJobsMatch = 'No jobs need that much preparation here.';

  /// How much preparation the job needs, O*NET Job Zone 1–5 in plain words.
  static String preparation(int zone) => switch (zone) {
    1 => 'Needs little or no preparation',
    2 => 'Needs some preparation',
    3 => 'Needs a fair amount of preparation',
    4 => 'Needs a lot of preparation',
    _ => 'Needs a great deal of preparation',
  };

  /// The approved plan-card line (§3.4 B): "Usually takes … to get into."
  static String takes(int zone) =>
      'Usually takes ${jobZoneInWords(zone)} to get into.';

  /// What people in the job usually have, from O*NET's Job Zone notes.
  static String usuallyHave(int zone) => switch (zone) {
    1 => 'Some ask for a high school diploma or GED. You learn on the job.',
    2 => 'Usually a high school diploma or GED, then training on the job.',
    3 =>
      'Usually a training course, an apprenticeship, work experience or a '
          'two-year (associate) degree.',
    4 => "Most need a four-year (bachelor's) degree, but some don't.",
    _ =>
      "Most need more study after a four-year degree, such as a master's, "
          'a doctorate, or a law or medical degree.',
  };

  /// The explorer's preparation filters. Zone 2 stands for "1 or 2".
  static String filter(int zone) => switch (zone) {
    2 => 'A year or less',
    3 => '1 to 2 years',
    4 => 'About 4 years',
    _ => 'More than 4 years',
  };

  /// The small details line on a job: its SOC code and Job Zone.
  static String jobDetails(String code, int? zone) => [
    'Job code (SOC) $code',
    if (zone != null) 'O*NET Job Zone $zone',
  ].join(' · ');

  /// The small details line on a field of study.
  static String fieldDetails(String code) => 'Field code (CIP) $code';
}
