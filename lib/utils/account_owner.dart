final _accountId = RegExp(
  r'[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
);

/// The account ID that [value] has at [start], if there is one.
String? accountIdAt(String value, int start) =>
    _accountId.matchAsPrefix(value, start)?.group(0);

/// Whether [owner] is the ID of an account other than [userId]. Placeholders
/// for "no account" ('', 'guest', 'local', 'local-user', 'anonymous') are nobody else's.
bool isAnotherAccount(String? owner, String userId) =>
    owner != null && owner != userId && accountIdAt(owner, 0) == owner;

/// Whether a record owned by [owner] belongs to the person now using the app.
/// [userId] is their account ID, or null/a placeholder for a guest. Guests own
/// every record without an account, whichever placeholder it was saved under.
bool belongsToLearner(String owner, String? userId) =>
    isAccountId(userId) ? owner == userId : !isAccountId(owner);

/// Whether [value] is a real account ID, not a "no account" placeholder.
bool isAccountId(String? value) =>
    value != null && accountIdAt(value, 0) == value;
