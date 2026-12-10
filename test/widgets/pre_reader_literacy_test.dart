import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/phonics_item.dart';
import 'package:learning_pwa/models/pre_reader_profile.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/screens/literacy/foundational_literacy_screen.dart';
import 'package:learning_pwa/services/pre_reader_audio_service.dart';
import 'package:learning_pwa/theme/app_theme.dart';
import 'package:learning_pwa/widgets/literacy/audio_phonics_widget.dart';
import 'package:learning_pwa/widgets/literacy/letter_tracing_canvas.dart';
import 'package:learning_pwa/widgets/literacy/pre_reader_picture_grid_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers/platform_channel_fakes.dart';

class _FakePreReaderAudioService implements PreReaderAudioService {
  final List<String> spoken = [];

  @override
  Future<void> speak(
    String text, {
    PreReaderTrack track = PreReaderTrack.adult,
    double? customRate,
  }) async {
    spoken.add(text);
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> enablePreReaderDefaults({
    PreReaderTrack track = PreReaderTrack.adult,
  }) async {
    spoken.add('enabled_defaults');
  }

  @override
  Future<void> speakPhoneme(
    String letter,
    String phonemeSound,
    String anchorWord, {
    PreReaderTrack track = PreReaderTrack.adult,
  }) async {
    spoken.add('phoneme:$letter:$phonemeSound:$anchorWord');
  }

  @override
  Future<void> speakLetterName(
    String letter, {
    PreReaderTrack track = PreReaderTrack.adult,
  }) async {
    spoken.add('letter:$letter');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // The first try (research rule 36) is tested in
    // pre_reader_pictures_path_test.dart; here it is already done.
    SharedPreferences.setMockInitialValues({
      for (final track in PreReaderTrack.values)
        FoundationalLiteracyScreen.firstTryDoneKey(track): true,
    });
    installFakeTtsChannel();
  });

  group('PreReaderProfile & Notifier', () {
    test('enables adult and youth tracks with persistence', () async {
      final notifier = PreReaderNotifier();
      expect(notifier.state.enabled, isFalse);

      await notifier.enable(PreReaderTrack.adult);
      expect(notifier.state.enabled, isTrue);
      expect(notifier.state.track, PreReaderTrack.adult);

      await notifier.setTrack(PreReaderTrack.youth);
      expect(notifier.state.track, PreReaderTrack.youth);

      await notifier.toggleAutoSpeak();
      expect(notifier.state.autoSpeakScreens, isFalse);

      await notifier.disable();
      expect(notifier.state.enabled, isFalse);
    });
  });

  // The entry card, "who is learning" and the start screen are covered in
  // pre_reader_pictures_path_test.dart.

  group('AudioPhonicsWidget', () {
    testWidgets('renders target letter, listen button, and track anchors',
        (tester) async {
      final item = foundationalPhonicsCatalog.firstWhere((i) => i.letter == 'M');

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme(),
            home: Scaffold(
              body: AudioPhonicsWidget(item: item),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('M'), findsOneWidget);
      expect(find.text('Sound: "m"'), findsOneWidget);
      expect(find.byKey(const Key('phonics-listen-sound-btn')), findsOneWidget);

      // Default adult anchors include cash emoji '💵'
      expect(find.text('💵'), findsOneWidget);
      expect(find.byKey(const Key('anchor-card-Money')), findsOneWidget);

      // Tap correct anchor card
      await tester.tap(find.byKey(const Key('anchor-card-Money')));
      await tester.pumpAndSettle();

      // Word 'Money' is revealed upon matching
      expect(find.text('Money'), findsOneWidget);
    });

    testWidgets('displays youth anchors when youth track is active',
        (tester) async {
      final item = foundationalPhonicsCatalog.firstWhere((i) => i.letter == 'M');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preReaderProvider.overrideWith((ref) => PreReaderNotifier(
                  initialProfile: const PreReaderProfile(
                    enabled: true,
                    track: PreReaderTrack.youth,
                  ),
                )),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme(),
            home: Scaffold(
              body: AudioPhonicsWidget(item: item),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Youth anchors include '🐵'
      expect(find.text('🐵'), findsOneWidget);
      expect(find.byKey(const Key('anchor-card-Monkey')), findsOneWidget);

      // Tap youth anchor card
      await tester.tap(find.byKey(const Key('anchor-card-Monkey')));
      await tester.pumpAndSettle();

      // Word 'Monkey' is revealed upon matching
      expect(find.text('Monkey'), findsOneWidget);
    });
  });

  group('LetterTracingCanvas', () {
    testWidgets('renders tracing canvas and reset action for letter M',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme(),
            home: const Scaffold(
              body: LetterTracingCanvas(letter: 'M'),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Trace Letter M'), findsOneWidget);
      expect(find.byKey(const Key('tracing-reset-btn')), findsOneWidget);

      // Perform a drag touch gesture on the canvas
      final center = tester.getCenter(find.byType(CustomPaint).first);
      final gesture = await tester.startGesture(center);
      await gesture.moveBy(const Offset(20, 20));
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 100));

      // Tap reset
      await tester.tap(find.byKey(const Key('tracing-reset-btn')));
      await tester.pump(const Duration(milliseconds: 100));
    });
  });

  group('Non-Reader Audio Actionability & Layout Clarity', () {
    testWidgets('AudioPhonicsWidget speaks clear actionable instructions and provides audio feedback',
        (tester) async {
      final fakeAudio = _FakePreReaderAudioService();
      final item = foundationalPhonicsCatalog.firstWhere((i) => i.letter == 'A');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preReaderAudioServiceProvider.overrideWithValue(fakeAudio),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme(),
            home: Scaffold(
              body: AudioPhonicsWidget(item: item),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap the speaker button on the letter card
      final speakerBtn = find.byKey(const Key('phonics-listen-sound-btn'));
      expect(speakerBtn, findsOneWidget);
      await tester.tap(speakerBtn);
      await tester.pumpAndSettle();

      expect(
        fakeAudio.spoken.any((s) => s.contains('Tap the picture that starts with A.')),
        isTrue,
      );

      // The instruction's words speak when touched (research rule 17).
      final promptWords = find.byKey(const Key('phonics-goal-words'));
      expect(promptWords, findsOneWidget);
      await tester.tap(promptWords);
      await tester.pumpAndSettle();

      expect(
        fakeAudio.spoken.any((s) => s == 'Tap the picture that starts with A.'),
        isTrue,
      );

      // Listen to Hammer using individual anchor speaker
      final hammerSpeaker = find.byKey(const Key('anchor-listen-Hammer'));
      if (hammerSpeaker.evaluate().isNotEmpty) {
        await tester.tap(hammerSpeaker);
        await tester.pumpAndSettle();
        expect(fakeAudio.spoken.contains('Hammer'), isTrue);
      }

      // Tap an incorrect anchor card (Hammer)
      final wrongCard = find.byKey(const Key('anchor-card-Hammer'));
      if (wrongCard.evaluate().isNotEmpty) {
        await tester.tap(wrongCard);
        await tester.pumpAndSettle();
        expect(
          fakeAudio.spoken.any((s) => s == 'Hammer. Not that one. Try again.'),
          isTrue,
        );
      }

      // Tap correct anchor card (Apple)
      final appleCard = find.byKey(const Key('anchor-card-Apple'));
      expect(appleCard, findsOneWidget);
      await tester.tap(appleCard);
      await tester.pumpAndSettle();

      // Word 'Apple' is revealed upon matching
      expect(find.text('Apple'), findsOneWidget);
      expect(
        fakeAudio.spoken.any((s) => s == "That's right. Apple starts with A."),
        isTrue,
      );
    });

    testWidgets('Life skills opens the picture grid from the More page',
        (tester) async {
      final fakeAudio = _FakePreReaderAudioService();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preReaderAudioServiceProvider.overrideWithValue(fakeAudio),
          ],
          child: const MaterialApp(
            home: FoundationalLiteracyScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Invariant: banners that cluttered the letter screen are not present.
      expect(find.text('High-Stakes US Life Goals'), findsNothing);
      expect(find.text('Everyday Life & Survival Domains'), findsNothing);

      // One "hear it again" speaker in the app bar.
      fakeAudio.spoken.clear();
      await tester.tap(find.byKey(const Key('literacy-hear-again')));
      await tester.pumpAndSettle();
      expect(fakeAudio.spoken, [FoundationalLiteracyScreen.startPrompt]);

      await tester.tap(find.byKey(const Key('literacy-more')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('literacy-tile-life-skills')));
      await tester.pumpAndSettle();

      expect(find.byType(PreReaderPictureGridWidget), findsOneWidget);
      expect(
        fakeAudio.spoken.any((s) => s.startsWith('Life skills.')),
        isTrue,
      );
    });
  });
}
