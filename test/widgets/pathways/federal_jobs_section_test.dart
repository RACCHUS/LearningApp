import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/pathways/federal_jobs.dart';
import 'package:learning_pwa/providers/federal_jobs_provider.dart';
import 'package:learning_pwa/services/pathways/federal_jobs_service.dart';
import 'package:learning_pwa/widgets/pathways/federal_jobs_section.dart';

class _FakeService extends FederalJobsService {
  _FakeService(this.answer);
  final FederalJobsAnswer answer;
  final asked = <String>[];

  @override
  Future<FederalJobsAnswer> search(String keyword) async {
    asked.add(keyword);
    return answer;
  }
}

Future<_FakeService> _pump(WidgetTester tester, {required bool on, required FederalJobsAnswer answer}) async {
  final service = _FakeService(answer);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      federalJobsEnabledProvider.overrideWithValue(on),
      federalJobsServiceProvider.overrideWithValue(service),
    ],
    child: const MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: FederalJobsSection(keyword: 'Registered Nurses'))),
    ),
  ));
  await tester.pumpAndSettle();
  return service;
}

void main() {
  final listing = FederalJobsAnswer.fromJson({
    'total': 37,
    'jobs': [
      {
        'title': 'Registered Nurse',
        'organization': 'Veterans Health Administration',
        'location': 'Tampa, Florida',
        'closes_on': '2027-01-15',
        'url': 'https://www.usajobs.gov/GetJob/ViewDetails/123',
      },
    ],
  }, 'Registered Nurses');

  testWidgets('off: nothing shows and USAJOBS is never asked', (tester) async {
    final service = await _pump(tester, on: false, answer: listing);
    expect(find.byKey(const Key('federal-jobs')), findsNothing);
    expect(service.asked, isEmpty);
  });

  testWidgets('on: open jobs for the career, each with agency, place and closing date', (tester) async {
    final service = await _pump(tester, on: true, answer: listing);
    expect(service.asked, ['Registered Nurses']);
    expect(find.text(FederalJobsTexts.title), findsOneWidget);
    expect(find.text('Registered Nurse'), findsOneWidget);
    expect(find.textContaining('Veterans Health Administration'), findsOneWidget);
    expect(find.textContaining('Closes Jan 15, 2027'), findsOneWidget);
    expect(find.text('Showing 1 of 37 open jobs.'), findsOneWidget);
    expect(find.byKey(const Key('federal-jobs-see-all')), findsOneWidget);
  });

  testWidgets('not set up yet: says so and still links to USAJOBS', (tester) async {
    await _pump(tester, on: true, answer: FederalJobsAnswer.linkOnly('Registered Nurses', 'not_configured'));
    expect(find.byKey(const Key('federal-jobs-unavailable')), findsOneWidget);
    expect(find.byKey(const Key('federal-jobs-see-all')), findsOneWidget);
  });

  testWidgets('no matches: says so', (tester) async {
    await _pump(tester, on: true, answer: FederalJobsAnswer.fromJson({'jobs': [], 'total': 0}, 'Registered Nurses'));
    expect(find.byKey(const Key('federal-jobs-none')), findsOneWidget);
  });
}
