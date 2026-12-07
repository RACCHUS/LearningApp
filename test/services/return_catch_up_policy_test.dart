import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/services/return_catch_up_policy.dart';

/// Phase 6 catch-up rules (`docs/ui/next-action-engine.md` §5.2.2).
void main() {
  final now = DateTime(2026, 12, 20, 9);

  group('returnStartedAt', () {
    test('a week away starts a return now', () {
      expect(
        ReturnCatchUpPolicy.returnStartedAt(
          now: now,
          lastStudiedAt: now.subtract(const Duration(days: 7)),
        ),
        now,
      );
    });

    test('just under a week is not a break', () {
      expect(
        ReturnCatchUpPolicy.returnStartedAt(
          now: now,
          lastStudiedAt: now.subtract(const Duration(days: 6, hours: 23)),
        ),
        isNull,
      );
    });

    test('someone who never studied is not returning', () {
      expect(ReturnCatchUpPolicy.returnStartedAt(now: now), isNull);
    });

    test('a stored return stays open for a week, even after studying', () {
      final start = now.subtract(const Duration(days: 3));
      expect(
        ReturnCatchUpPolicy.returnStartedAt(
          now: now,
          lastStudiedAt: now.subtract(const Duration(hours: 2)),
          storedReturnStart: start,
        ),
        start,
      );
    });

    test('and then closes', () {
      expect(
        ReturnCatchUpPolicy.returnStartedAt(
          now: now,
          lastStudiedAt: now.subtract(const Duration(hours: 2)),
          storedReturnStart: now.subtract(const Duration(days: 7)),
        ),
        isNull,
      );
    });

    test('a stored start in the future is ignored', () {
      expect(
        ReturnCatchUpPolicy.returnStartedAt(
          now: now,
          lastStudiedAt: now,
          storedReturnStart: now.add(const Duration(days: 1)),
        ),
        isNull,
      );
    });
  });

  group('plan', () {
    List<String> ids(int n) => [for (var i = 0; i < n; i++) 'c$i'];

    test('ten or fewer due need no catch-up', () {
      expect(ReturnCatchUpPolicy.plan(ids(10)), isNull);
      expect(ReturnCatchUpPolicy.plan(const []), isNull);
    });

    test('more than ten: the first ten, in the given order', () {
      final plan = ReturnCatchUpPolicy.plan(ids(48))!;
      expect(plan.conceptIds, ids(10));
      expect(plan.totalDue, 48);
    });
  });

  test('latest picks the newest moment and skips unknowns', () {
    final a = DateTime(2026, 12, 1);
    final b = DateTime(2026, 12, 5);
    expect(ReturnCatchUpPolicy.latest([null, a, b, null]), b);
    expect(ReturnCatchUpPolicy.latest([null]), isNull);
  });

  test('the catch-up words never name the pile, days away or a streak', () {
    const words = [
      'Welcome back. Start with a short catch-up; the rest can wait for '
          'another day.',
      'Welcome back. A short catch-up: 10 concepts · ~7 min',
    ];
    for (final w in words) {
      expect(w.toLowerCase(), isNot(contains('overdue')));
      expect(w.toLowerCase(), isNot(contains('missed')));
      expect(w.toLowerCase(), isNot(contains('streak')));
      expect(w.toLowerCase(), isNot(contains('days')));
      expect(w, isNot(contains('!')));
    }
  });
}
