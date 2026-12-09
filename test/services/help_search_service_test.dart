import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/data/help_topics.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/services/help_search_service.dart';

void main() {
  const service = HelpSearchService();

  String firstTitle(String query) => service.search(helpTopics, query).first.title;

  test('timer aliases find Study timer & breaks', () {
    expect(firstTitle('timer'), 'Study timer & breaks');
    expect(firstTitle('pomodoro'), 'Study timer & breaks');
    expect(firstTitle('break'), 'Study timer & breaks');
  });

  test('résumé, job, licence and business words find Use what you learned', () {
    for (final q in ['resume', 'CV', 'licence', 'license', 'start a business', 'apprenticeship', 'league']) {
      expect(firstTitle(q), 'Use what you learned', reason: q);
    }
    expect(service.search(helpTopics, 'resume').map((t) => t.title), contains('Hear, pause, and replay'),
        reason: 'playback is still found for "resume"');
    final topic = helpTopics.singleWhere((t) => t.id == 'put-it-to-use');
    expect(topic.featureKey, SiteFeatureKeys.learningPutItToUse, reason: 'hidden while the switch is off');
    expect(topic.actionRoute, '/put-it-to-use');
  });

  test('goal finds Daily study goal', () {
    final results = service.search(helpTopics, 'goal');
    expect(results.map((topic) => topic.title), contains('Daily study goal'));
  });

  test('batch finds Cards per study session', () {
    expect(firstTitle('batch'), 'Cards per study session');
  });

  test('retention finds Completion vs retention', () {
    expect(firstTitle('retention'), 'Completion vs retention');
  });

  test('mock exam finds Mock exams', () {
    expect(firstTitle('mock exam'), 'Mock exams');
  });

  test('the label learners see on new features is explained', () {
    expect(firstTitle('Experimental'), 'What "Experimental" means');
  });

  test('search is case and punctuation insensitive', () {
    expect(firstTitle('POMODORO!'), 'Study timer & breaks');
  });

  test('nonsense query returns no results', () {
    expect(service.search(helpTopics, 'xyzzy-no-such-help-topic'), isEmpty);
  });

  test('empty query preserves catalog order', () {
    expect(service.search(helpTopics, ''), helpTopics);
  });
}
