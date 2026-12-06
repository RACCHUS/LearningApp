/// The optional product analytics notice, in the owner's approved words.
///
/// The notice names kinds of information, not single events. A new event or
/// report that fits one of [AnalyticsDataKind] is already covered: it changes
/// neither these words nor [productAnalyticsNoticeVersion]. A new kind needs
/// the owner's approval of new words and a new version. Changing the version
/// withdraws every opt-in and deletes what was recorded
/// (`analytics.invalidate_old_product_policy()`), so save such changes up and
/// make them together. See docs/analytics/ANA_101_PRODUCT_EVENT_DICTIONARY.md.
library;

/// Version of the notice this build shows (the opt-in dialog, the Learn card
/// and the Product analytics privacy screen). Change it together with these
/// words and with `analytics.product_release_gate.approved_policy_version`.
/// When the two differ, the app neither offers the opt-in nor records.
const String productAnalyticsNoticeVersion = 'kinds-2026-12-05';

/// The kinds of information a learner who opts in agrees to.
enum AnalyticsDataKind { use, failures, firstAnswers, groupComparisons }

extension AnalyticsDataKindNotice on AnalyticsDataKind {
  String get title => switch (this) {
        AnalyticsDataKind.use => 'What you use',
        AnalyticsDataKind.failures => 'When something fails',
        AnalyticsDataKind.firstAnswers =>
          'Your first answer to each scored question',
        AnalyticsDataKind.groupComparisons => 'Group comparisons',
      };

  String get notice => switch (this) {
        AnalyticsDataKind.use =>
          'Which main screens, lessons, simulations and official links you '
              'open, which official links we show you, when the app starts, '
              'whether a search found anything and the type of goal you '
              'choose. For simulations, whether you finish, leave or hit a '
              'fault.',
        AnalyticsDataKind.failures =>
          'Which part of the app failed and the kind of fault, such as no '
              'connection or a timeout.',
        AnalyticsDataKind.firstAnswers =>
          'Whether it was right and, for multiple choice, which option you '
              'picked. We use it to find faulty questions and to see whether '
              'scores go up after studying.',
        AnalyticsDataKind.groupComparisons =>
          'We may show you one of two reviewed versions of a lesson, picked '
              'at random, and compare how each group does. We also count '
              'things like how many people use the outside-study companion, '
              'come back to study after opening a link, study in the week '
              'after choosing their first goal, or take a LearningApp check '
              'after studying something outside it. We only show these '
              'results for groups of five or more people, and 20 or more for '
              'lesson comparisons.',
      };
}

const String productAnalyticsNoticeIntro =
    'Product analytics is optional and off by default. If you opt in, we '
    'record four kinds of information, linked to your account. Your learning '
    'progress, scores and study time are saved whether or not you opt in.';

const String productAnalyticsNeverNotice =
    'We never record anything you type, the words you search for, AI replies, '
    'lesson content, the names or links of what you study outside '
    'LearningApp, or payment details.';

const String productAnalyticsKeepNotice =
    'We keep most of it for up to 90 days. Your first answers and the lesson '
    'version you were given are kept until you opt out or delete your '
    'account. Withdrawing deletes what was recorded.';

const String productAnalyticsChangesNotice =
    'We may record new details within these four kinds without asking you '
    'again. Before we record a new kind of information, we will ask you to '
    'opt in again.';

/// The short version on the Learn card, which links to the whole notice.
const String productAnalyticsCardNotice =
    'If you opt in, we record what you use in LearningApp, when something '
    'fails and your first answer to each question we score, linked to your '
    'account. We may also compare two versions of a lesson. We never record '
    'what you type, AI replies, lesson content, or the names or links of what '
    'you study outside LearningApp. You can withdraw at any time, which '
    'deletes what was recorded.';
