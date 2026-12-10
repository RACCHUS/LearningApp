import 'package:supabase_flutter/supabase_flutter.dart';

/// A date the learner wants to be reminded of
/// (`public.learner_deadline_reminders`, `learning.deadline_reminders`).
/// The server computes when each reminder goes out: 9 a.m. in [timezone] on
/// each chosen day before [dueOn]. The notification never names the date.
class DeadlineReminder {
  const DeadlineReminder({
    required this.id,
    required this.title,
    required this.dueOn,
    required this.remindDays,
    required this.timezone,
    this.nextFireAt,
    this.repeatMonths,
  });

  final String id;
  final String title;
  final DateTime dueOn;

  /// Days before [dueOn], 0 = on the day, sorted.
  final List<int> remindDays;
  final String timezone;
  final DateTime? nextFireAt;

  /// Months between occurrences (12, 24, 36 or 48), or null for once.
  final int? repeatMonths;

  /// The choices offered, in days before the date.
  static const choices = [30, 14, 7, 3, 1, 0];

  /// With the date tools on (`learning.date_tools`): longer lead times too.
  static const choicesWithTools = [90, 60, 30, 14, 7, 3, 1, 0];
  static const maxDays = 6;
  static const repeatChoices = [12, 24, 36, 48];
  static const defaultDays = [7, 1];
  static const maxReminders = 20;

  factory DeadlineReminder.fromJson(Map<String, dynamic> json) => DeadlineReminder(
        id: json['id'] as String,
        title: json['title'] as String,
        dueOn: DateTime.parse(json['due_on'] as String),
        remindDays: [for (final d in (json['remind_days'] as List)) (d as num).toInt()]..sort(),
        timezone: json['timezone'] as String,
        nextFireAt: json['next_fire_at'] == null ? null : DateTime.parse(json['next_fire_at'] as String),
        repeatMonths: (json['repeat_months'] as num?)?.toInt(),
      );

  static String dayChoiceLabel(int days) => switch (days) {
        0 => 'On the day',
        1 => '1 day before',
        7 => '1 week before',
        14 => '2 weeks before',
        30 => '30 days before',
        60 => '2 months before',
        90 => '3 months before',
        _ => '$days days before',
      };

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  static String dateLabel(DateTime d) => '${_months[d.month - 1]} ${d.day}, ${d.year}';

  /// "Reminds you 1 week before and 1 day before".
  String get remindLabel {
    final parts = [for (final d in remindDays.reversed) dayChoiceLabel(d).toLowerCase()];
    if (parts.length == 1) return 'Reminds you ${parts.first}';
    return 'Reminds you ${parts.sublist(0, parts.length - 1).join(', ')} and ${parts.last}';
  }

  /// True once every reminder for this date has gone out.
  bool get finished => nextFireAt == null;

  /// "Repeats every 2 years", or null for a date that happens once.
  String? get repeatLabel => switch (repeatMonths) {
        null => null,
        12 => 'Repeats every year',
        final m => 'Repeats every ${m ~/ 12} years',
      };
}

/// The learner's dates, through owner-only reads and gated RPCs.
class DeadlineReminderService {
  DeadlineReminderService({SupabaseClient? client}) : _injected = client;

  final SupabaseClient? _injected;
  SupabaseClient get _client => _injected ?? Supabase.instance.client;

  Future<List<DeadlineReminder>> list() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return const [];
    final rows = await _client
        .from('learner_deadline_reminders')
        .select('id, title, due_on, remind_days, timezone, next_fire_at, repeat_months')
        .eq('user_id', uid)
        .order('due_on', ascending: true);
    return [for (final row in rows as List) DeadlineReminder.fromJson(Map<String, dynamic>.from(row as Map))];
  }

  Future<DeadlineReminder> save({
    String? id,
    required String title,
    required DateTime dueOn,
    required List<int> remindDays,
    required String timezone,
    int? repeatMonths,
  }) async {
    final row = await _client.rpc('save_deadline_reminder', params: {
      'p_title': title.trim(),
      'p_due_on': '${dueOn.year.toString().padLeft(4, '0')}-${dueOn.month.toString().padLeft(2, '0')}-${dueOn.day.toString().padLeft(2, '0')}',
      'p_remind_days': remindDays,
      'p_timezone': timezone,
      'p_id': id,
      // Only sent when set, so the call matches the server before and after 20261213420000.
      if (repeatMonths != null) 'p_repeat_months': repeatMonths,
    });
    return DeadlineReminder.fromJson(Map<String, dynamic>.from(row as Map));
  }

  Future<void> delete(String id) => _client.rpc('delete_deadline_reminder', params: {'p_id': id});
}
