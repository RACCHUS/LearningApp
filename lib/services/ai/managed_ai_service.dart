import 'package:learning_pwa/models/lesson_ai_provenance.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Why a free-AI request did not produce a reply. Codes come from the
/// `managed-ai-generate` Edge Function and `public.ai_managed_admit`.
enum ManagedAiFailure {
  /// The shared free allowance (or Gemini's free daily quota) is used up;
  /// free AI is off for everyone until it resets.
  paused,

  /// This learner used their free requests for today.
  userLimit,

  /// Claude has used this credit cycle's spend allowance (or Anthropic's
  /// credit ran out) and no other provider could answer.
  budget,

  /// Asked too fast; a short wait fixes it.
  rateLimited,

  /// Switched off, signed out, or not set up by the owner.
  unavailable,

  /// The provider declined to write this.
  blocked,

  /// Provider busy, empty reply or no connection.
  temporary;

  static ManagedAiFailure fromCode(String? code) => switch (code) {
    'paused' => paused,
    'user_limit' => userLimit,
    'budget' => budget,
    'rate_limited' => rateLimited,
    'blocked' => blocked,
    'provider_busy' || 'empty_reply' || 'network' => temporary,
    _ => unavailable,
  };

  String get message => describe();

  /// The learner-facing text. [resumesOn] is a formatted date, when known.
  String describe({String? resumesOn}) => switch (this) {
    paused =>
      "Free AI has used up today's shared allowance, so it's turned off "
          'until the allowance resets. You can still copy the prompt into any '
          'AI chat, or use your own API key.',
    userLimit =>
      "You've used your free AI requests for today. Copy and paste still "
          'works with any AI chat.',
    budget =>
      "Free AI has used this month's allowance. It comes back "
          '${resumesOn == null ? 'next month' : 'on $resumesOn'}. Copy and '
          'paste with any AI chat still works.',
    rateLimited => 'Free AI is busy. Wait a minute and try again.',
    unavailable =>
      "Free AI isn't available right now. Copy the prompt into any AI chat "
          'instead.',
    blocked =>
      'The AI declined to write this. Try rewording the topic, or use copy '
          'and paste with another AI chat.',
    temporary =>
      "Free AI couldn't answer just now. Try again, or use copy and paste.",
  };
}

class ManagedAiException implements Exception {
  const ManagedAiException(this.failure, {this.retryAfter, this.resumesAt});

  final ManagedAiFailure failure;
  final Duration? retryAfter;

  /// When the allowance comes back, for [ManagedAiFailure.budget].
  final DateTime? resumesAt;

  @override
  String toString() => 'ManagedAiException(${failure.name})';
}

class ManagedAiStatus {
  const ManagedAiStatus({
    required this.enabled,
    this.paused = false,
    this.remainingToday = 0,
    this.dailyLimit = 0,
    this.claude = false,
  });

  static const off = ManagedAiStatus(enabled: false);

  factory ManagedAiStatus.fromJson(Object? raw) {
    if (raw is! Map || raw['enabled'] != true) return off;
    int n(Object? v) => v is num ? v.toInt() : 0;
    return ManagedAiStatus(
      enabled: true,
      paused: raw['paused'] == true,
      remainingToday: n(raw['remaining_today']),
      dailyLimit: n(raw['daily_limit']),
      claude: raw['claude'] == true,
    );
  }

  final bool enabled;
  final bool paused;
  final int remainingToday;
  final int dailyLimit;

  /// Claude (Anthropic) may answer (`ai.managed_claude`), so the first-use
  /// notice names it.
  final bool claude;

  ManagedAiStatus copyWith({bool? paused, int? remainingToday}) =>
      ManagedAiStatus(
        enabled: enabled,
        paused: paused ?? this.paused,
        remainingToday: remainingToday ?? this.remainingToday,
        dailyLimit: dailyLimit,
        claude: claude,
      );
}

/// One free-AI reply and who wrote it. [generationId] is the server's
/// receipt for this reply (provider, exact model, date); the app passes it
/// back when the lesson is saved, so the lesson's provenance comes from the
/// server. Null when the server could not record one.
typedef ManagedAiReply = ({
  String text,
  int? remainingToday,
  String? provider,
  String? model,
  String? generationId,
});

/// Learner-facing name of the AI that wrote a reply, for example
/// "Claude Sonnet 5.5 (Anthropic)". Null when unknown.
String? managedAiAuthorLabel(String? provider, String? model) {
  final name = aiModelDisplayName(provider, model);
  if (name == null) return null;
  return name.startsWith('Claude') ? '$name (Anthropic)' : '$name (Google)';
}

/// Talks to the server. Provider keys never leave the Edge Function.
abstract class ManagedAiApi {
  Future<ManagedAiStatus> status();

  /// Returns the reply text, how many requests the learner has left,
  /// which provider and model wrote it, and the server's receipt id.
  Future<ManagedAiReply> generate(String prompt);
}

class SupabaseManagedAiApi implements ManagedAiApi {
  SupabaseManagedAiApi(this._client);

  final SupabaseClient _client;

  @override
  Future<ManagedAiStatus> status() async {
    if (_client.auth.currentUser == null) return ManagedAiStatus.off;
    try {
      return ManagedAiStatus.fromJson(await _client.rpc('ai_managed_status'));
    } catch (_) {
      return ManagedAiStatus.off;
    }
  }

  @override
  Future<ManagedAiReply> generate(String prompt) async {
    try {
      final res = await _client.functions.invoke(
        'managed-ai-generate',
        body: {'prompt': prompt},
      );
      final data = res.data;
      final text = data is Map ? data['text'] : null;
      if (text is! String || text.trim().isEmpty) {
        throw const ManagedAiException(ManagedAiFailure.temporary);
      }
      final left = data['remaining_today'];
      final provider = data['provider'];
      final model = data['model'];
      final generationId = data['generation_id'];
      return (
        text: text,
        remainingToday: left is num ? left.toInt() : null,
        provider: provider is String ? provider : null,
        model: model is String ? model : null,
        generationId: generationId is String && generationId.isNotEmpty
            ? generationId
            : null,
      );
    } on FunctionException catch (e) {
      final details = e.details;
      final code = details is Map ? '${details['code']}' : null;
      final retry = details is Map ? details['retry_after'] : null;
      final resumes = details is Map ? details['resumes_at'] : null;
      throw ManagedAiException(
        ManagedAiFailure.fromCode(code),
        retryAfter: retry is num ? Duration(seconds: retry.toInt()) : null,
        resumesAt: resumes is String ? DateTime.tryParse(resumes) : null,
      );
    } on ManagedAiException {
      rethrow;
    } catch (_) {
      throw const ManagedAiException(ManagedAiFailure.temporary);
    }
  }
}
