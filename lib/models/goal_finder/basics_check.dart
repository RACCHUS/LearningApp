/// The basics check (figure-it-out plan §10.2, §13.2, FIO-11): a short
/// picture-and-sound check of sounds (reading), letters (the start of
/// writing) and numbers, inside the pictures path.
///
/// Made from the reading path's own adult and youth pictures
/// ([foundationalPhonicsCatalog]). Never called a test, never shows a score
/// or a reading level (plan §13.1): it only says where to start. The taps
/// stay in memory on the device.
library;

import 'package:learning_pwa/models/phonics_item.dart';
import 'package:learning_pwa/models/pre_reader_profile.dart';

enum BasicsArea { sounds, letters, numbers }

/// One choice: what is drawn big, and what it says when touched.
class BasicsChoice {
  const BasicsChoice({
    required this.shown,
    required this.spoken,
    this.right = false,
    this.picture = false,
  });

  /// A letter or number, or a picture (an emoji from the reading path's
  /// catalog) when [picture].
  final String shown;
  final String spoken;
  final bool right;
  final bool picture;
}

class BasicsItem {
  const BasicsItem({
    required this.id,
    required this.area,
    required this.prompt,
    required this.choices,
    this.count,
  });

  final String id;
  final BasicsArea area;

  /// Spoken on arrival (after the first tap) and by the speaker.
  final String prompt;

  /// Three choices, in a fixed order.
  final List<BasicsChoice> choices;

  /// For "how many?": how many things to draw.
  final int? count;
}

PhonicsItem _letter(String l) =>
    foundationalPhonicsCatalog.firstWhere((i) => i.letter == l);

/// The catalog lists the right picture first; [turn] moves it, so the
/// right answer isn't always in the same place.
BasicsItem _sound(
  String id,
  String letter,
  String sound,
  PreReaderTrack t, {
  required int turn,
}) {
  final listed = _letter(letter).anchorsFor(t);
  final anchors = [
    for (var i = 0; i < listed.length; i++)
      listed[(i + listed.length - turn % listed.length) % listed.length],
  ];
  return BasicsItem(
    id: id,
    area: BasicsArea.sounds,
    prompt: 'Which picture starts with $sound? Tap the picture.',
    choices: [
      for (final a in anchors)
        BasicsChoice(
          shown: a.emoji,
          spoken: a.label,
          right: a.isCorrect,
          picture: true,
        ),
    ],
  );
}

BasicsItem _letterItem(String id, String letter, List<String> choices) =>
    BasicsItem(
      id: id,
      area: BasicsArea.letters,
      prompt: 'Tap the letter $letter.',
      choices: [
        for (final c in choices)
          BasicsChoice(shown: c, spoken: 'Letter $c', right: c == letter),
      ],
    );

BasicsItem _number(
  String id,
  String prompt,
  int answer,
  List<int> choices, {
  int? count,
}) => BasicsItem(
  id: id,
  area: BasicsArea.numbers,
  prompt: prompt,
  count: count,
  choices: [
    for (final c in choices)
      BasicsChoice(shown: '$c', spoken: '$c', right: c == answer),
  ],
);

/// Nine taps: three sounds, three letters, three numbers. The sound
/// pictures come from the learner's track; the rest is the same for both.
List<BasicsItem> basicsItemsFor(PreReaderTrack track) => [
  _sound('sound_m', 'M', 'mmm', track, turn: 1),
  _sound('sound_s', 'S', 'sss', track, turn: 2),
  _sound('sound_f', 'F', 'fff', track, turn: 0),
  _letterItem('letter_b', 'B', ['D', 'B', 'P']),
  _letterItem('letter_m', 'M', ['M', 'N', 'W']),
  _letterItem('letter_e', 'E', ['F', 'A', 'E']),
  _number('number_7', 'Tap the number 7.', 7, [1, 7, 4]),
  _number('number_count', 'How many? Tap the number.', 3, [2, 5, 3], count: 3),
  _number('number_12', 'Tap the number 12.', 12, [21, 2, 12]),
];

/// Where the taps point. Not a score: it is never shown as one.
class BasicsResult {
  BasicsResult(this.items, this.firstTaps);

  final List<BasicsItem> items;

  /// The first choice tapped for each item id (an index into its choices).
  /// Items left out were skipped and say nothing.
  final Map<String, int> firstTaps;

  /// The areas with any first tap that wasn't the right one, in the order
  /// sounds, letters, numbers.
  List<BasicsArea> get startWith => [
    for (final area in BasicsArea.values)
      if (items.any(
        (i) =>
            i.area == area &&
            firstTaps[i.id] != null &&
            !i.choices[firstTaps[i.id]!].right,
      ))
        area,
  ];

  /// Letters and sounds come first: the reading path's start.
  bool get lettersFirst =>
      startWith.contains(BasicsArea.sounds) ||
      startWith.contains(BasicsArea.letters);

  bool get numbersToo => startWith.contains(BasicsArea.numbers);
}
