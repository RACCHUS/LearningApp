/// A checked date in content (a checklist item or a directory entry): the
/// FAFSA deadline, Bright Futures' FFAA deadline. Offered for *Remind me* and
/// *Add to calendar* while `learning.date_tools` is on (next steps plan §16).
class ContentDate {
  const ContentDate({required this.title, required this.date});

  final String title;
  final DateTime date;

  /// Up to three well-formed dates; anything else is left out.
  static List<ContentDate> listFrom(Object? raw) {
    if (raw is! List) return const [];
    final out = <ContentDate>[];
    for (final d in raw) {
      if (d is! Map || d['title'] is! String || d['date'] is! String) continue;
      final text = d['date'] as String;
      if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text)) continue;
      final day = DateTime.tryParse(text);
      if (day == null) continue;
      final title = (d['title'] as String).trim();
      if (title.length < 3) continue;
      out.add(ContentDate(title: title, date: DateTime(day.year, day.month, day.day)));
      if (out.length == 3) break;
    }
    return out;
  }

  /// Still to come (today counts).
  bool isAhead(DateTime now) => !date.isBefore(DateTime(now.year, now.month, now.day));
}
