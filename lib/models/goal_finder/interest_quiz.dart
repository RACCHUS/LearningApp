/// The quick interest quiz, "What do you like doing?" (figure-it-out plan
/// §10.1, FIO-11).
///
/// Made from the Oregon Vocational Interest Scales (ORVIS): public-domain
/// items from the International Personality Item Pool
/// (https://ipip.ori.org/newORVISKey.htm; permission:
/// https://ipip.ori.org/newPermission.htm; Pozzebon, Visser, Ashton, Lee and
/// Goldberg, 2010). We use 24 of its 92 items, three for each of its eight
/// scales, reworded plainly. Shortened and reworded, it isn't validated, so
/// it is shown as "a quick guide, not a test". Recorded in
/// `data/content_sources.json` as `ipip-orvis`.
///
/// Everything here runs on the device. The answers are never stored or sent.
library;

import 'package:flutter/material.dart' show IconData, Icons;
import 'package:learning_pwa/models/goal_finder/job_finder.dart';
import 'package:learning_pwa/models/goal_finder/question_map.dart';
import 'package:learning_pwa/models/resume/resume_from_app.dart';

/// The eight ORVIS scales, with our plain names.
enum OrvisArea {
  leadership('Leading and persuading people'),
  organization('Organising, planning and keeping records'),
  altruism('Helping and caring for people'),
  creativity('Making art, music and designs'),
  analysis('Working things out: science, numbers and computers'),
  production('Making, fixing and growing things'),
  adventure('Action, sport and the outdoors'),
  erudition('Words, books and languages');

  const OrvisArea(this.label);

  /// What the result calls it.
  final String label;
}

/// One "Would you like to …?" item.
class QuizItem {
  const QuizItem({
    required this.id,
    required this.area,
    required this.text,
    required this.icon,
    required this.orvis,
  });

  final String id;
  final OrvisArea area;

  /// What the learner sees, after "Would you like to".
  final String text;

  /// A Material icon (no emoji: their fonts are large on the web).
  final IconData icon;

  /// The ORVIS item it was reworded from (its number on the key page).
  final int orvis;

  /// What the speaker says; [them] when answering for someone else.
  String spoken({bool them = false}) =>
      'Would ${them ? 'they' : 'you'} like to ${text[0].toLowerCase()}'
      '${text.substring(1)}?';
}

/// The five faces, worst to best. "Not sure" is the middle.
class QuizFace {
  const QuizFace(this.value, this.label);

  final int value;
  final String label;
}

const quizFaces = [
  QuizFace(1, 'Not at all'),
  QuizFace(2, 'Not really'),
  QuizFace(3, 'Not sure'),
  QuizFace(4, "I'd like it"),
  QuizFace(5, "I'd love it"),
];

/// Three items per scale, one of each scale in turn so the areas mix.
const quizItems = <QuizItem>[
  QuizItem(
    id: 'lead_group',
    area: OrvisArea.leadership,
    text: 'Lead a group of people',
    icon: Icons.groups_rounded,
    orvis: 9,
  ),
  QuizItem(
    id: 'plan_budget',
    area: OrvisArea.organization,
    text: 'Plan a budget',
    icon: Icons.savings_rounded,
    orvis: 18,
  ),
  QuizItem(
    id: 'care_sick',
    area: OrvisArea.altruism,
    text: 'Look after people who are sick',
    icon: Icons.healing_rounded,
    orvis: 11,
  ),
  QuizItem(
    id: 'paint_draw',
    area: OrvisArea.creativity,
    text: 'Paint or draw',
    icon: Icons.palette_rounded,
    orvis: 92,
  ),
  QuizItem(
    id: 'solve_puzzles',
    area: OrvisArea.analysis,
    text: 'Solve hard puzzles',
    icon: Icons.extension_rounded,
    orvis: 61,
  ),
  QuizItem(
    id: 'fix_cars',
    area: OrvisArea.production,
    text: 'Fix cars or machines',
    icon: Icons.build_rounded,
    orvis: 70,
  ),
  QuizItem(
    id: 'play_sport',
    area: OrvisArea.adventure,
    text: 'Play sports and compete',
    icon: Icons.sports_soccer_rounded,
    orvis: 55,
  ),
  QuizItem(
    id: 'read_books',
    area: OrvisArea.erudition,
    text: 'Read lots of books',
    icon: Icons.menu_book_rounded,
    orvis: 72,
  ),
  QuizItem(
    id: 'persuade',
    area: OrvisArea.leadership,
    text: 'Win people over to an idea',
    icon: Icons.campaign_rounded,
    orvis: 65,
  ),
  QuizItem(
    id: 'keep_records',
    area: OrvisArea.organization,
    text: 'Keep careful records',
    icon: Icons.folder_rounded,
    orvis: 90,
  ),
  QuizItem(
    id: 'help_learn',
    area: OrvisArea.altruism,
    text: 'Help people learn new things',
    icon: Icons.school_rounded,
    orvis: 3,
  ),
  QuizItem(
    id: 'write_songs',
    area: OrvisArea.creativity,
    text: 'Write songs or stories',
    icon: Icons.music_note_rounded,
    orvis: 89,
  ),
  QuizItem(
    id: 'experiment',
    area: OrvisArea.analysis,
    text: 'Do science experiments',
    icon: Icons.science_rounded,
    orvis: 13,
  ),
  QuizItem(
    id: 'woodwork',
    area: OrvisArea.production,
    text: 'Build things out of wood',
    icon: Icons.carpenter_rounded,
    orvis: 54,
  ),
  QuizItem(
    id: 'wild_outdoors',
    area: OrvisArea.adventure,
    text: 'Camp and find your way in the wild',
    icon: Icons.forest_rounded,
    orvis: 23,
  ),
  QuizItem(
    id: 'languages',
    area: OrvisArea.erudition,
    text: 'Learn other languages',
    icon: Icons.translate_rounded,
    orvis: 48,
  ),
  QuizItem(
    id: 'big_decisions',
    area: OrvisArea.leadership,
    text: 'Make decisions that affect many people',
    icon: Icons.gavel_rounded,
    orvis: 86,
  ),
  QuizItem(
    id: 'schedules',
    area: OrvisArea.organization,
    text: 'Make schedules and keep to them',
    icon: Icons.calendar_month_rounded,
    orvis: 58,
  ),
  QuizItem(
    id: 'comfort',
    area: OrvisArea.altruism,
    text: 'Comfort and support people going through a hard time',
    icon: Icons.volunteer_activism_rounded,
    orvis: 75,
  ),
  QuizItem(
    id: 'design_web',
    area: OrvisArea.creativity,
    text: 'Design how a website looks',
    icon: Icons.web_rounded,
    orvis: 85,
  ),
  QuizItem(
    id: 'program',
    area: OrvisArea.analysis,
    text: 'Write a computer program',
    icon: Icons.code_rounded,
    orvis: 69,
  ),
  QuizItem(
    id: 'grow_plants',
    area: OrvisArea.production,
    text: 'Grow plants or flowers',
    icon: Icons.local_florist_rounded,
    orvis: 38,
  ),
  QuizItem(
    id: 'police',
    area: OrvisArea.adventure,
    text: 'Keep people safe, like a police officer',
    icon: Icons.local_police_rounded,
    orvis: 79,
  ),
  QuizItem(
    id: 'translate',
    area: OrvisArea.erudition,
    text: 'Translate for people who speak another language',
    icon: Icons.record_voice_over_rounded,
    orvis: 8,
  ),
];

/// Each ORVIS scale's weight on O*NET's six interest areas (RIASEC). Ours,
/// from the scale descriptions: six scales match one area each; adventure
/// leans realistic, and words and ideas sit between artistic and
/// investigative.
const orvisToRiasec = <OrvisArea, Map<String, double>>{
  OrvisArea.leadership: {'Enterprising': 1},
  OrvisArea.organization: {'Conventional': 1},
  OrvisArea.altruism: {'Social': 1},
  OrvisArea.creativity: {'Artistic': 1},
  OrvisArea.analysis: {'Investigative': 1},
  OrvisArea.production: {'Realistic': 1},
  OrvisArea.adventure: {'Realistic': 0.5},
  OrvisArea.erudition: {'Artistic': 0.5, 'Investigative': 0.5},
};

/// Each scale's interest tiles in the question map, closest first. A tile
/// scores its closest scale in full, the next at 90%, and so on, so
/// "Sports and fitness" comes from adventure, not from caring.
const orvisToTiles = <OrvisArea, List<String>>{
  OrvisArea.leadership: ['money_business', 'community'],
  OrvisArea.organization: ['money_business', 'computers'],
  OrvisArea.altruism: ['caring', 'teaching_kids', 'community'],
  OrvisArea.creativity: ['art_music', 'talking_writing', 'food'],
  OrvisArea.analysis: ['science', 'computers'],
  OrvisArea.production: [
    'build_fix',
    'nature_animals',
    'driving_machines',
    'food',
  ],
  OrvisArea.adventure: ['sports_fitness', 'nature_animals', 'driving_machines'],
  OrvisArea.erudition: ['talking_writing', 'teaching_kids'],
};

/// Above "Not sure" on average: the learner leans towards it.
const quizLikeLine = 3.5;

/// What the answers come to. Built on the device, never stored.
class QuizResult {
  QuizResult(this.answers);

  /// Face values (1 to 5) by item id. Skipped items are left out.
  final Map<String, int> answers;

  int get answered => answers.length;

  /// The mean face for each scale with at least one answer.
  late final Map<OrvisArea, double> areaScores = () {
    final sums = <OrvisArea, (double, int)>{};
    for (final item in quizItems) {
      final v = answers[item.id];
      if (v == null) continue;
      final (sum, n) = sums[item.area] ?? (0.0, 0);
      sums[item.area] = (sum + v, n + 1);
    }
    return {for (final e in sums.entries) e.key: e.value.$1 / e.value.$2};
  }();

  /// The scales the learner leans towards (above [quizLikeLine]), highest
  /// first, at most [limit]. Ties keep the scale order.
  List<OrvisArea> topAreas({int limit = 3}) {
    final liked = [
      for (final a in OrvisArea.values)
        if ((areaScores[a] ?? 0) >= quizLikeLine) a,
    ]..sort((a, b) => areaScores[b]!.compareTo(areaScores[a]!));
    return liked.take(limit).toList();
  }

  /// Nothing came out above "Not sure".
  bool get nothingStoodOut => topAreas().isEmpty;

  /// A score from 1 to 5 for each of O*NET's six interest areas, from the
  /// scales answered. Areas with no answered scale are left out.
  Map<String, double> riasec() {
    final sums = <String, (double, double)>{};
    for (final e in areaScores.entries) {
      for (final w in orvisToRiasec[e.key]!.entries) {
        final (sum, weight) = sums[w.key] ?? (0.0, 0.0);
        sums[w.key] = (sum + e.value * w.value, weight + w.value);
      }
    }
    return {for (final e in sums.entries) e.key: e.value.$1 / e.value.$2};
  }

  /// The interest tiles that fit best, best first, at most [limit]; only
  /// tiles whose score reaches [quizLikeLine]. Ties keep the map's order.
  List<InterestTile> tiles(QuestionMap map, {int limit = 3}) {
    final scores = <String, double>{};
    for (final e in areaScores.entries) {
      final ids = orvisToTiles[e.key]!;
      for (final (i, id) in ids.indexed) {
        final s = e.value * (1 - 0.1 * i);
        if (s > (scores[id] ?? 0)) scores[id] = s;
      }
    }
    final order = [
      for (final t in map.tiles)
        if ((scores[t.id] ?? 0) >= quizLikeLine) t,
    ];
    final index = {for (final (i, t) in map.tiles.indexed) t.id: i};
    order.sort((a, b) {
      final by = scores[b.id]!.compareTo(scores[a.id]!);
      return by != 0 ? by : index[a.id]!.compareTo(index[b.id]!);
    });
    return order.take(limit).toList();
  }

  /// Jobs whose O*NET interest scores fit the areas the learner leans
  /// towards: for each length of training the best fit, quickest first,
  /// then the best fits left (as the interview's job ideas, plan §3.4 B).
  /// Never sorted by pay. Empty when nothing stood out.
  List<OnetJob> jobs(
    OnetJobWords words,
    JobFinderData finder, {
    int limit = 3,
  }) {
    final profile = riasec();
    final weights = [
      for (final area in finder.interestAreas)
        ((profile[area] ?? 0) - 3).clamp(0, 2).toDouble(),
    ];
    final total = weights.fold<double>(0, (a, b) => a + b);
    if (total == 0) return const [];
    double fit(JobFinderEntry e) {
      var sum = 0.0;
      for (var i = 0; i < weights.length && i < e.interests.length; i++) {
        sum += weights[i] * e.interests[i];
      }
      return sum / total;
    }

    final scored =
        [
          for (final j in words.jobs)
            if (finder.byCode[j.code] case final e?) (j, e, fit(e)),
        ]..sort((a, b) {
          final by = b.$3.compareTo(a.$3);
          return by != 0 ? by : a.$1.title.compareTo(b.$1.title);
        });
    const bands = [
      {1, 2},
      {3},
      {4, 5},
    ];
    final picked = <OnetJob>[];
    for (final band in bands) {
      for (final s in scored) {
        if (band.contains(s.$2.zone)) {
          picked.add(s.$1);
          break;
        }
      }
    }
    for (final s in scored) {
      if (picked.length >= limit) break;
      if (!picked.contains(s.$1)) picked.add(s.$1);
    }
    return picked.take(limit).toList();
  }
}

/// The credit line shown with the quiz and its result.
const quizCredit =
    'Based on the Oregon Vocational Interest Scales (ORVIS), public-domain '
    'items from the International Personality Item Pool (ipip.ori.org). '
    'LearningApp chose 24 of the 92 items and reworded them, so this is a '
    'quick guide, not a test.';
