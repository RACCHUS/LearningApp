import 'package:learning_pwa/services/analytics/product_analytics_reports.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The server is the sole source for administrative product-event totals.
/// Raw event records are not exposed to the client or admin UI.
class ProductAnalyticsOverview {
  final String status;
  final int days;
  final DateTime asOf;
  final String coverage;
  final int? activeUsers;
  final int? eventCount;
  final int? sessionStarts;
  final int? resourceOpens;
  final int? externalClicks;

  const ProductAnalyticsOverview({
    required this.status,
    required this.days,
    required this.asOf,
    required this.coverage,
    required this.activeUsers,
    required this.eventCount,
    required this.sessionStarts,
    required this.resourceOpens,
    required this.externalClicks,
  });

  factory ProductAnalyticsOverview.fromJson(Map<String, dynamic> json) {
    final status = json['status'] as String?;
    if (status != 'not_measured' &&
        status != 'small_cohort_suppressed' &&
        status != 'measured') {
      throw FormatException('Unknown product analytics measurement status');
    }
    final days = json['window_days'];
    final asOf = DateTime.tryParse(json['as_of']?.toString() ?? '');
    if (days is! int || asOf == null) {
      throw FormatException('Missing analytics freshness or window');
    }
    int? count(String key) {
      final value = json[key];
      if (value == null) return null;
      if (value is int && value >= 0) return value;
      throw FormatException('Invalid aggregate count');
    }

    final data = ProductAnalyticsOverview(
      status: status!,
      days: days,
      asOf: asOf.toUtc(),
      coverage: json['coverage'] as String? ?? 'unknown',
      activeUsers: count('unique_active_users'),
      eventCount: count('event_count'),
      sessionStarts: count('session_starts'),
      resourceOpens: count('resource_opens'),
      externalClicks: count('external_clicks'),
    );
    if (status != 'measured' &&
        (data.activeUsers != null ||
            data.eventCount != null ||
            data.sessionStarts != null ||
            data.resourceOpens != null ||
            data.externalClicks != null)) {
      throw FormatException(
        'Suppressed or missing data must not include counts',
      );
    }
    if (status == 'measured' &&
        (data.activeUsers == null || data.eventCount == null)) {
      throw FormatException('Measured analytics requires verified totals');
    }
    return data;
  }
}

/// One UTC day of the ANA-107 rollup. Counts are null when the server
/// withheld them (fewer than five users) or nothing was measured.
class ProductAnalyticsDay {
  final DateTime day;
  final String status;
  final bool isFinal;
  final int? activeUsers;
  final int? sessions;
  final int? events;
  final int? lateEvents;
  final int? clockAheadEvents;
  final int? learnersStudying;
  final int? lessonDaysCompleted;
  final int? activeStudyMinutes;

  const ProductAnalyticsDay({
    required this.day,
    required this.status,
    required this.isFinal,
    this.activeUsers,
    this.sessions,
    this.events,
    this.lateEvents,
    this.clockAheadEvents,
    this.learnersStudying,
    this.lessonDaysCompleted,
    this.activeStudyMinutes,
  });

  static const _statuses = {
    'not_measured',
    'small_cohort_suppressed',
    'measured',
  };

  factory ProductAnalyticsDay.fromJson(Map<String, dynamic> json) {
    final status = json['status'];
    final day = DateTime.tryParse('${json['day']}T00:00:00Z');
    final isFinal = json['final'];
    if (!_statuses.contains(status) || day == null || isFinal is! bool) {
      throw const FormatException('Invalid daily analytics row');
    }
    int? count(String key) {
      final value = json[key];
      if (value == null) return null;
      if (value is num && value >= 0 && value == value.roundToDouble()) {
        return value.toInt();
      }
      throw const FormatException('Invalid aggregate count');
    }

    final row = ProductAnalyticsDay(
      day: day,
      status: status as String,
      isFinal: isFinal,
      activeUsers: count('active_users'),
      sessions: count('sessions'),
      events: count('events'),
      lateEvents: count('late_events'),
      clockAheadEvents: count('clock_ahead_events'),
      learnersStudying: count('learners_studying'),
      lessonDaysCompleted: count('lesson_days_completed'),
      activeStudyMinutes: count('active_study_minutes'),
    );
    final anyCount = [
      row.activeUsers,
      row.sessions,
      row.events,
      row.lateEvents,
      row.clockAheadEvents,
      row.learnersStudying,
      row.lessonDaysCompleted,
      row.activeStudyMinutes,
    ].any((c) => c != null);
    if (status != 'measured' && anyCount) {
      throw const FormatException('Withheld days must not include counts');
    }
    if (status == 'measured' && !anyCount) {
      throw const FormatException('Measured day without totals');
    }
    return row;
  }
}

/// ANA-107 daily series with its freshness labels.
class ProductAnalyticsDaily {
  final DateTime asOf;
  final DateTime finalThrough;
  final List<ProductAnalyticsDay> days;

  const ProductAnalyticsDaily({
    required this.asOf,
    required this.finalThrough,
    required this.days,
  });

  factory ProductAnalyticsDaily.fromJson(Map<String, dynamic> json) {
    final asOf = DateTime.tryParse(json['as_of']?.toString() ?? '');
    final finalThrough = DateTime.tryParse(
      '${json['final_through']}T00:00:00Z',
    );
    final days = json['days'];
    if (asOf == null || finalThrough == null || days is! List) {
      throw const FormatException('Missing daily analytics freshness');
    }
    return ProductAnalyticsDaily(
      asOf: asOf.toUtc(),
      finalThrough: finalThrough,
      days: days
          .map(
            (d) => ProductAnalyticsDay.fromJson(
              Map<String, dynamic>.from(d as Map),
            ),
          )
          .toList(),
    );
  }
}

class ProductAnalyticsOverviewService {
  final SupabaseClient? _injectedClient;

  ProductAnalyticsOverviewService({SupabaseClient? supabase})
    : _injectedClient = supabase;

  SupabaseClient get _client => _injectedClient ?? Supabase.instance.client;

  Future<bool> isAdmin() async {
    if (_client.auth.currentUser == null) return false;
    try {
      return await _client.rpc('is_admin') == true;
    } catch (_) {
      return false;
    }
  }

  Future<ProductAnalyticsOverview> fetch({int days = 7}) async {
    if (days != 1 && days != 7 && days != 30) {
      throw ArgumentError.value(days, 'days', 'Only 1, 7 or 30 day windows');
    }
    // This RPC checks public.is_admin() on the server every call.
    final result = await _client.rpc(
      'get_product_analytics_overview',
      params: {'p_days': days},
    );
    if (result is! Map) {
      throw StateError('Admin analytics response is unavailable');
    }
    return ProductAnalyticsOverview.fromJson(Map<String, dynamic>.from(result));
  }

  /// ANA-107 daily series (UTC days). The server refreshes the late-arrival
  /// window on every call and withholds days with fewer than five users.
  Future<ProductAnalyticsDaily> fetchDaily({int days = 30}) async {
    if (days != 7 && days != 30 && days != 90) {
      throw ArgumentError.value(days, 'days', 'Only 7, 30 or 90 day windows');
    }
    final result = await _client.rpc(
      'get_product_analytics_daily',
      params: {'p_days': days},
    );
    if (result is! Map) {
      throw StateError('Daily analytics response is unavailable');
    }
    return ProductAnalyticsDaily.fromJson(Map<String, dynamic>.from(result));
  }

  Future<UsageReport> fetchUsage({int days = 7}) async =>
      UsageReport.fromJson(await _report('usage', days));

  Future<LearningReport> fetchLearning({int days = 7}) async =>
      LearningReport.fromJson(await _report('learning', days));

  Future<OperationsReport> fetchOperations({int days = 7}) async =>
      OperationsReport.fromJson(await _report('operations', days));

  Future<GapReport> fetchGaps({int days = 7}) async =>
      GapReport.fromJson(await _report('gaps', days));

  Future<FirstStepsReport> fetchFirstSteps({int days = 7}) async =>
      FirstStepsReport.fromJson(await _report('first_steps', days));

  /// ANA-108, ANA-204, MKT-104. Each RPC checks for an administrator on the
  /// server, every call.
  Future<Map<String, dynamic>> _report(String name, int days) async {
    final result = await _client.rpc(
      'get_product_analytics_$name',
      params: {'p_days': days},
    );
    if (result is! Map) {
      throw StateError('The analytics report is unavailable');
    }
    return Map<String, dynamic>.from(result);
  }
}
