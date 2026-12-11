import 'package:flutter/material.dart';

/// One picture on the pictures path's "What do you want to do?" pages
/// (figure-it-out plan §13.2, FIO-5; behind `learning.goal_finder`).
///
/// Grown-ups only: the child path skips the question and goes straight to
/// the basics. Every word here is spoken; the short [label] under the picture
/// is for helpers and people who read a little.
@immutable
class PictureGoal {
  const PictureGoal({
    required this.id,
    required this.label,
    required this.spokenName,
    required this.words,
    required this.tapName,
    required this.icon,
    this.route,
    this.hubTile,
    this.worksWithoutReading = false,
  }) : assert((route == null) != (hubTile == null));

  final String id;

  /// One or two words under the picture.
  final String label;

  /// What the tile's corner speaker says.
  final String spokenName;

  /// The goal inside a sentence: "First letters and sounds, then [words]."
  final String words;

  /// How the voice points at the picture: "tap [tapName]".
  final String tapName;

  final IconData icon;

  /// Where the goal's lessons are: a page in the app...
  final String? route;

  /// ...or one of the start screen's own pictures (its tile id).
  final String? hubTile;

  /// A goal that can be learned from pictures and numbers: the voice says
  /// so and its picture comes first (plan §13.2). The basics stay next to it.
  final bool worksWithoutReading;
}

/// The goals, page by page: at most three pictures a page, then More
/// (non-reader research rules 10 and 28). Page 1 is the plan's adult page 1.
const List<List<PictureGoal>> pictureGoalPages = [
  [
    PictureGoal(
      id: 'drive',
      label: 'Drive',
      spokenName: 'Driving: road signs and the driving test.',
      words: 'driving',
      tapName: 'the car',
      icon: Icons.directions_car_rounded,
      route: '/milestones?category=driver',
    ),
    PictureGoal(
      id: 'money',
      label: 'Money',
      spokenName: 'Money: coins, bills and the cash machine.',
      words: 'money',
      tapName: 'the money',
      icon: Icons.payments_rounded,
      route: '/domains?category=cash',
      worksWithoutReading: true,
    ),
    PictureGoal(
      id: 'health',
      label: 'Health',
      spokenName: 'Health: medicine labels and first aid.',
      words: 'health',
      tapName: 'the medicine',
      icon: Icons.medication_rounded,
      route: '/domains?category=health',
    ),
  ],
  [
    PictureGoal(
      id: 'cook',
      label: 'Cook',
      spokenName: 'Cooking: keeping food safe.',
      words: 'cooking',
      tapName: 'the pan',
      icon: Icons.soup_kitchen_rounded,
      route: '/domains?category=food',
    ),
    PictureGoal(
      id: 'care',
      label: 'Care for people',
      spokenName: 'Caring for people: first aid and medicine.',
      words: 'caring for people',
      tapName: 'the hands',
      icon: Icons.volunteer_activism_rounded,
      route: '/domains?category=health',
    ),
    PictureGoal(
      id: 'my-child',
      label: 'Help my child',
      spokenName: 'Helping your child: read stories together.',
      words: 'helping your child',
      tapName: 'the parent and child',
      icon: Icons.family_restroom_rounded,
      hubTile: 'stories',
    ),
  ],
  [
    PictureGoal(
      id: 'forms',
      label: 'Letters and forms',
      spokenName: 'Letters and forms: write your name and address.',
      words: 'letters and forms',
      tapName: 'the envelope',
      icon: Icons.mail_rounded,
      hubTile: 'my-name',
    ),
    PictureGoal(
      id: 'work-safety',
      label: 'Work safety',
      spokenName: 'Safety at work: safety gear and warning signs.',
      words: 'safety at work',
      tapName: 'the safety picture',
      icon: Icons.engineering_rounded,
      route: '/domains?category=workplace',
      worksWithoutReading: true,
    ),
  ],
];

/// Every goal, in page order.
final List<PictureGoal> allPictureGoals = [
  for (final page in pictureGoalPages) ...page,
];

PictureGoal? pictureGoalById(String? id) {
  for (final g in allPictureGoals) {
    if (g.id == id) return g;
  }
  return null;
}

/// The spoken lines of the goal pages and the start screen. One short
/// sentence or two, the action last (research rule 15). New words: the
/// owner's yes is needed before the switch goes on (plan §15.3).
abstract final class PictureGoalWords {
  /// Said as each "What do you want to do?" page opens.
  static const String question = 'What do you want to do? Tap a picture.';

  /// The start screen's More page picture that opens the question.
  static const String tileLabel = 'My goal';
  static const String tileSpoken =
      'Something you want to do, like driving or money.';

  /// The basics picture on "the basics first, then your goal".
  static const String basicsLabel = 'Letters';
  static const String basicsSpoken = 'Letters and sounds.';

  /// "The basics first, then your goal", as it opens.
  static String basicsFirst(PictureGoal goal) => goal.worksWithoutReading
      ? 'You can start ${goal.words} now, with pictures and numbers. '
            'Letters and sounds can come next. To start, tap ${goal.tapName}.'
      : 'First letters and sounds, then ${goal.words}. '
            'To start, tap the book.';

  /// The start screen once a goal is chosen.
  static String startScreen(PictureGoal goal) => goal.worksWithoutReading
      ? 'First ${goal.words}, then letters and sounds. '
            'To carry on, tap the big picture.'
      : 'First letters and sounds, then ${goal.words}. '
            'To carry on, tap the big picture.';

  /// The helper menu item that takes the goal off the start screen.
  static const String remove = 'Remove the goal picture';
}
