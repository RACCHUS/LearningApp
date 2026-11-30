import 'package:supabase_flutter/supabase_flutter.dart';

/// The learner has no browser registered for study reminders, so a reminder
/// could not reach them. They turn reminders on in Settings first.
class NoReminderDeviceException implements Exception {
  const NoReminderDeviceException();
}

/// A one-off reminder for when the planned time for a part of an outside
/// resource is up (companion plan v1.0 §5.2). It is sent through the same
/// study-reminder sender as the daily reminders, so it arrives even if
/// LearningApp is closed. The server stores only the time it is due: nothing
/// about what the learner studies.
abstract class CompanionReminderApi {
  /// When the pending reminder is due, or null when there is none.
  Future<DateTime?> pending();

  /// Sets (or replaces) the reminder, [minutes] from now. Returns when it is
  /// due. Throws [NoReminderDeviceException] if no browser is registered.
  Future<DateTime> set(int minutes);

  Future<void> cancel();
}

class SupabaseCompanionReminderApi implements CompanionReminderApi {
  SupabaseCompanionReminderApi([SupabaseClient? client]) : _injected = client;
  final SupabaseClient? _injected;
  SupabaseClient get _client => _injected ?? Supabase.instance.client;

  @override
  Future<DateTime?> pending() async {
    final rows = await _client.from('companion_study_reminders').select('due_at').limit(1);
    if ((rows as List).isEmpty) return null;
    final due = DateTime.tryParse('${(rows.first as Map)['due_at']}');
    // A reminder that is already past has been, or is about to be, sent.
    return due != null && due.isAfter(DateTime.now()) ? due : null;
  }

  @override
  Future<DateTime> set(int minutes) async {
    try {
      final res = await _client.rpc('set_companion_study_reminder', params: {'p_minutes': minutes});
      return DateTime.parse('$res');
    } on PostgrestException catch (e) {
      if (e.message.contains('no_push_subscription')) throw const NoReminderDeviceException();
      rethrow;
    }
  }

  @override
  Future<void> cancel() => _client.rpc('cancel_companion_study_reminder');
}
