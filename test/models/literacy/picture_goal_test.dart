import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/literacy/picture_goal.dart';
import 'package:learning_pwa/models/pre_reader_profile.dart';
import 'package:learning_pwa/providers/goal_finder/goal_finder_provider.dart';
import 'package:learning_pwa/providers/picture_goal_provider.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// "What do you want to do?" inside the pictures path (figure-it-out plan
/// §13.2, FIO-5).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the goal pictures', () {
    test('at most three a page, the plan\'s page 1 first, ids unique', () {
      for (final page in pictureGoalPages) {
        expect(page.length, inInclusiveRange(1, 3));
      }
      expect(pictureGoalPages.first.map((g) => g.id), [
        'drive',
        'money',
        'health',
      ]);
      final ids = allPictureGoals.map((g) => g.id).toList();
      expect(ids.toSet().length, ids.length);
      expect(ids, hasLength(8));
    });

    test('every goal leads somewhere in the app, never outside', () {
      const sections = {'stories', 'my-name'};
      for (final g in allPictureGoals) {
        if (g.route != null) {
          expect(
            g.route,
            matches(RegExp(r'^/(milestones|domains)\?category=[a-z]+$')),
            reason: g.id,
          );
        } else {
          expect(sections, contains(g.hubTile), reason: g.id);
        }
      }
    });

    test('pictureGoalById finds a goal, and nothing for an old id', () {
      expect(pictureGoalById('money')?.label, 'Money');
      expect(pictureGoalById('gone'), isNull);
      expect(pictureGoalById(null), isNull);
    });
  });

  group('the spoken lines', () {
    test('the question, as the plan says it', () {
      expect(
        PictureGoalWords.question,
        'What do you want to do? Tap a picture.',
      );
    });

    test('a goal that needs reading: the basics first, tap the book', () {
      final drive = pictureGoalById('drive')!;
      expect(drive.worksWithoutReading, isFalse);
      expect(
        PictureGoalWords.basicsFirst(drive),
        'First letters and sounds, then driving. To start, tap the book.',
      );
      expect(
        PictureGoalWords.startScreen(drive),
        'First letters and sounds, then driving. '
        'To carry on, tap the big picture.',
      );
    });

    test('a goal that works without reading says so and comes first', () {
      final money = pictureGoalById('money')!;
      expect(money.worksWithoutReading, isTrue);
      expect(
        PictureGoalWords.basicsFirst(money),
        'You can start money now, with pictures and numbers. Letters and '
        'sounds can come next. To start, tap the money.',
      );
      expect(
        PictureGoalWords.startScreen(money),
        'First money, then letters and sounds. '
        'To carry on, tap the big picture.',
      );
    });

    test('the action is last, and nothing names the problem', () {
      final lines = [
        PictureGoalWords.question,
        PictureGoalWords.tileSpoken,
        PictureGoalWords.basicsSpoken,
        for (final g in allPictureGoals) ...[
          g.spokenName,
          PictureGoalWords.basicsFirst(g),
          PictureGoalWords.startScreen(g),
        ],
      ];
      for (final line in lines) {
        final lower = line.toLowerCase();
        for (final banned in [
          "can't read",
          'cannot read',
          'can you read',
          'illiterate',
          'beginner',
          'reading level',
        ]) {
          expect(lower, isNot(contains(banned)), reason: line);
        }
      }
      for (final g in allPictureGoals) {
        expect(PictureGoalWords.basicsFirst(g), contains('To start, tap'));
        expect(PictureGoalWords.basicsFirst(g), endsWith('.'));
      }
    });
  });

  group('kept on this device, behind the switch', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    ProviderContainer container({
      bool on = true,
      PreReaderTrack track = PreReaderTrack.adult,
    }) {
      final c = ProviderContainer(
        overrides: [
          goalFinderEnabledProvider.overrideWithValue(on),
          preReaderProvider.overrideWith(
            (ref) => PreReaderNotifier(
              initialProfile: PreReaderProfile(enabled: true, track: track),
            ),
          ),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('a chosen goal is kept, and read back on the next visit', () async {
      final c = container();
      await c
          .read(pictureGoalStoreProvider.notifier)
          .choose(pictureGoalById('cook')!);
      expect(c.read(activePictureGoalProvider)?.id, 'cook');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(PictureGoalNotifier.key), 'cook');

      final next = container();
      next.read(pictureGoalStoreProvider);
      await Future<void>.delayed(Duration.zero);
      expect(next.read(activePictureGoalProvider)?.id, 'cook');

      await next.read(pictureGoalStoreProvider.notifier).clear();
      expect(next.read(activePictureGoalProvider), isNull);
      expect(prefs.getString(PictureGoalNotifier.key), isNull);
    });

    test('switch off: not offered and no goal shows', () async {
      SharedPreferences.setMockInitialValues({
        PictureGoalNotifier.key: 'drive',
      });
      final c = container(on: false);
      c.read(pictureGoalStoreProvider);
      await Future<void>.delayed(Duration.zero);
      expect(c.read(pictureGoalsOfferedProvider), isFalse);
      expect(c.read(activePictureGoalProvider), isNull);
    });

    test('a child is learning: the question is skipped', () async {
      SharedPreferences.setMockInitialValues({
        PictureGoalNotifier.key: 'drive',
      });
      final c = container(track: PreReaderTrack.youth);
      c.read(pictureGoalStoreProvider);
      await Future<void>.delayed(Duration.zero);
      expect(c.read(pictureGoalsOfferedProvider), isFalse);
      expect(c.read(activePictureGoalProvider), isNull);
    });
  });
}
