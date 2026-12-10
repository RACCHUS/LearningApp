/// Learner-facing words for the date tools (`learning.date_tools`, next
/// steps plan §16). They need the owner's yes before the switch goes on.
class DateToolsTexts {
  static const remindMe = 'Remind me';
  static const addToCalendar = 'Add to calendar';
  static const reminderSaved = 'Saved. You can change it in Settings › Reminders.';
  static const reminderFailed = 'Could not save the reminder.';
  static const calendarDone = 'Calendar file saved. Open it to add the date to your calendar.';
  static const calendarFailed = 'Your browser did not save the calendar file.';
  static const checkOfficial = 'Check the date on the official site before you rely on it.';

  static const repeatLabel = 'Repeats';
  static const repeatNone = "Doesn't repeat";
  static String repeatEvery(int months) => switch (months) {
        12 => 'Every year',
        _ => 'Every ${months ~/ 12} years',
      };
  static String repeatsNote(int months) => 'Repeats ${repeatEvery(months).toLowerCase()}';

  static const renewTitle = 'Remind me to renew';
  static String renewPrefill(String what) {
    final t = 'Renew: $what';
    return t.length <= 80 ? t : '${t.substring(0, 79)}…';
  }

  static const calendarOnlyTitle = 'Add a date to your calendar';
  static const calendarOnlyNote =
      'Put a date you don\'t want to miss in your own calendar, with alerts on the days you pick. '
      'The calendar file is made on this device and saved where your downloads go; LearningApp keeps nothing.';
  static const calendarOnlyLogIn = 'Log in to get reminders from LearningApp too.';
  static const calendarOnlyAdd = 'Add a date';

  /// Text inside the calendar file.
  static const calendarDescription =
      'Added from LearningApp. Check the real date on the official site.';
}
