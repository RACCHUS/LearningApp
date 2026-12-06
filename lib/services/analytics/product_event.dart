import 'package:learning_pwa/services/analytics/analytics_notice.dart';

/// Product analytics dimensions are explicitly allowlisted and categorical.
 ///
 /// This contract carries **no user id**, raw search text, message content,
 /// video URL, assessment answers or payment state. The server must independently
 /// validate identity, consent, eligibility and event deduplication.
enum ProductEventKind {
  appSessionStarted,
  surfaceViewed,
  resourceSearchSubmitted,
  resourceOpened,
  externalResourceShown,
  externalResourceClicked,
  lessonEngaged,
  featureErrorObserved,
  simulationStarted,
  simulationEnded,
}

/// The kind of information each event is, as the notice names it. A new
/// event must pick one here; if none fits, the notice needs new words and a
/// new version (see analytics_notice.dart).
extension ProductEventKindNotice on ProductEventKind {
  AnalyticsDataKind get dataKind => switch (this) {
        ProductEventKind.appSessionStarted ||
        ProductEventKind.surfaceViewed ||
        ProductEventKind.resourceSearchSubmitted ||
        ProductEventKind.resourceOpened ||
        ProductEventKind.externalResourceShown ||
        ProductEventKind.externalResourceClicked ||
        ProductEventKind.lessonEngaged ||
        ProductEventKind.simulationStarted ||
        ProductEventKind.simulationEnded =>
          AnalyticsDataKind.use,
        ProductEventKind.featureErrorObserved => AnalyticsDataKind.failures,
      };
}

extension ProductEventKindWire on ProductEventKind {
  String get wireName => switch (this) {
        ProductEventKind.appSessionStarted => 'app_session_started',
        ProductEventKind.surfaceViewed => 'surface_viewed',
        ProductEventKind.resourceSearchSubmitted =>
          'resource_search_submitted',
        ProductEventKind.resourceOpened => 'resource_opened',
        ProductEventKind.externalResourceShown => 'external_resource_shown',
        ProductEventKind.externalResourceClicked =>
          'external_resource_clicked',
        ProductEventKind.lessonEngaged => 'lesson_engaged',
        ProductEventKind.featureErrorObserved => 'feature_error_observed',
        ProductEventKind.simulationStarted => 'simulation_started',
        ProductEventKind.simulationEnded => 'simulation_ended',
      };
}

class ProductEvent {
  static const int schemaVersion = 1;

  static const Set<String> _surfaces = {'learn', 'library', 'progress'};

  /// An official link of our own catalog, shown or opened.
  static const Map<String, Set<String>> _officialLink = {
    'resource_id': anyResourceId,
    'provider_category': {
      'issuer', 'regulator', 'preparation', 'exam_reference',
    },
  };

  static const Set<String> _simulations = {
    'networking-basics', 'atm-withdrawal', 'excel-budget-total-v1',
  };

  /// A value that is an id of something in the app, not one of a fixed list.
  static const Set<String> anyResourceId = {};

  /// Every key an event may carry, and every value that key may take.
  ///
  /// The server holds the same list (`analytics.product_event_value_allowed`).
  /// They must match: an event the server refuses stays queued and blocks the
  /// ones behind it. `product_event_contract_test.dart` compares the two.
  static const Map<ProductEventKind, Map<String, Set<String>>> allowedValues = {
    ProductEventKind.appSessionStarted: {'surface': _surfaces},
    ProductEventKind.surfaceViewed: {'surface': _surfaces},
    ProductEventKind.resourceSearchSubmitted: {
      'source_type': {'library', 'library_goal'},
      'result_band': {'none', 'few', 'many'},
    },
    ProductEventKind.resourceOpened: {
      'resource_id': anyResourceId,
      'resource_type': {'objective'},
      'source_tier': {'companion_gap'},
    },
    ProductEventKind.externalResourceShown: _officialLink,
    ProductEventKind.externalResourceClicked: _officialLink,
    ProductEventKind.lessonEngaged: {
      'resource_id': anyResourceId,
      'mode': {'open'},
    },
    ProductEventKind.featureErrorObserved: {
      'error_category': {
        'offline', 'timeout', 'denied', 'not_found', 'server', 'unknown',
      },
      'feature': {
        'library_search', 'library_catalog', 'goal', 'lesson', 'progress',
      },
    },
    ProductEventKind.simulationStarted: {'simulation_id': _simulations},
    ProductEventKind.simulationEnded: {
      'simulation_id': _simulations,
      'outcome': {'completed', 'left', 'failed'},
    },
  };

  /// Events the server refuses unless every key is present.
  static const Set<ProductEventKind> completeKinds = {
    ProductEventKind.resourceSearchSubmitted,
    ProductEventKind.externalResourceShown,
    ProductEventKind.externalResourceClicked,
    ProductEventKind.featureErrorObserved,
    ProductEventKind.simulationStarted,
    ProductEventKind.simulationEnded,
  };

  /// Resource IDs must be catalog identifiers, not URLs or titles.
  static final RegExp _valuePattern = RegExp(r'^[a-zA-Z0-9_.:-]{1,64}$');

  static bool _allowed(ProductEventKind kind, String key, String value) {
    final values = allowedValues[kind]![key];
    if (values == null || !_valuePattern.hasMatch(value)) return false;
    return values.isEmpty || values.contains(value);
  }
  static final RegExp _uuidPattern =
      RegExp(r'^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$');

  final String eventId;
  final String sessionId;
  final ProductEventKind kind;
  final DateTime occurredAt;
  final Map<String, String> dimensions;

  ProductEvent({
    required this.eventId,
    required this.sessionId,
    required this.kind,
    required DateTime occurredAt,
    Map<String, String> dimensions = const {},
  })  : occurredAt = occurredAt.toUtc(),
        dimensions = Map.unmodifiable(dimensions) {
    if (!_uuidPattern.hasMatch(eventId) ||
        !_uuidPattern.hasMatch(sessionId)) {
      throw ArgumentError('Event and session identifiers must be UUIDs');
    }
    if (dimensions.entries.any((e) => !_allowed(kind, e.key, e.value)) ||
        (completeKinds.contains(kind) &&
            dimensions.length != allowedValues[kind]!.length)) {
      throw ArgumentError('Unapproved or unbounded product event dimension');
    }
  }

  /// Restores a durable queue record using the same allowlist as live events.
  /// Unknown/changed schemas fail closed; no raw client JSON is transmitted.
  factory ProductEvent.fromJson(Map<String, dynamic> json) {
    const fields = {
      'event_id', 'session_id', 'event_name', 'schema_version',
      'occurred_at_client', 'properties',
    };
    if (json.length != fields.length ||
        json.keys.any((key) => !fields.contains(key)) ||
        json['schema_version'] != schemaVersion ||
        json['event_id'] is! String ||
        json['session_id'] is! String ||
        json['event_name'] is! String ||
        json['occurred_at_client'] is! String ||
        json['properties'] is! Map) {
      throw const FormatException('Invalid queued analytics event envelope');
    }
    final name = json['event_name'] as String;
    final options = ProductEventKind.values
        .where((kind) => kind.wireName == name);
    final time = DateTime.tryParse(json['occurred_at_client'] as String);
    if (options.length != 1 || time == null) {
      throw const FormatException('Invalid queued analytics event type or time');
    }
    final dimensions = <String, String>{};
    for (final entry in (json['properties'] as Map).entries) {
      if (entry.key is! String || entry.value is! String) {
        throw const FormatException('Invalid queued analytics dimensions');
      }
      dimensions[entry.key as String] = entry.value as String;
    }
    return ProductEvent(
      eventId: json['event_id'] as String,
      sessionId: json['session_id'] as String,
      kind: options.single,
      occurredAt: time,
      dimensions: dimensions,
    );
  }

  Map<String, dynamic> toJson() => {
        'event_id': eventId,
        'session_id': sessionId,
        'event_name': kind.wireName,
        'schema_version': schemaVersion,
        'occurred_at_client': occurredAt.toIso8601String(),
        'properties': dimensions,
      };
}
