import 'package:flutter/foundation.dart';

/// Manager mode, Phase 4 (`people.note_replies`): replies, report and block.
/// Plain values parsed from the server's JSON; the server decides who may
/// reply, read, report or block, so nothing here is a check.

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;
bool _bool(Object? v) => v == true;
String _str(Object? v) => v is String ? v : '';
List<Map<String, dynamic>> _list(Object? v) => v is List
    ? v.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList()
    : const [];

/// What can be reported or blocked from: a note, a suggestion's note, or a
/// reply.
enum PeopleMessageKind {
  note('note'),
  assignment('assignment'),
  reply('reply');

  const PeopleMessageKind(this.wire);
  final String wire;
}

/// The reasons offered in People, a subset of the moderation queue's.
/// [unsafe] (`minor_safety`) is offered only when a teenager is involved.
enum PeopleReportReason {
  unkind('harassment'),
  inappropriate('inappropriate'),
  spam('spam'),
  unsafe('minor_safety'),
  other('other');

  const PeopleReportReason(this.wire);
  final String wire;
}

@immutable
class NoteReply {
  const NoteReply({
    required this.id,
    required this.body,
    this.noteId = '',
    this.createdAt,
    this.seen = false,
    this.toMe = true,
    this.toName = '',
  });

  final String id;
  final String noteId;
  final String body;
  final DateTime? createdAt;
  final bool seen;

  /// On a manager's screen: whether the reply answers the caller's note (a
  /// parent also sees their teenager's replies to others).
  final bool toMe;
  final String toName;

  factory NoteReply.fromJson(Map<String, dynamic> j) => NoteReply(
    id: _str(j['id']),
    noteId: _str(j['note_id']),
    body: _str(j['body']),
    createdAt: _date(j['created_at']),
    seen: _bool(j['seen']),
    toMe: j['to_me'] == null || _bool(j['to_me']),
    toName: _str(j['to_name']),
  );
}

/// The learner's side of one note: their replies and what they may do.
@immutable
class MyNoteThread {
  const MyNoteThread({
    required this.noteId,
    this.canReply = false,
    this.canBlock = false,
    this.replies = const [],
  });

  final String noteId;
  final bool canReply;

  /// False for a note from the learner's own parent or guardian (or, for a
  /// parent, from their teenager): those cannot be blocked, only reported.
  final bool canBlock;
  final List<NoteReply> replies;

  factory MyNoteThread.fromJson(Map<String, dynamic> j) => MyNoteThread(
    noteId: _str(j['note_id']),
    canReply: _bool(j['can_reply']),
    canBlock: _bool(j['can_block']),
    replies: _list(j['replies']).map(NoteReply.fromJson).toList(),
  );
}

/// Replies to me from one person in one group that I have not opened.
@immutable
class UnseenReplies {
  const UnseenReplies({
    required this.groupId,
    required this.learnerId,
    required this.count,
  });

  final String groupId;
  final String learnerId;
  final int count;

  factory UnseenReplies.fromJson(Map<String, dynamic> j) => UnseenReplies(
    groupId: _str(j['group_id']),
    learnerId: _str(j['learner_id']),
    count: (j['count'] as num?)?.toInt() ?? 0,
  );
}

@immutable
class BlockedPerson {
  const BlockedPerson({required this.userId, this.displayName, this.createdAt});

  final String userId;

  /// Their name in a group still shared; null when none is.
  final String? displayName;
  final DateTime? createdAt;

  factory BlockedPerson.fromJson(Map<String, dynamic> j) => BlockedPerson(
    userId: _str(j['user_id']),
    displayName: j['display_name'] as String?,
    createdAt: _date(j['created_at']),
  );
}

/// A moderator's view of a reported Manager mode message.
@immutable
class ReportedPeopleMessage {
  const ReportedPeopleMessage({
    required this.available,
    this.kind = '',
    this.body = '',
    this.contextBody,
    this.sentAt,
    this.authorId = '',
    this.recipientId = '',
    this.authorWasTeen = false,
    this.recipientWasTeen = false,
  });

  /// False once the report was resolved or an account was deleted.
  final bool available;
  final String kind;
  final String body;

  /// For a reply, the note it answered; for a suggestion, what was suggested.
  final String? contextBody;
  final DateTime? sentAt;
  final String authorId;
  final String recipientId;
  final bool authorWasTeen;
  final bool recipientWasTeen;

  factory ReportedPeopleMessage.fromJson(Map<String, dynamic> j) =>
      ReportedPeopleMessage(
        available: _bool(j['available']),
        kind: _str(j['kind']),
        body: _str(j['body']),
        contextBody: j['context_body'] as String?,
        sentAt: _date(j['sent_at']),
        authorId: _str(j['author_id']),
        recipientId: _str(j['recipient_id']),
        authorWasTeen: _bool(j['author_was_teen']),
        recipientWasTeen: _bool(j['recipient_was_teen']),
      );
}
