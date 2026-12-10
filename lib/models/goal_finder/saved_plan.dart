import 'package:learning_pwa/models/goal_finder/interview.dart';
import 'package:learning_pwa/models/goal_finder/question_map.dart';

/// A plan the learner saved (figure-it-out plan §14): the answers, the plan
/// card as it was last shown, and which steps are done. Kept on this device
/// only; nothing here is sent anywhere.
class SavedPlan {
  const SavedPlan({
    required this.id,
    required this.name,
    required this.savedAt,
    required this.answers,
    this.searchWords,
    this.aim = '',
    this.steps = const [],
    this.done = const {},
  });

  final String id;

  /// The learner's name for it; starts as the plan's aim.
  final String name;
  final DateTime savedAt;

  /// The run, as `InterviewState.toJson`. Read back with [stateFor], which
  /// checks it still fits the question map.
  final Map<String, dynamic> answers;

  /// What the learner last searched for, for "Look for something close".
  final String? searchWords;

  /// What the plan card last showed, for the list of plans.
  final String aim;
  final List<String> steps;

  /// Labels of the steps the learner marked done. A step that the plan no
  /// longer shows drops out of the count.
  final Set<String> done;

  int get doneCount => steps.where(done.contains).length;

  InterviewState? stateFor(QuestionMap map) =>
      InterviewState.fromJson(answers, map);

  SavedPlan copyWith({
    String? name,
    DateTime? savedAt,
    Map<String, dynamic>? answers,
    String? searchWords,
    String? aim,
    List<String>? steps,
    Set<String>? done,
  }) => SavedPlan(
    id: id,
    name: name ?? this.name,
    savedAt: savedAt ?? this.savedAt,
    answers: answers ?? this.answers,
    searchWords: searchWords ?? this.searchWords,
    aim: aim ?? this.aim,
    steps: steps ?? this.steps,
    done: done ?? this.done,
  );

  /// The same plan under the id the store gave it.
  SavedPlan withId(String newId) => SavedPlan(
    id: newId,
    name: name,
    savedAt: savedAt,
    answers: answers,
    searchWords: searchWords,
    aim: aim,
    steps: steps,
    done: done,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'saved_at': savedAt.toUtc().toIso8601String(),
    'answers': answers,
    if (searchWords != null) 'search': searchWords,
    'aim': aim,
    'steps': steps,
    'done': done.toList(),
  };

  /// Null for anything that isn't a stored plan.
  static SavedPlan? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final json = Map<String, dynamic>.from(raw);
    final id = json['id'];
    final answers = json['answers'];
    if (id is! String || id.isEmpty || answers is! Map) return null;
    List<String> texts(Object? v) => [
      for (final t in v is List ? v : const [])
        if (t is String) t,
    ];
    return SavedPlan(
      id: id,
      name: json['name'] is String ? json['name'] as String : '',
      savedAt:
          DateTime.tryParse(json['saved_at'] as String? ?? '')?.toLocal() ??
          DateTime.fromMillisecondsSinceEpoch(0),
      answers: Map<String, dynamic>.from(answers),
      searchWords: json['search'] is String ? json['search'] as String : null,
      aim: json['aim'] is String ? json['aim'] as String : '',
      steps: texts(json['steps']),
      done: texts(json['done']).toSet(),
    );
  }
}
