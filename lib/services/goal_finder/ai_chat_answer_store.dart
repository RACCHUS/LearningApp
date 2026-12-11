import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// A pasted AI-chat answer kept for one topic.
class KeptAiChatAnswer {
  const KeptAiChatAnswer({
    required this.topic,
    required this.text,
    required this.keptAt,
  });

  final String topic;
  final String text;
  final DateTime keptAt;
}

/// Ask an AI chat about this (figure-it-out plan §9, FIO-12), in this browser
/// only: one SharedPreferences key per owner (the account, or "guest") with
/// the learner's "I'm 18 or older" and the answers they pasted, by topic.
/// There is no server table and no sync. [keyPrefix] is listed in
/// `LocalAccountData`, so Delete my account removes it.
class AiChatAnswerStore {
  AiChatAnswerStore(this.owner, {SharedPreferences? prefs}) : _prefs = prefs;

  static const keyPrefix = 'goal_finder_ai_chat_v1.';

  /// Enough for a few topics; the oldest go first past it.
  static const maxAnswers = 10;

  final String owner;
  final SharedPreferences? _prefs;

  static String storageKey(String owner) => '$keyPrefix$owner';

  /// The same topic however it is spaced or capitalised.
  static String topicKey(String topic) =>
      topic.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  Future<SharedPreferences> _get() async =>
      _prefs ?? await SharedPreferences.getInstance();

  Future<Map<String, dynamic>> _read() async {
    try {
      final raw = (await _get()).getString(storageKey(owner));
      if (raw == null || raw.isEmpty) return {};
      final decoded = jsonDecode(raw);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : {};
    } catch (_) {
      return {};
    }
  }

  Future<void> _write(Map<String, dynamic> data) async {
    final prefs = await _get();
    final answers = data['answers'];
    if (data['adult'] != true && (answers is! Map || answers.isEmpty)) {
      await prefs.remove(storageKey(owner));
    } else {
      await prefs.setString(storageKey(owner), jsonEncode(data));
    }
  }

  Map<String, dynamic> _answers(Map<String, dynamic> data) {
    final a = data['answers'];
    return a is Map ? Map<String, dynamic>.from(a) : {};
  }

  /// The learner said they are 18 or older, on this device.
  Future<bool> adultConfirmed() async => (await _read())['adult'] == true;

  Future<void> confirmAdult() async {
    final data = await _read();
    data['adult'] = true;
    await _write(data);
  }

  /// The answer kept for [topic], if any.
  Future<KeptAiChatAnswer?> get(String topic) async {
    final entry = _answers(await _read())[topicKey(topic)];
    if (entry is! Map) return null;
    final text = entry['text'];
    if (text is! String || text.isEmpty) return null;
    return KeptAiChatAnswer(
      topic: entry['topic'] is String ? entry['topic'] as String : topic,
      text: text,
      keptAt:
          DateTime.tryParse(entry['kept_at'] as String? ?? '')?.toLocal() ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  /// Keeps [text] for [topic], replacing what was kept for it before.
  Future<void> keep(String topic, String text, {DateTime? now}) async {
    final data = await _read();
    final answers = _answers(data)
      ..[topicKey(topic)] = {
        'topic': topic.trim(),
        'text': text,
        'kept_at': (now ?? DateTime.now()).toUtc().toIso8601String(),
      };
    final newestFirst = answers.entries.toList()
      ..sort((a, b) => _at(b.value).compareTo(_at(a.value)));
    data['answers'] = {
      for (final e in newestFirst.take(maxAnswers)) e.key: e.value,
    };
    await _write(data);
  }

  Future<void> delete(String topic) async {
    final data = await _read();
    data['answers'] = _answers(data)..remove(topicKey(topic));
    await _write(data);
  }

  static String _at(Object? entry) => entry is Map && entry['kept_at'] is String
      ? entry['kept_at'] as String
      : '';
}
