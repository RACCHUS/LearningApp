import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/services/analytics/analytics_notice.dart';
import 'package:learning_pwa/services/analytics/product_event.dart';

/// The whole notice, in the order the app shows it.
String _shown() => [
      productAnalyticsNoticeIntro,
      for (final kind in AnalyticsDataKind.values) ...[kind.title, kind.notice],
      productAnalyticsNeverNotice,
      productAnalyticsKeepNotice,
      productAnalyticsChangesNotice,
      productAnalyticsCardNotice,
    ].join('\n');

/// The words the owner approved for each version. Changing a word means a new
/// version, which withdraws every opt-in: add an entry here only with the
/// owner's approval, and save changes up so it happens rarely.
const _approved = {
  'kinds-2026-12-05': '''
Product analytics is optional and off by default. If you opt in, we record four kinds of information, linked to your account. Your learning progress, scores and study time are saved whether or not you opt in.
What you use
Which main screens, lessons, simulations and official links you open, which official links we show you, when the app starts, whether a search found anything and the type of goal you choose. For simulations, whether you finish, leave or hit a fault.
When something fails
Which part of the app failed and the kind of fault, such as no connection or a timeout.
Your first answer to each scored question
Whether it was right and, for multiple choice, which option you picked. We use it to find faulty questions and to see whether scores go up after studying.
Group comparisons
We may show you one of two reviewed versions of a lesson, picked at random, and compare how each group does. We also count things like how many people use the outside-study companion, come back to study after opening a link, study in the week after choosing their first goal, or take a LearningApp check after studying something outside it. We only show these results for groups of five or more people, and 20 or more for lesson comparisons.
We never record anything you type, the words you search for, AI replies, lesson content, the names or links of what you study outside LearningApp, or payment details.
We keep most of it for up to 90 days. Your first answers and the lesson version you were given are kept until you opt out or delete your account. Withdrawing deletes what was recorded.
We may record new details within these four kinds without asking you again. Before we record a new kind of information, we will ask you to opt in again.
If you opt in, we record what you use in LearningApp, when something fails and your first answer to each question we score, linked to your account. We may also compare two versions of a lesson. We never record what you type, AI replies, lesson content, or the names or links of what you study outside LearningApp. You can withdraw at any time, which deletes what was recorded.''',
};

void main() {
  test('the notice shown is the one approved for its version', () {
    expect(_approved.keys, contains(productAnalyticsNoticeVersion));
    expect(_shown(), _approved[productAnalyticsNoticeVersion]);
  });

  test('every event is a kind of information the notice names', () {
    // A new event that fits an existing kind needs no new notice.
    for (final event in ProductEventKind.values) {
      expect(AnalyticsDataKind.values, contains(event.dataKind));
    }
    expect(
      ProductEventKind.featureErrorObserved.dataKind,
      AnalyticsDataKind.failures,
    );
  });
}
