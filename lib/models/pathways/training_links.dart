/// Official O*NET OnLine pages for one occupation (next steps plan NS-7).
/// O*NET OnLine shows CareerOneStop's training, certification and licence
/// lists for an O*NET-SOC code; we link to them instead of copying them.
/// Nothing leaves the device until the learner opens a link.
class TrainingLinks {
  const TrainingLinks._(this.onetCode);

  /// The O*NET-SOC code, for example `47-2111.00`.
  final String onetCode;

  static final _soc = RegExp(r'^[0-9]{2}-[0-9]{4}$');
  static final _onet = RegExp(r'^[0-9]{2}-[0-9]{4}\.[0-9]{2}$');

  /// Null when [code] is not a detailed SOC or O*NET-SOC code.
  static TrainingLinks? forCode(String code) {
    final c = code.trim();
    if (_onet.hasMatch(c)) return TrainingLinks._(c);
    if (_soc.hasMatch(c)) return TrainingLinks._('$c.00');
    return null;
  }

  /// The states and territories O*NET OnLine's state lists offer
  /// (checked 2026-12-08): the 50 states, DC, AS, GU, MP, PR and VI.
  static const states = {
    'AL', 'AK', 'AZ', 'AR', 'CA', 'CO', 'CT', 'DE', 'DC', 'FL', 'GA', 'HI', 'ID', 'IL', 'IN', 'IA', 'KS',
    'KY', 'LA', 'ME', 'MD', 'MA', 'MI', 'MN', 'MS', 'MO', 'MT', 'NE', 'NV', 'NH', 'NJ', 'NM', 'NY', 'NC',
    'ND', 'OH', 'OK', 'OR', 'PA', 'RI', 'SC', 'SD', 'TN', 'TX', 'UT', 'VT', 'VA', 'WA', 'WV', 'WI', 'WY',
    'AS', 'GU', 'MP', 'PR', 'VI',
  };

  static const _base = 'https://www.onetonline.org/link';

  /// The occupation's "Training & Credentials" part, with its apprenticeship titles.
  String get overview => '$_base/summary/$onetCode#TrainingCredentials';

  String get certifications => '$_base/localcert/$onetCode';

  String training(String state) => '$_base/localtraining/$onetCode?st=${_checked(state)}';

  String licenses(String state) => '$_base/locallicenses/$onetCode?st=${_checked(state)}';

  static String _checked(String state) {
    if (!states.contains(state)) throw ArgumentError.value(state, 'state');
    return state;
  }
}
