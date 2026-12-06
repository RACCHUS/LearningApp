import 'package:supabase_flutter/supabase_flutter.dart';

/// How many registered accounts there are, may opt in, and have.
class AnalyticsEligibilitySummary {
  const AnalyticsEligibilitySummary({
    required this.registered,
    required this.eligible,
    required this.optedIn,
  });

  factory AnalyticsEligibilitySummary.fromJson(Object? json) {
    if (json is! Map ||
        json['registered'] is! num ||
        json['eligible'] is! num ||
        json['opted_in'] is! num) {
      throw const FormatException('Unrecognized eligibility summary');
    }
    return AnalyticsEligibilitySummary(
      registered: (json['registered'] as num).toInt(),
      eligible: (json['eligible'] as num).toInt(),
      optedIn: (json['opted_in'] as num).toInt(),
    );
  }

  final int registered;
  final int eligible;
  final int optedIn;
}

/// What happened to the account the administrator named.
enum EligibilityOutcome { allowed, removed, unchanged, notFound }

/// Marks a confirmed adult as able to opt in to product analytics, or takes it
/// back. Administrators only: the server checks on every call
/// (`set_product_analytics_eligibility`, migration 20261213060000).
class AnalyticsEligibilityService {
  AnalyticsEligibilityService({SupabaseClient? client}) : _supplied = client;

  final SupabaseClient? _supplied;
  SupabaseClient get _client => _supplied ?? Supabase.instance.client;

  Future<AnalyticsEligibilitySummary> summary() async =>
      AnalyticsEligibilitySummary.fromJson(
        await _client.rpc('get_product_analytics_eligibility_summary'),
      );

  /// Allowing someone needs [confirmedAdult]; the server refuses without it.
  Future<EligibilityOutcome> set({
    required String email,
    required bool eligible,
    bool confirmedAdult = false,
  }) async {
    final result = await _client.rpc(
      'set_product_analytics_eligibility',
      params: {
        'p_email': email.trim(),
        'p_eligible': eligible,
        'p_confirmed_adult': confirmedAdult,
      },
    );
    if (result is! Map) {
      throw const FormatException('Unrecognized eligibility result');
    }
    if (result['status'] == 'not_found') return EligibilityOutcome.notFound;
    if (result['changed'] != true) return EligibilityOutcome.unchanged;
    return eligible ? EligibilityOutcome.allowed : EligibilityOutcome.removed;
  }
}
