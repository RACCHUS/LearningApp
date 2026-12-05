import 'dart:async';

import 'package:learning_pwa/services/analytics/product_analytics_privacy_service.dart';
import 'package:learning_pwa/services/analytics/product_event.dart';
import 'package:learning_pwa/services/analytics/product_event_outbox.dart';
import 'package:uuid/uuid.dart';

/// The one place the app records optional product analytics (basic level).
///
/// It records nothing unless all of these hold, checked in this order:
/// the `analytics.product_events` switch is on, a permanent (non-guest)
/// account is signed in, and the server says this account is eligible,
/// opted in and collection is released (the cached privacy status). Events
/// are the existing allowlisted kinds with categorical values only: never
/// answers, typed text, AI replies or lesson content. The durable outbox
/// re-checks consent before storing and before sending, and withdrawal
/// deletes server events (see the privacy screen).
class ProductTelemetry {
  ProductTelemetry({
    required FutureOr<bool> Function() enabled,
    required String? Function() currentUserId,
    required bool Function() isGuest,
    required Future<ProductAnalyticsPrivacyStatus> Function() fetchPrivacy,
    required ProductEventOutbox Function(
      Future<ProductAnalyticsPrivacyStatus> Function() privacy,
    )
    outbox,
    DateTime Function()? now,
    Duration privacyTtl = const Duration(minutes: 10),
    Duration flushDelay = const Duration(seconds: 5),
  }) : _enabled = enabled,
       _currentUserId = currentUserId,
       _isGuest = isGuest,
       _fetchPrivacy = fetchPrivacy,
       _now = now ?? DateTime.now,
       _privacyTtl = privacyTtl,
       _flushDelay = flushDelay {
    _outbox = outbox(_privacy);
  }

  /// Waits for the switches to load: the first events of a run happen before
  /// they have, and "not loaded yet" is not "off".
  final FutureOr<bool> Function() _enabled;
  final String? Function() _currentUserId;
  final bool Function() _isGuest;
  final Future<ProductAnalyticsPrivacyStatus> Function() _fetchPrivacy;
  final DateTime Function() _now;
  final Duration _privacyTtl;
  final Duration _flushDelay;
  late final ProductEventOutbox _outbox;

  /// One id per app run.
  final String sessionId = const Uuid().v4();

  ProductAnalyticsPrivacyStatus? _cached;
  String? _cachedFor;
  DateTime? _cachedAt;
  int _choices = 0;

  /// The question being asked now, so that events recorded together (a page of
  /// links) ask it once.
  Future<ProductAnalyticsPrivacyStatus>? _asking;
  (String?, int)? _askingFor;
  Timer? _flushTimer;
  bool _sessionStarted = false;

  /// Official links already recorded as shown to this account in this run.
  final _linksShown = <String>{};

  Future<ProductAnalyticsPrivacyStatus> _privacy() async {
    final user = _currentUserId();
    final fresh =
        _cached != null &&
        _cachedFor == user &&
        _cachedAt != null &&
        _now().difference(_cachedAt!) < _privacyTtl;
    if (fresh) return _cached!;
    final choices = _choices;
    if (_asking == null || _askingFor != (user, choices)) {
      _askingFor = (user, choices);
      _asking = _fetchPrivacy();
    }
    final asked = _asking!;
    final ProductAnalyticsPrivacyStatus status;
    try {
      status = await asked;
    } finally {
      if (identical(_asking, asked)) _asking = null;
    }
    // Asked before the learner changed their choice: do not keep the answer.
    if (choices != _choices) return _privacy();
    _cached = status;
    _cachedFor = user;
    _cachedAt = _now();
    return status;
  }

  /// The server's answer about this account, asked at most once in ten minutes.
  Future<ProductAnalyticsPrivacyStatus> privacyStatus() => _privacy();

  /// Forget the cached status. Call it whenever the learner may have changed
  /// their choice, so the next event asks the server again.
  void invalidate() {
    _choices++;
    _linksShown.clear();
    _cached = null;
    _cachedAt = null;
  }

  /// Whether this person is taking part in analytics now.
  Future<bool> mayCollect() => _mayCollect();

  Future<bool> _mayCollect() async {
    if (!await _enabled()) return false;
    final user = _currentUserId();
    if (user == null || user.isEmpty || _isGuest()) return false;
    try {
      return (await _privacy()).canCollect;
    } catch (_) {
      return false;
    }
  }

  /// Records one event if allowed. Never throws and never blocks the UI.
  Future<void> track(
    ProductEventKind kind, [
    Map<String, String> dimensions = const {},
  ]) async {
    await _record(kind, dimensions);
  }

  /// Whether the event was recorded.
  Future<bool> _record(
    ProductEventKind kind,
    Map<String, String> dimensions,
  ) async {
    final occurredAt = _now();
    try {
      final user = _currentUserId();
      final choices = _choices;
      if (!await _mayCollect()) return false;
      // Let the screen that was opened paint first. Reading and writing the
      // device's storage takes a while on a slow phone (ANA-402).
      await Future<void>.delayed(Duration.zero);
      // What happened before another account signed in, or before this one
      // changed its choice, is not theirs to record.
      if (_currentUserId() != user || _choices != choices) return false;
      await _outbox.enqueue(
        ProductEvent(
          eventId: const Uuid().v4(),
          sessionId: sessionId,
          kind: kind,
          occurredAt: occurredAt,
          dimensions: dimensions,
        ),
      );
      _scheduleFlush();
      return true;
    } catch (_) {
      // Telemetry must never affect learning.
      return false;
    }
  }

  /// `app_session_started`, once per app run. Someone who signs in or opts in
  /// after the app opened starts their session at the next call.
  Future<void> sessionStarted(String surface) async {
    if (_sessionStarted) return;
    _sessionStarted = true;
    _sessionStarted = await _record(ProductEventKind.appSessionStarted, {
      'surface': surface,
    });
  }

  /// `external_resource_shown`, once per link, account and app run.
  /// Opening a link calls this first, so an opened link was always shown.
  Future<void> officialLinkShown({
    required String catalogId,
    required String kind,
  }) async {
    final key = '${_currentUserId()} $kind $catalogId';
    if (!_linksShown.add(key)) return;
    final recorded = await _record(ProductEventKind.externalResourceShown, {
      'resource_id': catalogId,
      'provider_category': kind,
    });
    if (!recorded) _linksShown.remove(key);
  }

  /// `simulation_started`. Returns what records how it ended: `completed`,
  /// `left` or `failed`, once. An ending is recorded only when its start was,
  /// for the same account, so a guest's run never reaches a later account.
  void Function(String outcome) simulationStarted(String simulationId) {
    final user = _currentUserId();
    final started = _record(ProductEventKind.simulationStarted, {
      'simulation_id': simulationId,
    });
    var ended = false;
    return (outcome) async {
      if (ended) return;
      ended = true;
      if (!await started || _currentUserId() != user) return;
      await _record(ProductEventKind.simulationEnded, {
        'simulation_id': simulationId,
        'outcome': outcome,
      });
    };
  }

  void _scheduleFlush() {
    _flushTimer?.cancel();
    _flushTimer = Timer(_flushDelay, () async {
      try {
        await _outbox.flush();
      } catch (_) {}
    });
  }

  /// Sends anything queued on this device now (e.g. after sign-in).
  Future<void> flushNow() async {
    try {
      if (await _mayCollect()) await _outbox.flush();
    } catch (_) {}
  }

  void dispose() => _flushTimer?.cancel();
}
