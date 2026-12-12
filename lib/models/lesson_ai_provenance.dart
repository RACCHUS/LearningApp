import 'package:intl/intl.dart';

/// Model ids as `public.lesson_ai_provenance` accepts them.
final RegExp aiModelIdPattern = RegExp(
  r'^[A-Za-z0-9][A-Za-z0-9._:/@-]{0,119}$',
);
final RegExp _uuidPattern = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

/// Plain name of the model that wrote something, for example
/// "Claude Haiku 5.5" or "Gemini 2.5 Flash". [provider] is `claude` or
/// `anthropic`, or `gemini`. Falls back to "Claude" or "Gemini" when the
/// model id names no version, and to null for an unknown provider.
String? aiModelDisplayName(String? provider, String? model) {
  switch (provider) {
    case 'claude':
    case 'anthropic':
      final m = RegExp(
        r'^claude-([a-z]+)-(\d+)(?:-(\d+))?$',
      ).firstMatch(model ?? '');
      if (m == null) return 'Claude';
      final version = m[3] == null ? m[2]! : '${m[2]}.${m[3]}';
      return 'Claude ${_capitalise(m[1]!)} $version';
    case 'gemini':
      // gemini-2.5-flash, gemini-2.5-flash-lite, gemini-2.5-pro-preview-06-05
      final m = RegExp(
        r'^gemini-(\d+(?:\.\d+)?)((?:-[a-z]+)+)',
      ).firstMatch(model ?? '');
      if (m == null) return 'Gemini';
      final words = m[2]!
          .split('-')
          .where((w) => w.isNotEmpty && w != 'preview' && w != 'exp')
          .map(_capitalise)
          .join(' ');
      return words.isEmpty ? 'Gemini ${m[1]}' : 'Gemini ${m[1]} $words';
    default:
      return null;
  }
}

String _capitalise(String w) =>
    w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}';

/// Who wrote one reply that filled slots of a generated lesson: free AI,
/// identified by the server's receipt id, or the learner's own key, with
/// the model the app used. Content builder plan P1c.
class AiReplySource {
  const AiReplySource.freeAi(String this.receiptId) : ownKeyModel = null;
  const AiReplySource.ownKey(String this.ownKeyModel) : receiptId = null;

  /// The server's receipt for a free-AI reply (`generation_id`).
  final String? receiptId;

  /// The model the learner's own key was used with, as the app knows it.
  final String? ownKeyModel;

  Map<String, String> toJson() => receiptId != null
      ? {'receipt': receiptId!}
      : {'own_key_model': ownKeyModel!};

  /// A saved source, or null when it is damaged.
  static AiReplySource? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final receipt = raw['receipt'];
    if (receipt is String && _uuidPattern.hasMatch(receipt)) {
      return AiReplySource.freeAi(receipt);
    }
    final model = raw['own_key_model'];
    if (model is String && aiModelIdPattern.hasMatch(model)) {
      return AiReplySource.ownKey(model);
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is AiReplySource &&
      other.receiptId == receiptId &&
      other.ownKeyModel == ownKeyModel;

  @override
  int get hashCode => Object.hash(receiptId, ownKeyModel);
}

/// The replies that filled a lesson, sent when it is saved.
class LessonAiSources {
  const LessonAiSources({
    this.receiptIds = const [],
    this.ownKeyModels = const [],
  });

  static const none = LessonAiSources();

  factory LessonAiSources.from(Iterable<AiReplySource> sources) {
    final receipts = <String>{};
    final models = <String>{};
    for (final s in sources) {
      if (s.receiptId case final id?) receipts.add(id);
      if (s.ownKeyModel case final m?) models.add(m);
    }
    return LessonAiSources(
      receiptIds: receipts.toList()..sort(),
      ownKeyModels: models.toList()..sort(),
    );
  }

  final List<String> receiptIds;
  final List<String> ownKeyModels;

  bool get isEmpty => receiptIds.isEmpty && ownKeyModels.isEmpty;
}

/// One recorded source of a saved lesson, read from
/// `public.lesson_ai_provenance` (the owner's rows only).
class LessonAiProvenance {
  const LessonAiProvenance({
    required this.provider,
    required this.model,
    required this.generatedAt,
    this.promptVersion,
  });

  /// `gemini` or `anthropic` (from a server receipt), or `own_key`.
  final String provider;
  final String model;
  final String? promptVersion;
  final DateTime generatedAt;

  bool get ownKey => provider == 'own_key';

  static LessonAiProvenance? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final provider = raw['provider'];
    final model = raw['model'];
    final at = raw['generated_at'];
    final when = at is String ? DateTime.tryParse(at) : null;
    if (provider is! String || model is! String || when == null) return null;
    final version = raw['prompt_version'];
    return LessonAiProvenance(
      provider: provider,
      model: model,
      generatedAt: when,
      promptVersion: version is String && version.isNotEmpty ? version : null,
    );
  }

  /// "Claude Haiku 5.5", "Gemini 2.5 Flash", or for the learner's own key
  /// "your own key: gpt-4o-mini".
  String get displayName => ownKey
      ? 'your own key: $model'
      : aiModelDisplayName(provider, model) ?? model;
}

/// The one line shown on a saved AI-generated lesson, in plain words.
///
/// [recorded] is null when the details could not be read (signed out, not
/// the owner, still loading, or the read failed): the line then says only
/// what the lesson's tag already says. An empty list means the lesson was
/// saved before provenance was recorded, or without it.
String lessonAiProvenanceLine(List<LessonAiProvenance>? recorded) {
  const unchecked = 'Not checked by a person.';
  if (recorded == null) return 'Made with AI. $unchecked';
  if (recorded.isEmpty) {
    return 'Made with AI (details not recorded). $unchecked';
  }

  final names = <String>[];
  for (final r in recorded) {
    final name = r.displayName;
    if (!names.contains(name)) names.add(name);
  }
  final who = switch (names.length) {
    1 => names.single,
    2 => '${names[0]} and ${names[1]}',
    _ => '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}',
  };

  final days = recorded.map((r) => r.generatedAt.toLocal()).toList()..sort();
  final format = DateFormat('d MMM y');
  final first = format.format(days.first);
  final last = format.format(days.last);
  final when = first == last ? 'on $first' : 'between $first and $last';

  final versions = <String>{
    for (final r in recorded)
      if (r.promptVersion case final v?) v,
  };
  final pack = versions.isEmpty
      ? ''
      : ' Prompt version ${(versions.toList()..sort()).join(', ')}.';
  return 'Written by AI ($who) $when.$pack $unchecked';
}
