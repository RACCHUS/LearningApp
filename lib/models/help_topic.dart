enum HelpCategory {
  gettingStarted,
  studying,
  practiceAndExams,
  progress,
  goalsAndMotivation,
  creatingContent,
  accountAndSettings,
}

extension HelpCategoryLabel on HelpCategory {
  String get label => switch (this) {
        HelpCategory.gettingStarted => 'Getting started',
        HelpCategory.studying => 'Studying',
        HelpCategory.practiceAndExams => 'Practice & exams',
        HelpCategory.progress => 'Progress',
        HelpCategory.goalsAndMotivation => 'Goals & motivation',
        HelpCategory.creatingContent => 'Creating content',
        HelpCategory.accountAndSettings => 'Account & settings',
      };
}

class HelpTopic {
  final String id;
  final HelpCategory category;
  final String title;
  final String summary;
  final String body;
  final List<String> keywords;
  final String? actionLabel;
  final String? actionRoute;

  /// A site feature switch this topic is about. While it is off the topic is
  /// left out of Help, so Help never points at something hidden.
  final String? featureKey;

  const HelpTopic({
    required this.id,
    required this.category,
    required this.title,
    required this.summary,
    required this.body,
    this.keywords = const [],
    this.actionLabel,
    this.actionRoute,
    this.featureKey,
  });

  String get searchableText => [
        title,
        summary,
        body,
        ...keywords,
      ].join(' ');
}
