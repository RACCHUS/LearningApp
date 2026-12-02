/// Money held as whole numbers of a currency's smallest unit (cents).
library;

/// Currencies whose smallest unit is the whole unit.
const _zeroDecimalCurrencies = {
  'bif', 'clp', 'djf', 'gnf', 'jpy', 'kmf', 'krw', 'mga', 'pyg', 'rwf',
  'ugx', 'vnd', 'vuv', 'xaf', 'xof', 'xpf', //
};

/// 2800, usd -> "USD 28.00"; 500, jpy -> "JPY 500".
String formatMinorAmount(int minor, String currency) {
  final code = currency.toUpperCase();
  if (_zeroDecimalCurrencies.contains(currency.toLowerCase())) {
    return '$code $minor';
  }
  final sign = minor < 0 ? '-' : '';
  final abs = minor.abs();
  return '$code $sign${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
}

final _plainAmount = RegExp(r'^[0-9]{1,9}(\.[0-9]{1,2})?$');
final _wholeAmount = RegExp(r'^[0-9]{1,9}$');

/// "12.5", usd -> 1250; "500", jpy -> 500. Null when the text is not a plain
/// positive amount: no signs, no thousands separators, at most two decimals,
/// and no decimals at all for a whole-unit currency.
int? parseMinorAmount(String text, String currency) {
  final t = text.trim();
  final int minor;
  if (_zeroDecimalCurrencies.contains(currency.trim().toLowerCase())) {
    if (!_wholeAmount.hasMatch(t)) return null;
    minor = int.parse(t);
  } else {
    if (!_plainAmount.hasMatch(t)) return null;
    final parts = t.split('.');
    final cents = parts.length == 2 ? parts[1].padRight(2, '0') : '00';
    minor = int.parse(parts[0]) * 100 + int.parse(cents);
  }
  return minor > 0 ? minor : null;
}
