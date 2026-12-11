import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/goal_finder/figure_it_out_start.dart';
import 'package:learning_pwa/models/pre_reader_profile.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/goal_finder/goal_finder_provider.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/screens/learn/figure_it_out_screen.dart';
import 'package:learning_pwa/services/picture_path_sounds/picture_path_sounds.dart';
import 'package:learning_pwa/services/pre_reader_audio_service.dart';
import 'package:learning_pwa/widgets/goal_finder/book_picture_answer.dart';
import 'package:learning_pwa/widgets/goal_finder/interview_speaker.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth(super.state);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingSpeech extends PreReaderAudioService {
  final List<String> spoken = [];
  int stops = 0;

  @override
  Future<void> speak(
    String text, {
    PreReaderTrack track = PreReaderTrack.adult,
    double? customRate,
  }) async {
    spoken.add(text);
  }

  @override
  Future<void> stop() async => stops++;
}

class _RecordingSounds extends PicturePathSounds {
  final List<String> played = [];

  @override
  void tap() => played.add('tap');
}

/// Read once, outside the test clock.
final _questionMap = File(
  'content/figure_it_out/question_map.json',
).readAsStringSync();

/// Help me figure it out's book picture answer and speaker (figure-it-out
/// plan §3.2, FIO-5), at phone and desktop width.
void main() {
  late _RecordingSpeech speech;
  late _RecordingSounds sounds;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    speech = _RecordingSpeech();
    sounds = _RecordingSounds();
  });

  Future<GoRouter> pump(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final r = GoRouter(
      initialLocation: '/learn',
      routes: [
        GoRoute(
          path: '/learn',
          builder: (context, state) => const Scaffold(body: Text('Learn page')),
        ),
        GoRoute(
          path: '/figure-it-out',
          builder: (context, state) => FigureItOutScreen(
            start: FigureItOutStart.fromQuery(state.uri.queryParameters),
          ),
        ),
        for (final path in ['/literacy/who', '/literacy'])
          GoRoute(
            path: path,
            builder: (context, state) =>
                Scaffold(body: Text('Opened ${state.uri}')),
          ),
      ],
    );
    addTearDown(r.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          goalFinderEnabledProvider.overrideWithValue(true),
          authProvider.overrideWith((ref) => _Auth(AuthInitial())),
          questionMapLoaderProvider.overrideWithValue(() async => _questionMap),
          preReaderAudioServiceProvider.overrideWithValue(speech),
          picturePathSoundsProvider.overrideWithValue(sounds),
          preReaderProvider.overrideWith(
            (ref) => PreReaderNotifier(audioService: speech),
          ),
        ],
        child: MaterialApp.router(routerConfig: r),
      ),
    );
    await tester.pumpAndSettle();
    r.push('/figure-it-out');
    await tester.pumpAndSettle();
    return r;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  const step1Spoken =
      'Which is closest to you? Tap one. You can go back at any time, and '
      'nothing starts until you choose. I have no idea yet. I know the area '
      'I like. I know the job I want. I know the course, certificate or '
      "program I want. I'm in a program or class, and I don't know what to "
      'study. I just want to learn one thing, like a skill, a trick or a '
      "recipe. I'm choosing for someone else, like my child or a family "
      'member. Learn to read and write.';

  for (final (name, size) in [
    ('phone', const Size(375, 667)),
    ('desktop', const Size(1280, 900)),
  ]) {
    group('at $name width', () {
      testWidgets('the book answer is the open book, the same size as the '
          'others, in its place, and opens the pictures path', (tester) async {
        final r = await pump(tester, size);
        final book = find.byKey(const Key('figure-answer-read_write'));
        expect(tester.widget(book), isA<BookPictureAnswer>());
        expect(
          find.descendant(
            of: book,
            matching: find.byIcon(Icons.menu_book_rounded),
          ),
          findsOneWidget,
        );
        // No emoji on it, and the label is the map's.
        expect(find.text('📖'), findsNothing);
        expect(
          find.descendant(
            of: book,
            matching: find.text('Learn to read and write'),
          ),
          findsOneWidget,
        );
        // Same width and at least the same height as its neighbour, and
        // last in the fixed order.
        final other = tester.getRect(
          find.byKey(const Key('figure-answer-for_someone')),
        );
        final rect = tester.getRect(book);
        expect(rect.width, other.width);
        expect(rect.height, greaterThanOrEqualTo(64));
        expect(rect.top, greaterThan(other.top));
        // Its accessible name is the spoken label; it never names a problem.
        expect(
          tester.getSemantics(book),
          containsSemantics(
            label: 'Learn to read and write',
            isButton: true,
            hasTapAction: true,
          ),
        );

        await tap(tester, book);
        expect(sounds.played, ['tap']);
        expect(r.state.uri.toString(), '/literacy/who');
        // Nothing was said on the way.
        expect(speech.spoken, isEmpty);
      });

      testWidgets('the speaker sits before Help, never speaks by itself, and '
          'reads the question and its answers', (tester) async {
        await pump(tester, size);
        expect(speech.spoken, isEmpty);

        final speaker = find.byKey(const Key('figure-speaker'));
        final help = find.byType(HelpAction);
        expect(speaker, findsOneWidget);
        expect(
          tester.getCenter(speaker).dx,
          lessThan(tester.getCenter(help).dx),
        );
        expect(find.byTooltip(InterviewSpeaker.tooltip), findsOneWidget);

        await tap(tester, speaker);
        expect(speech.spoken, [step1Spoken]);
        expect(sounds.played, ['tap']);
      });

      testWidgets('on later questions it reads the answers and the choices '
          'under them', (tester) async {
        await pump(tester, size);
        await tap(tester, find.byKey(const Key('figure-answer-for_someone')));
        await tap(tester, find.byKey(const Key('figure-speaker')));
        expect(speech.spoken.single, startsWith('Who is it for? My child.'));
        expect(
          speech.spoken.single,
          endsWith("Skip. Not sure. Show me what you've got so far."),
        );
        expect(speech.spoken.single, isNot(contains('👪')));

        // Picture tiles: each read by its spoken label.
        await tap(tester, find.byKey(const Key('figure-back-button')));
        await tap(tester, find.byKey(const Key('figure-answer-no_idea')));
        await tap(tester, find.byKey(const Key('figure-speaker')));
        expect(speech.spoken.last, contains('Building and fixing things.'));
      });

      testWidgets('leaving stops what it was reading', (tester) async {
        final r = await pump(tester, size);
        await tap(tester, find.byKey(const Key('figure-speaker')));
        final stops = speech.stops;
        r.pop();
        await tester.pumpAndSettle();
        expect(find.text('Learn page'), findsOneWidget);
        expect(speech.stops, greaterThan(stops));
      });
    });
  }

  testWidgets('switch off: no speaker and no book picture', (tester) async {
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          goalFinderEnabledProvider.overrideWithValue(false),
          authProvider.overrideWith((ref) => _Auth(AuthInitial())),
          questionMapLoaderProvider.overrideWithValue(() async => _questionMap),
          preReaderAudioServiceProvider.overrideWithValue(speech),
        ],
        child: const MaterialApp(home: FigureItOutScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('figure-speaker')), findsNothing);
    expect(find.byType(BookPictureAnswer), findsNothing);
  });
}
