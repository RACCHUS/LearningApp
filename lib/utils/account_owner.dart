final _accountId = RegExp(
  r'[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
);

/// The account ID that [value] has at [start], if there is one.
String? accountIdAt(String value, int start) =>
    _accountId.matchAsPrefix(value, start)?.group(0);

/// Whether [owner] is the ID of an account other than [userId]. Placeholders
/// for "no account" ('', 'guest', 'local', 'anonymous') are nobody else's.
bool isAnotherAccount(String? owner, String userId) =>
    owner != null && owner != userId && accountIdAt(owner, 0) == owner;
