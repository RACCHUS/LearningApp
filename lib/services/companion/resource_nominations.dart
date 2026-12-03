import 'package:learning_pwa/models/companion/learner_resource.dart';
import 'package:learning_pwa/models/learning_support/external_companion.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum NominationStatus {
  pending('pending'),
  accepted('accepted'),
  declined('declined');

  const NominationStatus(this.wire);
  final String wire;

  static NominationStatus fromWire(Object? v) {
    for (final s in values) {
      if (s.wire == v) return s;
    }
    return pending;
  }
}

/// A learner's suggestion that one of their own outside resources be added
/// to the catalog (companion plan v1.0 §3.3). It holds the resource's name,
/// kind, link and cost and nothing else. Accepting it publishes nothing: a
/// maintainer still writes and reviews a catalog record.
class ResourceNomination {
  const ResourceNomination({
    required this.id,
    required this.targetId,
    required this.title,
    required this.kind,
    required this.url,
    required this.status,
    this.targetTitle,
    this.access,
    this.reviewNote,
    this.sameLinkCount,
  });

  final String id;
  final String targetId;

  /// The goal's title; given in the moderator queue only.
  final String? targetTitle;
  final String title;
  final LearnerResourceKind kind;
  final String url;
  final ExternalAccess? access;
  final NominationStatus status;
  final String? reviewNote;

  /// How many learners sent this link for this goal; moderator queue only.
  final int? sameLinkCount;

  factory ResourceNomination.fromJson(Map<String, dynamic> json) {
    final note = json['review_note'];
    final count = json['same_link_count'];
    final goal = json['target_title'];
    return ResourceNomination(
      id: '${json['id']}',
      targetId: '${json['target_id']}',
      targetTitle: goal is String && goal.isNotEmpty ? goal : null,
      title: '${json['title'] ?? ''}',
      kind: LearnerResourceKind.fromWire(json['kind']),
      url: '${json['url'] ?? ''}',
      access: ExternalAccess.fromWire(json['access']),
      status: NominationStatus.fromWire(json['status']),
      reviewNote: note is String && note.isNotEmpty ? note : null,
      sameLinkCount: count is num ? count.toInt() : null,
    );
  }
}

/// The server refused a suggestion for a reason the learner can act on.
class NominationRefused implements Exception {
  const NominationRefused(this.code);

  /// `link_required`, `goal_not_public`, `nomination_limit`,
  /// `account_required` or `feature_disabled`.
  final String code;

  String get message => switch (code) {
    'link_required' => 'Only something with a link can be suggested.',
    'goal_not_public' => 'Suggestions are for goals everyone can see, not for a goal you made yourself.',
    'nomination_limit' => 'You have five suggestions waiting. Wait for a decision, or withdraw one.',
    'account_required' => 'Sign in with an account to send a suggestion.',
    _ => 'Suggestions are not available right now.',
  };
}

abstract class ResourceNominationApi {
  /// The caller's own suggestions for one goal.
  Future<List<ResourceNomination>> mine(String targetId);

  /// Suggests one of the caller's own resources. Throws [NominationRefused].
  Future<void> nominate(String resourceId);

  Future<void> withdraw(String nominationId);

  /// Moderators: suggestions with [status], oldest first.
  Future<List<ResourceNomination>> queue(NominationStatus status);

  /// Moderators: accept or decline a pending suggestion.
  Future<void> review(String nominationId, {required bool accept, String? note});
}

class SupabaseResourceNominationApi implements ResourceNominationApi {
  SupabaseResourceNominationApi([SupabaseClient? client]) : _injected = client;
  final SupabaseClient? _injected;
  SupabaseClient get _client => _injected ?? Supabase.instance.client;

  static const _codes = ['link_required', 'goal_not_public', 'nomination_limit', 'account_required', 'feature_disabled'];

  @override
  Future<List<ResourceNomination>> mine(String targetId) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const [];
    // A moderator can read every row, so ask for the caller's own explicitly.
    final rows = await _client
        .from('external_resource_nominations')
        .select('id,target_id,title,kind,url,access,status,review_note')
        .eq('target_id', targetId)
        .eq('user_id', userId)
        .order('created_at', ascending: true);
    return [for (final r in rows as List) ResourceNomination.fromJson(Map<String, dynamic>.from(r as Map))];
  }

  @override
  Future<void> nominate(String resourceId) async {
    try {
      await _client.rpc('nominate_learner_resource', params: {'p_resource_id': resourceId});
    } on PostgrestException catch (e) {
      for (final code in _codes) {
        if (e.message.contains(code)) throw NominationRefused(code);
      }
      rethrow;
    }
  }

  @override
  Future<void> withdraw(String nominationId) =>
      _client.rpc('withdraw_resource_nomination', params: {'p_nomination_id': nominationId});

  @override
  Future<List<ResourceNomination>> queue(NominationStatus status) async {
    final rows = await _client.rpc('list_resource_nominations', params: {'p_status': status.wire});
    return [for (final r in rows as List) ResourceNomination.fromJson(Map<String, dynamic>.from(r as Map))];
  }

  @override
  Future<void> review(String nominationId, {required bool accept, String? note}) => _client.rpc(
    'review_resource_nomination',
    params: {'p_nomination_id': nominationId, 'p_accept': accept, 'p_note': note},
  );
}
