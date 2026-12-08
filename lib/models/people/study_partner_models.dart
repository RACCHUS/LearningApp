import 'package:flutter/foundation.dart';
import 'package:learning_pwa/models/people/people_models.dart';

/// Study partners (`people.study_partners`, Manager mode Phase 8). Plain
/// values parsed from the server's JSON; the server decides who may take part
/// and who is suggested, so nothing here is a check.

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;
String _str(Object? v) => v is String ? v : '';
int _int(Object? v) => v is num ? v.toInt() : 0;
List<Map<String, dynamic>> _list(Object? v) => v is List
    ? v.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList()
    : const [];

/// The four fixed things one partner can send the other. There is no free
/// text between partners.
enum PartnerCheer {
  goodLuck('good_luck', 'Good luck this week'),
  studiedToday('studied_today', 'I studied today'),
  wellDone('well_done', 'Well done'),
  keepGoing('keep_going', 'Keep going');

  const PartnerCheer(this.wire, this.label);
  final String wire;
  final String label;

  static PartnerCheer? parse(Object? v) {
    for (final c in PartnerCheer.values) {
      if (c.wire == v) return c;
    }
    return null;
  }
}

@immutable
class ReceivedCheer {
  const ReceivedCheer({
    required this.id,
    required this.cheer,
    this.createdAt,
    this.seen = false,
  });

  final String id;
  final PartnerCheer cheer;
  final DateTime? createdAt;
  final bool seen;

  static ReceivedCheer? fromJson(Map<String, dynamic> j) {
    final cheer = PartnerCheer.parse(j['kind']);
    if (cheer == null) return null;
    return ReceivedCheer(
      id: _str(j['id']),
      cheer: cheer,
      createdAt: _date(j['created_at']),
      seen: j['seen'] == true,
    );
  }
}

/// A suggested partner, or a partner once both said yes. Holds the pairing id
/// and the partner's chosen first name: never their account id.
@immutable
class PartnerPairing {
  const PartnerPairing({
    required this.id,
    required this.partnerName,
    this.started = false,
    this.iSaidYes = false,
    this.theySaidYes = false,
    this.daysLast7,
    this.cheersSentToday = 0,
    this.cheers = const [],
  });

  final String id;
  final String partnerName;
  final bool started;
  final bool iSaidYes;
  final bool theySaidYes;

  /// How many of the last 7 days the partner studied this course; only once
  /// both said yes.
  final int? daysLast7;
  final int cheersSentToday;
  final List<ReceivedCheer> cheers;

  static const int cheersPerDay = 3;

  bool get canCheer => started && cheersSentToday < cheersPerDay;

  factory PartnerPairing.fromJson(Map<String, dynamic> j) => PartnerPairing(
    id: _str(j['id']),
    partnerName: _str(j['partner_name']),
    started: j['started_at'] is String,
    iSaidYes: j['i_said_yes'] == true,
    theySaidYes: j['they_said_yes'] == true,
    daysLast7: j['days_last_7'] is num
        ? (j['days_last_7'] as num).toInt()
        : null,
    cheersSentToday: _int(j['cheers_sent_today']),
    cheers: _list(
      j['cheers'],
    ).map(ReceivedCheer.fromJson).whereType<ReceivedCheer>().toList(),
  );
}

enum PartnerRequestState {
  looking,
  suggested,
  partnered;

  static PartnerRequestState parse(Object? v) => switch (v) {
    'suggested' => PartnerRequestState.suggested,
    'partnered' => PartnerRequestState.partnered,
    _ => PartnerRequestState.looking,
  };
}

/// "I'd like a study partner for this goal or course."
@immutable
class PartnerRequest {
  const PartnerRequest({required this.item, required this.state, this.pairing});

  final PeopleItem item;
  final PartnerRequestState state;
  final PartnerPairing? pairing;

  factory PartnerRequest.fromJson(Map<String, dynamic> j) {
    final p = j['pairing'];
    return PartnerRequest(
      item: PeopleItem.fromShare(j),
      state: PartnerRequestState.parse(j['state']),
      pairing: p is Map
          ? PartnerPairing.fromJson(Map<String, dynamic>.from(p))
          : null,
    );
  }
}

/// Everything the Study partners section shows. `available` is false for
/// anyone who may not take part (under 18, no stated age); the section is then
/// not shown at all.
@immutable
class StudyPartnersOverview {
  const StudyPartnersOverview({
    required this.available,
    this.firstName = '',
    this.maxRequests = 3,
    this.requests = const [],
  });

  final bool available;
  final String firstName;
  final int maxRequests;
  final List<PartnerRequest> requests;

  bool get canAskForMore => requests.length < maxRequests;

  factory StudyPartnersOverview.fromJson(Map<String, dynamic> j) =>
      StudyPartnersOverview(
        available: j['available'] == true,
        firstName: _str(j['first_name']),
        maxRequests: j['max_requests'] is num
            ? (j['max_requests'] as num).toInt()
            : 3,
        requests: _list(j['requests']).map(PartnerRequest.fromJson).toList(),
      );
}

/// The same rule as the server (`private.partner_name_ok`), checked early so
/// the person sees why: 1–20 letters, at most one space, a hyphen or
/// apostrophe only inside the name; no digits, symbols or other punctuation.
bool isValidPartnerFirstName(String name) {
  if (name.isEmpty || name.runes.length > 20) return false;
  if (name != name.trim()) return false;
  if (' '.allMatches(name).length > 1) return false;
  if (RegExp(r"^[ '\-]|[ '\-]$|[ '\-]{2}").hasMatch(name)) return false;
  for (final r in name.runes) {
    final ok =
        r == 0x20 ||
        r == 0x27 ||
        r == 0x2D ||
        (r >= 0x41 && r <= 0x5A) ||
        (r >= 0x61 && r <= 0x7A) ||
        (r >= 0xC0 &&
            r != 0xD7 &&
            r != 0xF7 &&
            !(r >= 0x0660 && r <= 0x0669) &&
            !(r >= 0x06F0 && r <= 0x06F9) &&
            !(r >= 0x0966 && r <= 0x096F) &&
            !(r >= 0x2000 && r <= 0x2BFF) &&
            !(r >= 0x3000 && r <= 0x303F) &&
            !(r >= 0xFE00 && r <= 0xFFFF) &&
            !(r >= 0x1D400 && r <= 0x1D7FF) &&
            !(r >= 0x1F000 && r <= 0x1FFFF));
    if (!ok) return false;
  }
  return true;
}
