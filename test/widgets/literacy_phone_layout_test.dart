import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/pre_reader_profile.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/screens/literacy/foundational_literacy_screen.dart';
import 'package:learning_pwa/screens/literacy/life_milestones_screen.dart';
import 'package:learning_pwa/services/pre_reader_audio_service.dart';
import 'package:learning_pwa/theme/app_theme.dart';
import 'package:learning_pwa/widgets/literacy/karaoke_story_reader_widget.dart';

/// Layout checks for the Stories reader and the driving-test page on a
/// 375 px phone and on a desktop window. A widget wider than the screen
/// fails these tests through Flutter's overflow error.
class _QuietAudio extends PreReaderAudioService {
  @override
  Future<void> speak(
    String text, {
    PreReaderTrack track = PreReaderTrack.adult,
    double? customRate,
  }) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> enablePreReaderDefaults({
    PreReaderTrack track = PreReaderTrack.adult,
  }) async {}
}

const _phone = Size(375, 812);
const _desktop = Size(1280, 800);

void _setSize(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Widget _app(Widget home) => ProviderScope(
  overrides: [preReaderAudioServiceProvider.overrideWithValue(_QuietAudio())],
  child: MaterialApp(theme: AppTheme.lightTheme(), home: home),
);

Future<void> _openStories(WidgetTester tester) async {
  await tester.pumpWidget(_app(const FoundationalLiteracyScreen()));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('literacy-more')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('literacy-tile-stories')));
  await tester.pumpAndSettle();
  expect(find.byType(KaraokeStoryReaderWidget), findsOneWidget);
}

/// Every control of the reader sits inside the reader.
void _expectReaderControlsInside(WidgetTester tester) {
  final reader = tester.getRect(find.byType(KaraokeStoryReaderWidget));
  for (final key in const [
    'story-prev-line-button',
    'story-play-line-button',
    'story-next-line-button',
  ]) {
    final rect = tester.getRect(find.byKey(Key(key)));
    expect(rect.left, greaterThanOrEqualTo(reader.left), reason: key);
    expect(rect.right, lessThanOrEqualTo(reader.right), reason: key);
  }
}

Future<void> _openDrivingTest(WidgetTester tester) async {
  await tester.pumpWidget(
    _app(
      const LifeMilestonesScreen(
        initialCategory: LifeMilestoneCategory.driverLicense,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Opens the page the way the app does, pushed over another page, so the
/// top bar also has a back arrow.
Future<void> _pushDrivingTest(WidgetTester tester) async {
  await tester.pumpWidget(
    _app(
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const LifeMilestonesScreen(
                  initialCategory: LifeMilestoneCategory.driverLicense,
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  expect(find.byType(BackButton), findsOneWidget);
}

/// The title ends before the first icon of the top bar starts.
void _expectTitleClearOfIcons(WidgetTester tester) {
  final title = tester.getRect(find.text('US Life Milestones'));
  final home = tester.getRect(find.byKey(const Key('milestones-home')));
  expect(title.right, lessThanOrEqualTo(home.left));
}

void main() {
  group('Stories reader', () {
    testWidgets('fits a 375 px phone', (tester) async {
      _setSize(tester, _phone);
      await _openStories(tester);
      expect(tester.takeException(), isNull);
      _expectReaderControlsInside(tester);
    });

    testWidgets('fits a desktop window', (tester) async {
      _setSize(tester, _desktop);
      await _openStories(tester);
      expect(tester.takeException(), isNull);
      _expectReaderControlsInside(tester);
    });
  });

  group('Driving test page top bar', () {
    testWidgets('title stays clear of the icons on a 375 px phone', (
      tester,
    ) async {
      _setSize(tester, _phone);
      await _openDrivingTest(tester);
      expect(tester.takeException(), isNull);
      _expectTitleClearOfIcons(tester);
    });

    testWidgets('title stays clear of the icons and the back arrow on a '
        '375 px phone', (tester) async {
      _setSize(tester, _phone);
      await _pushDrivingTest(tester);
      expect(tester.takeException(), isNull);
      _expectTitleClearOfIcons(tester);
      final title = tester.getRect(find.text('US Life Milestones'));
      final back = tester.getRect(find.byType(BackButton));
      expect(title.left, greaterThanOrEqualTo(back.right));
    });

    testWidgets('title stays clear of the icons on a desktop window', (
      tester,
    ) async {
      _setSize(tester, _desktop);
      await _openDrivingTest(tester);
      expect(tester.takeException(), isNull);
      _expectTitleClearOfIcons(tester);
    });
  });
}
