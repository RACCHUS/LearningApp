import 'package:learning_pwa/models/companion/learner_resource.dart';

/// Ask an AI chat about this (figure-it-out plan §9, FIO-12).
///
/// LearningApp never calls an AI here and sends nothing: the learner copies
/// [AiChatPrompt.build]'s words into a chat of their choice, and may paste
/// the answer back. [AiChatAnswer.read] reads only the six fixed headings
/// the prompt asks for. Nothing in the pasted text is run or opened; links
/// are kept only when they are plain `https` web addresses.

/// The six headings the prompt asks for, in order.
enum AiChatPart {
  whatItIs('What it is'),
  credential('Official certificate, licence or degree'),
  freeWays('Best free ways to learn it'),
  steps('Steps from where I am'),
  safety('Safety, rules or costs'),
  check("How to check I've learned it");

  const AiChatPart(this.heading);

  /// The heading as the prompt writes it.
  final String heading;

  /// The heading as the card shows it to the learner.
  String get label => switch (this) {
    AiChatPart.steps => 'Steps from where you are',
    AiChatPart.check => "How to check you've learned it",
    _ => heading,
  };
}

/// The fixed words to paste into an AI chat (plan §9). Built on the device
/// from the topic and the learner's own answers; nothing is sent anywhere.
class AiChatPrompt {
  const AiChatPrompt._();

  /// Some AI chats people can use, as examples. Not endorsements. Each
  /// opens the service's own site in a new tab.
  static const chats = [
    (name: 'ChatGPT', url: 'https://chatgpt.com/'),
    (name: 'Gemini', url: 'https://gemini.google.com/'),
    (name: 'Claude', url: 'https://claude.ai/'),
  ];

  /// The longest topic kept, in characters.
  static const maxTopic = 120;

  /// Control characters removed, spaces collapsed, capped at [maxTopic].
  static String cleanTopic(String? raw) {
    final text = (raw ?? '')
        .replaceAll(RegExp(r'[\u0000-\u001F\u007F]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return text.length > maxTopic
        ? text.substring(0, maxTopic).trimRight()
        : text;
  }

  /// [level] is the learner's own Step 3 answer as shown ("I know a
  /// little"); [state] the state's name. Either may be null.
  static String build({required String topic, String? level, String? state}) {
    final what = cleanTopic(topic);
    final b = StringBuffer()
      ..writeln('I want to learn: ${what.isEmpty ? 'something new' : what}.');
    if (level != null && level.trim().isNotEmpty) {
      b.writeln('Where I am with it now: ${level.trim()}.');
    }
    if (state != null && state.trim().isNotEmpty) {
      b.writeln('I live in ${state.trim()}, in the United States.');
    }
    b
      ..writeln()
      ..writeln(
        'Please answer under exactly these six headings, in this order, '
        'with nothing before the first heading:',
      )
      ..writeln()
      ..writeln('## 1. ${AiChatPart.whatItIs.heading}')
      ..writeln('In two sentences.')
      ..writeln()
      ..writeln('## 2. ${AiChatPart.credential.heading}')
      ..writeln(
        'Is there an official certificate, licence or degree for this? If '
        'there is, who issues it and their official website. If there is '
        'none, write "None, it\'s an informal skill".',
      )
      ..writeln()
      ..writeln('## 3. ${AiChatPart.freeWays.heading}')
      ..writeln(
        'Up to five, one per line, like this: '
        '- Name | Who runs it | https://web.address | Sign-up: yes or no',
      )
      ..writeln(
        'Free only: leave out anything that costs money. Say if a sign-up '
        'is needed.',
      )
      ..writeln()
      ..writeln('## 4. ${AiChatPart.steps.heading}')
      ..writeln(
        'Numbered steps from where I am now to being good at it, each with '
        'a rough time.',
      )
      ..writeln()
      ..writeln('## 5. ${AiChatPart.safety.heading}')
      ..writeln('What to know about safety, rules or costs.')
      ..writeln()
      ..writeln('## 6. ${AiChatPart.check.heading}')
      ..writeln("How I can check that I've really learned it.")
      ..writeln()
      ..write(
        'Use plain words and keep it short. Only give web addresses you are '
        'sure are real.',
      );
    return b.toString();
  }
}

/// A web address found in the answer: shown by its website's name and never
/// opened unless the learner taps it.
class AiChatLink {
  const AiChatLink(this.url);

  /// A cleaned `https` address (see [normalizeLearnerLink]).
  final String url;

  /// The website's name, as the learner sees it ("khanacademy.org").
  String get site {
    final host = Uri.tryParse(url)?.host ?? '';
    return host.startsWith('www.') ? host.substring(4) : host;
  }
}

/// One of the "Best free ways" lines.
class AiChatFreeWay {
  const AiChatFreeWay({required this.name, this.by, this.link, this.signUp});

  final String name;

  /// Who runs it, when the line says.
  final String? by;
  final AiChatLink? link;

  /// True when it needs a sign-up, false when it says it doesn't, null when
  /// the line doesn't say.
  final bool? signUp;
}

/// What was read from a pasted answer. Only the fixed headings count; text
/// before the first heading or under any other heading is left out.
class AiChatAnswer {
  const AiChatAnswer._({
    required this.parts,
    required this.freeWays,
    required this.credentialLinks,
    required this.noCredential,
    required this.cut,
  });

  /// The longest paste read, in characters. More than enough for the six
  /// headings; anything past it is left out.
  static const maxPaste = 20000;

  /// At most this many lines are kept under each heading.
  static const maxLines = 12;

  /// At most this many characters are kept on each line.
  static const maxLineLength = 400;

  /// At most this many free ways are kept (the prompt asks for five).
  static const maxFreeWays = 5;

  /// The lines under each heading that was found, cleaned of markup. Parts
  /// that weren't found are missing from the map.
  final Map<AiChatPart, List<String>> parts;

  /// The free ways, read from [AiChatPart.freeWays].
  final List<AiChatFreeWay> freeWays;

  /// Web addresses under [AiChatPart.credential], for "Confirm with the
  /// official issuer".
  final List<AiChatLink> credentialLinks;

  /// The answer says there is no official certificate, licence or degree.
  final bool noCredential;

  /// The paste was longer than [maxPaste] and the rest was left out.
  final bool cut;

  /// None of the headings were found: not an answer to our prompt.
  bool get isEmpty => parts.isEmpty;

  /// Some headings were found, but not all six.
  bool get isPartial =>
      parts.isNotEmpty && parts.length < AiChatPart.values.length;

  List<AiChatPart> get missing => [
    for (final p in AiChatPart.values)
      if (!parts.containsKey(p)) p,
  ];

  List<String> lines(AiChatPart part) => parts[part] ?? const [];

  /// Reads [pasted] for the six fixed headings.
  factory AiChatAnswer.read(String pasted) {
    final cut = pasted.length > maxPaste;
    final text = (cut ? pasted.substring(0, maxPaste) : pasted)
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll(RegExp(r'[\u0000-\u0008\u000B-\u001F\u007F]'), ' ');

    final found = <AiChatPart, List<String>>{};
    AiChatPart? current;
    for (final raw in text.split('\n')) {
      final heading = _heading(raw);
      if (heading != null && !found.containsKey(heading.part)) {
        current = heading.part;
        found[current] = [];
        if (heading.rest.isNotEmpty) found[current]!.add(heading.rest);
        continue;
      }
      if (current == null) continue;
      final line = _cleanLine(raw);
      if (line.isEmpty) continue;
      final kept = found[current]!;
      if (kept.length < maxLines) kept.add(line);
    }

    final freeWays = [
      for (final line in found[AiChatPart.freeWays] ?? const <String>[])
        if (_freeWay(line) case final way?) way,
    ].take(maxFreeWays).toList();
    final credential = found[AiChatPart.credential] ?? const <String>[];
    final credentialLinks = <AiChatLink>[];
    for (final line in credential) {
      for (final link in _links(line)) {
        if (credentialLinks.every((l) => l.url != link.url)) {
          credentialLinks.add(link);
        }
      }
    }
    final none =
        credential.isNotEmpty &&
        RegExp(
          r"^(none|no\b|there is no|there's no|there are no|not really)",
          caseSensitive: false,
        ).hasMatch(credential.first.replaceAll('"', '').trim());

    return AiChatAnswer._(
      parts: {
        for (final p in AiChatPart.values)
          if (found[p] case final lines?) p: List.unmodifiable(lines),
      },
      freeWays: List.unmodifiable(freeWays),
      credentialLinks: List.unmodifiable(credentialLinks),
      noCredential: none,
      cut: cut,
    );
  }

  static final _headingPatterns = <AiChatPart, RegExp>{
    AiChatPart.whatItIs: RegExp(r'^what (it|this) is\b'),
    AiChatPart.credential: RegExp(
      r'^(is there an? )?(official )?(certificate|certification|licen[cs]e|degree|credential)',
    ),
    AiChatPart.freeWays: RegExp(r'^(the )?(best )?free ways?\b'),
    AiChatPart.steps: RegExp(r'^steps\b'),
    AiChatPart.safety: RegExp(r'^safety\b'),
    AiChatPart.check: RegExp(r'^how (to|i can|you can|do i|can i) check\b'),
  };

  /// The heading on [raw], and any text after it on the same line. A line
  /// counts as a heading when it is marked as one (`#`, bold, a number) or
  /// ends in a colon or is nothing but the heading.
  static ({AiChatPart part, String rest})? _heading(String raw) {
    final line = raw.trim();
    if (line.isEmpty || line.length > 200) return null;
    final styled = RegExp(r'^(#{1,6}\s|\*\*|__)').hasMatch(line);
    var text = line
        .replaceAll(RegExp(r'^#{1,6}\s*'), '')
        .replaceAll(RegExp(r'[*_]{1,3}'), '')
        .trim();
    final numbered = RegExp(r'^(\d{1,2})\s*[.):-]\s*').firstMatch(text);
    if (numbered != null) text = text.substring(numbered.end);
    final number = numbered == null ? null : int.parse(numbered[1]!);
    final marked = styled || numbered != null;
    final lower = text.toLowerCase().replaceAll('’', "'");
    for (final e in _headingPatterns.entries) {
      if (!e.value.hasMatch(lower)) continue;
      // A plain numbered line is a heading only under its own number, so
      // "1. Safety first" in a list of steps stays a step.
      if (!styled && number != null && number != e.key.index + 1) return null;
      final colon = text.indexOf(':');
      final head = colon < 0 ? text : text.substring(0, colon);
      final rest = colon < 0 ? '' : text.substring(colon + 1).trim();
      // A long sentence that only starts like a heading is body text.
      if (head.length > 70) return null;
      if (!marked && colon < 0 && head.length > 50) return null;
      if (!marked && colon < 0 && !_isWholeHeading(lower)) return null;
      return (part: e.key, rest: _cleanLine(rest));
    }
    return null;
  }

  /// An unmarked line with no colon must be the heading alone, perhaps with
  /// a question mark ("What it is", "Is there an official licence?").
  static bool _isWholeHeading(String lower) {
    final t = lower.replaceAll(RegExp(r'[?.!]+$'), '').trim();
    return t.split(RegExp(r'\s+')).length <= 8;
  }

  /// Markup removed: bullets, list numbers, bold and italics, quote marks
  /// at the start, Markdown links turned into "name (address)".
  static String _cleanLine(String raw) {
    var line = raw.trim();
    line = line.replaceAllMapped(
      RegExp(r'\[([^\]]{1,200})\]\((\S{1,2000}?)\)'),
      (m) => '${m[1]} (${m[2]})',
    );
    line = line
        .replaceAll(RegExp(r'^(>\s*)+'), '')
        .replaceAll(RegExp(r'^([-*•–]\s+)'), '')
        .replaceAll(RegExp(r'\*\*|__|`'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (RegExp(r'^[-=_*]{3,}$').hasMatch(line)) return '';
    if (line.length > maxLineLength) {
      line = '${line.substring(0, maxLineLength).trimRight()}…';
    }
    return line;
  }

  static final _url = RegExp(r'''(?:https?://|www\.)[^\s<>"'\]\[|]+''');

  /// The `https` web addresses on [line], cleaned. `http` addresses,
  /// addresses with sign-in details and anything else are left out.
  static List<AiChatLink> _links(String line) => [
    for (final m in _url.allMatches(line))
      if (_link(m[0]!) case final link?) link,
  ];

  static AiChatLink? _link(String raw) {
    var text = raw.replaceAll(RegExp(r'[.,;:!?)\]]+$'), '');
    if (text.toLowerCase().startsWith('www.')) text = 'https://$text';
    if (!text.toLowerCase().startsWith('https://')) return null;
    final cleaned = normalizeLearnerLink(text);
    final url = cleaned.url;
    return cleaned.error == null && url != null ? AiChatLink(url) : null;
  }

  /// One free way from a line such as
  /// `Name | Who runs it | https://address | Sign-up: no`. Lines without a
  /// name are left out.
  static AiChatFreeWay? _freeWay(String line) {
    final links = _links(line);
    bool? signUp;
    final sign = RegExp(
      r'(sign[- ]?up|account|registration)[^|]*?\b(yes|no|needed|required|not needed|not required|optional|free)\b',
      caseSensitive: false,
    ).firstMatch(line);
    if (sign != null) {
      final said = sign[2]!.toLowerCase();
      final whole = sign[0]!.toLowerCase();
      signUp =
          !(said == 'no' ||
              said == 'optional' ||
              whole.contains('not needed') ||
              whole.contains('not required') ||
              whole.contains('no sign'));
    }
    final withoutLinks = line.replaceAll(_url, ' ');
    String? name;
    String? by;
    if (withoutLinks.contains('|')) {
      final cells = [
        for (final c in withoutLinks.split('|'))
          if (_cell(c) case final t when t.isNotEmpty) t,
      ].where((c) => !_isSignUpCell(c)).toList();
      if (cells.isNotEmpty) name = cells.first;
      if (cells.length > 1) by = cells[1];
    } else {
      // "Name (by Someone) – text" or "Name - Someone: text".
      final text = _cell(withoutLinks);
      final split = RegExp(r'\s[-–—:]\s|:\s').firstMatch(text);
      name = split == null ? text : text.substring(0, split.start).trim();
      final byMatch = RegExp(
        r'\b(?:by|from|run by)\s+([^,;.()]{2,80})',
        caseSensitive: false,
      ).firstMatch(text);
      by = byMatch?[1]?.trim();
    }
    name = name
        ?.replaceAll(
          RegExp(r'\s*\((?:by|from|run by)\b[^)]*\)', caseSensitive: false),
          '',
        )
        .replaceAll(RegExp(r'[\s(\[,;:\u2013\u2014-]+$'), '')
        .trim();
    if (name == null || name.isEmpty || _isSignUpCell(name)) return null;
    if (name.length > LearnerResource.maxTitleLength) {
      name = name.substring(0, LearnerResource.maxTitleLength).trimRight();
    }
    return AiChatFreeWay(
      name: name,
      by: by == null || by.isEmpty ? null : by,
      link: links.firstOrNull,
      signUp: signUp,
    );
  }

  static String _cell(String raw) => raw
      .replaceAll(RegExp(r'\(\s*\)'), '')
      .replaceAll(RegExp(r'^\s*\d{1,2}[.)]\s*'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static bool _isSignUpCell(String cell) => RegExp(
    r'^(sign[- ]?up|account|registration|free)\b',
    caseSensitive: false,
  ).hasMatch(cell);
}
