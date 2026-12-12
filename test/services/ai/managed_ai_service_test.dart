import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/services/ai/managed_ai_service.dart';

void main() {
  test('server codes map to what the learner is told', () {
    expect(ManagedAiFailure.fromCode('paused'), ManagedAiFailure.paused);
    expect(ManagedAiFailure.fromCode('user_limit'), ManagedAiFailure.userLimit);
    expect(
      ManagedAiFailure.fromCode('rate_limited'),
      ManagedAiFailure.rateLimited,
    );
    expect(ManagedAiFailure.fromCode('blocked'), ManagedAiFailure.blocked);
    expect(ManagedAiFailure.fromCode('budget'), ManagedAiFailure.budget);
    for (final c in ['provider_busy', 'empty_reply', 'network']) {
      expect(ManagedAiFailure.fromCode(c), ManagedAiFailure.temporary);
    }
    for (final c in ['off', 'not_configured', 'misconfigured', null, 'x']) {
      expect(ManagedAiFailure.fromCode(c), ManagedAiFailure.unavailable);
    }
  });

  test('every message offers a way forward and states no numbers', () {
    for (final f in ManagedAiFailure.values) {
      expect(RegExp(r'\d').hasMatch(f.message), isFalse, reason: f.name);
    }
    expect(ManagedAiFailure.paused.message, contains('turned off'));
    expect(ManagedAiFailure.paused.message, contains('copy the prompt'));
  });

  test('the monthly allowance message says when it comes back', () {
    expect(ManagedAiFailure.budget.message, contains('next month'));
    expect(
      ManagedAiFailure.budget.describe(resumesOn: 'Jan 25, 2027'),
      contains('comes back on Jan 25, 2027'),
    );
    expect(
      ManagedAiFailure.budget.message,
      contains('Copy and paste with any AI chat still works'),
    );
  });

  test('replies name the AI that wrote them', () {
    expect(
      managedAiAuthorLabel('claude', 'claude-sonnet-5-5'),
      'Claude Sonnet 5.5 (Anthropic)',
    );
    expect(
      managedAiAuthorLabel('claude', 'claude-haiku-5-5'),
      'Claude Haiku 5.5 (Anthropic)',
    );
    expect(
      managedAiAuthorLabel('claude', 'claude-sonnet-5'),
      'Claude Sonnet 5 (Anthropic)',
    );
    expect(managedAiAuthorLabel('claude', null), 'Claude (Anthropic)');
    expect(managedAiAuthorLabel('gemini', 'gemini-flash'), 'Gemini (Google)');
    expect(
      managedAiAuthorLabel('gemini', 'gemini-2.5-flash'),
      'Gemini 2.5 Flash (Google)',
    );
    expect(managedAiAuthorLabel(null, null), isNull);
  });

  test('status is off unless the server says enabled', () {
    expect(ManagedAiStatus.fromJson(null).enabled, isFalse);
    expect(ManagedAiStatus.fromJson({'enabled': false}).enabled, isFalse);
    final s = ManagedAiStatus.fromJson({
      'enabled': true,
      'paused': false,
      'remaining_today': 7,
      'daily_limit': 10,
    });
    expect(s.enabled, isTrue);
    expect(s.remainingToday, 7);
    expect(s.dailyLimit, 10);
    expect(s.claude, isFalse);
    expect(
      ManagedAiStatus.fromJson({'enabled': true, 'claude': true}).claude,
      isTrue,
    );
  });
}
