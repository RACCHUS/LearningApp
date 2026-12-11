import '../reminders/content_date.dart';

/// A section of the pathway directory (`get_pathway_directory`, migration
/// 20261213320000): short, checked facts with official links.
class PathwayEntry {
  const PathwayEntry({
    required this.id,
    required this.title,
    required this.text,
    this.linkTitle,
    this.linkUrl,
    this.fallback,
    this.dates = const [],
  });

  final String id;
  final String title;
  final String text;
  final String? linkTitle;
  final String? linkUrl;

  /// What to do when the link doesn't open ("search for ... on ..."), or null.
  final String? fallback;

  /// Checked dates offered for Remind me and Add to calendar (may be empty).
  final List<ContentDate> dates;

  static PathwayEntry? fromJson(Object? json) {
    if (json is! Map || json['id'] is! String || json['title'] is! String || json['text'] is! String) {
      return null;
    }
    final link = json['link'];
    String? url;
    String? title;
    if (link is Map && link['url'] is String) {
      final uri = Uri.tryParse(link['url'] as String);
      if (uri != null && uri.scheme == 'https' && uri.host.isNotEmpty) {
        url = link['url'] as String;
        title = link['title'] is String ? link['title'] as String : null;
      }
    }
    return PathwayEntry(
      id: json['id'] as String,
      title: json['title'] as String,
      text: json['text'] as String,
      linkTitle: title,
      linkUrl: url,
      fallback: json['fallback'] is String && (json['fallback'] as String).trim().isNotEmpty
          ? (json['fallback'] as String).trim()
          : null,
      dates: ContentDate.listFrom(json['dates']),
    );
  }
}

class PathwaySection {
  const PathwaySection({
    required this.id,
    required this.key,
    required this.topic,
    required this.region,
    required this.title,
    required this.summary,
    required this.entries,
  });

  final String id;
  final String key;
  final String topic;

  /// 'US' or a state code.
  final String region;
  final String title;
  final String summary;
  final List<PathwayEntry> entries;

  /// The FTC scam rules: always shown with the aid, set apart.
  bool get isScamRules => key == 'aid-scam-rules';

  static PathwaySection? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final key = json['key'];
    final title = json['title'];
    if (id is! String || key is! String || title is! String) return null;
    final entries = [
      for (final e in (json['entries'] as List? ?? const []))
        if (PathwayEntry.fromJson(e) case final entry?) entry,
    ];
    if (entries.isEmpty) return null;
    return PathwaySection(
      id: id,
      key: key,
      topic: '${json['topic'] ?? ''}',
      region: '${json['region'] ?? 'US'}',
      title: title,
      summary: '${json['summary'] ?? ''}',
      entries: entries,
    );
  }

  static List<PathwaySection> listFromJson(Object? json) => [
        for (final s in (json is List ? json : const []))
          if (PathwaySection.fromJson(s) case final section?) section,
      ];
}
