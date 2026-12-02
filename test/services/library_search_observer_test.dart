import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/services/analytics/library_search_observer.dart';

void main() {
  late List<String> sent;
  late LibrarySearchObserver observer;

  void show(String query,
          {int results = 0, bool ready = true, bool goalOnly = false}) =>
      observer.update(
          query: query, goalOnly: goalOnly, ready: ready, results: results);

  setUp(() {
    sent = [];
    observer = LibrarySearchObserver((kind, [d = const {}]) async {
      sent.add('${kind.name} ${d['source_type']} ${d['result_band']}');
    });
  });

  // testWidgets gives a fake clock: pump(duration) advances the timer.
  testWidgets('counts a settled search once, by how much it found',
      (tester) async {
    for (final (query, results) in [('a1', 0), ('a2', 1), ('a3', 5), ('a4', 6)]) {
      show(query, results: results);
      await tester.pump(const Duration(seconds: 1));
      show(query, results: results); // a rebuild is not a new search
      await tester.pump(const Duration(seconds: 2));
    }
    expect(sent.map((s) => s.split(' ').last), ['none', 'few', 'few', 'many']);
    observer.dispose();
    expect(sent, hasLength(4));
  });

  testWidgets('half-typed words are not searches', (tester) async {
    for (final part in ['c', 'ca', 'calc', 'calculus']) {
      show(part, results: 3);
      await tester.pump(const Duration(milliseconds: 600));
    }
    expect(sent, isEmpty);
    await tester.pump(const Duration(milliseconds: 400));
    expect(sent, ['resourceSearchSubmitted library few']);
    show('');
    show('c');
    await tester.pump(const Duration(seconds: 2));
    expect(sent, hasLength(1));
  });

  testWidgets('loading or failed results are never "found nothing"',
      (tester) async {
    show('calculus', ready: false);
    await tester.pump(const Duration(seconds: 5));
    expect(sent, isEmpty);
    show('calculus', results: 9);
    await tester.pump(const Duration(milliseconds: 500));
    show('calculus', results: 9, ready: false); // reloading
    await tester.pump(const Duration(seconds: 5));
    expect(sent, isEmpty);
  });

  testWidgets('widening from the goal to the whole library counts again',
      (tester) async {
    show('calculus', goalOnly: true);
    await tester.pump(const Duration(seconds: 1));
    show('calculus', results: 8);
    await tester.pump(const Duration(seconds: 1));
    expect(sent, [
      'resourceSearchSubmitted library_goal none',
      'resourceSearchSubmitted library many',
    ]);
  });

  testWidgets('leaving right after the results appear still counts',
      (tester) async {
    show('calculus', results: 2);
    observer.dispose();
    expect(sent, ['resourceSearchSubmitted library few']);
    await tester.pump(const Duration(seconds: 2));
    expect(sent, hasLength(1));
  });
}
