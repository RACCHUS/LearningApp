import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/literacy/picture_goal.dart';
import 'package:learning_pwa/models/phonics_item.dart';
import 'package:learning_pwa/models/pre_reader_profile.dart';
import 'package:learning_pwa/providers/goal_finder/goal_finder_provider.dart';
import 'package:learning_pwa/providers/picture_goal_provider.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/screens/literacy/basics_check_screen.dart';
import 'package:learning_pwa/screens/literacy/watch_how_screen.dart';
import 'package:learning_pwa/services/picture_path_sounds/picture_path_sounds.dart';
import 'package:learning_pwa/services/community/field_pilot_service.dart';
import 'package:learning_pwa/services/community/outcome_assessment_service.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/theme/reading_path_colors.dart';
import 'package:learning_pwa/widgets/community/before_after_assessment_widget.dart';
import 'package:learning_pwa/widgets/community/pilot_outcome_dashboard.dart';
import 'package:learning_pwa/widgets/community/pilot_progress_card.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';
import 'package:learning_pwa/widgets/literacy/global_narration_controls.dart';
import 'package:learning_pwa/widgets/literacy/picture_path_speaker.dart';
import 'package:learning_pwa/widgets/literacy/audio_phonics_widget.dart';
import 'package:learning_pwa/widgets/literacy/caseworker_setup_dialog.dart';
import 'package:learning_pwa/widgets/literacy/cvc_blending_widget.dart';
import 'package:learning_pwa/widgets/literacy/first_try_page.dart';
import 'package:learning_pwa/widgets/literacy/karaoke_story_reader_widget.dart';
import 'package:learning_pwa/widgets/literacy/letter_tracing_canvas.dart';
import 'package:learning_pwa/widgets/literacy/oral_diagnostic_widget.dart';
import 'package:learning_pwa/widgets/literacy/personal_id_form_widget.dart';
import 'package:learning_pwa/widgets/literacy/picture_path_feedback.dart';
import 'package:learning_pwa/widgets/literacy/pre_reader_picture_grid_widget.dart';
import 'package:learning_pwa/widgets/literacy/survival_words_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum LiteracyHubSection {
  letters,
  blending,
  survival,
  personalId,
  stories,
  diagnostic,
  topics,
  pilot,
}

/// One big picture on the start screen. [subTab] 1 opens Letters at finger
/// tracing ("Draw"). A tile with a [route] opens that page instead of a
/// section: the learner's goal and "My goal" (FIO-5).
class LiteracyHubTile {
  final String id;
  final LiteracyHubSection section;
  final int subTab;
  final String label;
  final String spokenName;
  final IconData? icon;
  final String? glyph;
  final String? route;

  const LiteracyHubTile({
    required this.id,
    required this.section,
    required this.label,
    required this.spokenName,
    this.subTab = 0,
    this.icon,
    this.glyph,
    this.route,
  });
}

const _letters = LiteracyHubTile(
  id: 'letters',
  section: LiteracyHubSection.letters,
  label: 'Letters',
  spokenName: 'Letters and their sounds.',
  glyph: 'Aa',
);
const _draw = LiteracyHubTile(
  id: 'draw',
  section: LiteracyHubSection.letters,
  subTab: 1,
  label: 'Draw',
  spokenName: 'Draw letters with your finger.',
  icon: Icons.draw_rounded,
);
const _words = LiteracyHubTile(
  id: 'words',
  section: LiteracyHubSection.blending,
  label: 'Words',
  spokenName: 'Put sounds together to make words.',
  glyph: 'c·a·t',
);
const _signs = LiteracyHubTile(
  id: 'signs',
  section: LiteracyHubSection.survival,
  label: 'Signs',
  spokenName: 'Signs you see every day, like exit and stop.',
  icon: Icons.signpost_rounded,
);
const _myName = LiteracyHubTile(
  id: 'my-name',
  section: LiteracyHubSection.personalId,
  label: 'My name',
  spokenName: 'Write your name, address and phone number.',
  icon: Icons.badge_rounded,
);
const _stories = LiteracyHubTile(
  id: 'stories',
  section: LiteracyHubSection.stories,
  label: 'Stories',
  spokenName: 'Short stories, read out loud.',
  icon: Icons.auto_stories_rounded,
);
const _lifeSkills = LiteracyHubTile(
  id: 'life-skills',
  section: LiteracyHubSection.topics,
  label: 'Life skills',
  spokenName: 'Driving, money, health and safety.',
  icon: Icons.directions_car_rounded,
);
const _check = LiteracyHubTile(
  id: 'check',
  section: LiteracyHubSection.diagnostic,
  label: 'Quick check',
  spokenName: 'Three picture questions to find where to start.',
  icon: Icons.flag_rounded,
);

/// The start screen's three pictures and the "More" page, per track
/// (docs/ui/accessibility/non-reader-research.md rule 10): at most three big
/// choices first, everything else one tap away. Every tile is in one of the
/// two lists, so nothing the old chips offered is lost.
const Map<PreReaderTrack, List<LiteracyHubTile>> literacyHubMain = {
  PreReaderTrack.adult: [_letters, _words, _signs],
  PreReaderTrack.youth: [_letters, _draw, _stories],
};
const Map<PreReaderTrack, List<LiteracyHubTile>> literacyHubMore = {
  PreReaderTrack.adult: [_draw, _myName, _stories, _lifeSkills, _check],
  PreReaderTrack.youth: [_words, _signs, _myName, _lifeSkills, _check],
};

/// "My goal" on the More page: opens "What do you want to do?" (figure-it-out
/// plan §13.2, FIO-5). Only for grown-ups, and only while
/// `learning.goal_finder` is on.
const LiteracyHubTile literacyWantTile = LiteracyHubTile(
  id: 'want',
  section: LiteracyHubSection.topics,
  label: PictureGoalWords.tileLabel,
  spokenName: PictureGoalWords.tileSpoken,
  icon: Icons.explore_rounded,
  route: '/literacy/want',
);

/// "The basics" on the More page: opens the basics check (figure-it-out plan
/// §10.2, FIO-11), on both tracks, only while `learning.goal_finder` is on.
const LiteracyHubTile literacyBasicsCheckTile = LiteracyHubTile(
  id: 'basics-check',
  section: LiteracyHubSection.diagnostic,
  label: 'The basics',
  spokenName: 'Pictures and sound: letters, sounds and numbers.',
  icon: Icons.stars_rounded,
  route: BasicsCheckScreen.path,
);

/// The id of the learner's goal on the start screen.
const String literacyGoalTileId = 'goal';

/// A goal from "What do you want to do?" as a start screen picture. It opens
/// the goal's page, or one of the path's own sections ("Help my child" opens
/// Stories).
LiteracyHubTile literacyGoalTile(
  PictureGoal goal, {
  String id = literacyGoalTileId,
}) {
  final hub = _allTiles.where((t) => t.id == goal.hubTile).firstOrNull;
  return LiteracyHubTile(
    id: id,
    section: hub?.section ?? LiteracyHubSection.topics,
    subTab: hub?.subTab ?? 0,
    label: goal.label,
    spokenName: goal.spokenName,
    icon: goal.icon,
    route: goal.route,
  );
}

/// Sections that are the basics (reading, writing, signs, stories): the
/// first step of a goal that needs reading.
const Set<LiteracyHubSection> _basicsSections = {
  LiteracyHubSection.letters,
  LiteracyHubSection.blending,
  LiteracyHubSection.survival,
  LiteracyHubSection.personalId,
  LiteracyHubSection.stories,
};

const List<LiteracyHubTile> _allTiles = [
  _letters,
  _draw,
  _words,
  _signs,
  _myName,
  _stories,
  _lifeSkills,
  _check,
];

/// The pictures path's start screen and its activities
/// (docs/ui/accessibility/non-reader-research.md, "What we propose to build
/// first").
///
/// Start page: three big pictures ("Carry on" first when coming back), then
/// "More". It speaks one short prompt as it opens. The app bar holds the
/// same four things on every page: Home or Back, one "hear it again"
/// speaker, Help, and a helper menu (behind a grown-up check on the child
/// path). Opening an activity swaps the pictures for it; Back returns to the
/// pictures.
///
/// Feedback (research rules 17–19, 36): whatever is being spoken about
/// lights up; every tap makes a small sound; after a quiet spell the page
/// says its instruction again (see [RepromptTiming]); and the very first
/// picture a learner opens starts with [FirstTryPage], a tap that can't go
/// wrong.
class FoundationalLiteracyScreen extends ConsumerStatefulWidget {
  final LiteracyHubSection? initialSection;
  final FieldPilotService? pilotService;
  final OutcomeAssessmentService? outcomeService;

  /// A picture to open as the screen arrives, as if tapped:
  /// [openBasics] or [literacyGoalTileId] (from "the basics first, then
  /// your goal", FIO-5). The first try still comes first.
  final String? openTile;

  const FoundationalLiteracyScreen({
    super.key,
    this.initialSection,
    this.pilotService,
    this.outcomeService,
    this.openTile,
  });

  /// [openTile]: the basics picture (Carry on, or Letters).
  static const String openBasics = 'basics';

  static const String lastTileKey = 'pre_reader_last_tile';

  /// Set once a learner on [track] has done the first try (rule 36).
  static String firstTryDoneKey(PreReaderTrack track) =>
      'pre_reader_first_try_done_${track.name}';

  static const String startPrompt = 'Pick what to learn. Tap a picture.';
  static const String startPromptYouth = 'Pick a game. Tap a picture.';
  static const String carryOnPrompt =
      'To carry on, tap the big picture. '
      'To pick something else, tap another picture.';

  @override
  ConsumerState<FoundationalLiteracyScreen> createState() =>
      _FoundationalLiteracyScreenState();
}

class _FoundationalLiteracyScreenState
    extends ConsumerState<FoundationalLiteracyScreen>
    with SingleTickerProviderStateMixin, SpokenHighlight {
  late final FieldPilotService _pilotService;
  late final OutcomeAssessmentService _outcomeService;
  late final AnimationController _pulse;

  /// Null on the picture pages.
  LiteracyHubSection? _activeSection;
  bool _showMore = false;
  LiteracyHubTile? _carryOn;
  int _activeItemIndex = 0;
  int _activeLetterSubTab = 0; // 0: sounds and pictures, 1: finger tracing

  /// Tracks whose first try is done. Until storage answers, every track
  /// counts as done, so a slow read never pops it up mid-way.
  Set<PreReaderTrack> _firstTryDone = PreReaderTrack.values.toSet();

  /// The picture opened while the first try shows in front of it.
  LiteracyHubTile? _firstTryFor;
  bool _firstTrySucceeded = false;

  // Ids for what lights up while it is spoken (rule 17).
  static const String _allPictures = 'pictures';
  static const String _firstTryPicture = 'first-try';
  static const String _firstTryPromise = 'first-try-promise';
  static const String _letterWord = 'letter';

  @override
  void initState() {
    super.initState();
    _pilotService = widget.pilotService ?? FieldPilotService();
    _outcomeService = widget.outcomeService ?? OutcomeAssessmentService();
    _activeSection = widget.initialSection;
    // The speaker pulses as a page opens: a visual pointer that still works
    // when sound is off or the browser blocked it (rules 22–23).
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    // The prompt names the goal (FIO-5), so it waits for it to be read.
    final loaded = Future.wait([
      _loadCarryOn(),
      _loadFirstTry(),
      ref.read(pictureGoalStoreProvider.notifier).loaded,
    ]);
    final opening = widget.openTile != null && widget.initialSection == null;
    if (opening) loaded.then((_) => _openOnArrival());
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      _pulse.forward(from: 0);
      // A picture opening on arrival speaks its own page instead.
      if (opening) return;
      await loaded;
      if (mounted && ref.read(preReaderProvider).autoSpeakScreens) {
        _announce();
      }
    });
  }

  /// Opens [FoundationalLiteracyScreen.openTile] once the saved place and
  /// the first try are known.
  void _openOnArrival() {
    if (!mounted) return;
    _openPicture(widget.openTile);
  }

  /// Opens the basics or the goal: on arrival, or as "What do you want to
  /// do?" answers when it closes over this page.
  void _openPicture(String? id) {
    final goal = ref.read(activePictureGoalProvider);
    final tile = switch (id) {
      FoundationalLiteracyScreen.openBasics => _basicsTile,
      literacyGoalTileId => goal == null ? null : literacyGoalTile(goal),
      _ => null,
    };
    if (tile == null) {
      if (ref.read(preReaderProvider).autoSpeakScreens) _announce();
      return;
    }
    _openTile(tile);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _loadCarryOn() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final id = prefs.getString(FoundationalLiteracyScreen.lastTileKey);
      final tile = _allTiles.where((t) => t.id == id).firstOrNull;
      if (mounted && tile != null) setState(() => _carryOn = tile);
    } catch (_) {
      // No saved place; the start page shows Letters first.
    }
  }

  Future<void> _loadFirstTry() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final done = {
        for (final track in PreReaderTrack.values)
          if (prefs.getBool(
                FoundationalLiteracyScreen.firstTryDoneKey(track),
              ) ??
              false)
            track,
      };
      if (mounted) setState(() => _firstTryDone = done);
    } catch (_) {
      // No storage: skip the first try rather than show it every time.
    }
  }

  Future<void> _saveFirstTryDone(PreReaderTrack track) async {
    setState(() => _firstTryDone = {..._firstTryDone, track});
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(
        FoundationalLiteracyScreen.firstTryDoneKey(track),
        true,
      );
    } catch (_) {}
  }

  Future<void> _saveCarryOn(LiteracyHubTile tile) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(FoundationalLiteracyScreen.lastTileKey, tile.id);
    } catch (_) {}
  }

  PreReaderTrack get _track => ref.read(preReaderProvider).track;

  /// The grown-up's goal from "What do you want to do?", while
  /// `learning.goal_finder` is on (FIO-5).
  PictureGoal? get _goal => ref.read(activePictureGoalProvider);

  /// The basics step of a goal: "Carry on" when that is one of the basics,
  /// otherwise Letters.
  LiteracyHubTile get _basicsTile {
    final carryOn = _carryOn;
    return carryOn != null && _basicsSections.contains(carryOn.section)
        ? carryOn
        : _letters;
  }

  /// The start page's pictures: "Carry on" (if any) and then the track's
  /// main pictures without it, three in all. With a goal (FIO-5): the
  /// basics, then the goal (the goal first when it works without reading),
  /// then one more.
  List<LiteracyHubTile> _startTiles(PreReaderTrack track, PictureGoal? goal) {
    final main = literacyHubMain[track]!;
    final carryOn = _carryOn;
    if (goal != null) {
      final basics = _basicsTile;
      final goalTile = literacyGoalTile(goal);
      return [
        if (goal.worksWithoutReading) ...[goalTile, basics],
        if (!goal.worksWithoutReading) ...[basics, goalTile],
        main.firstWhere((t) => t.id != basics.id),
      ];
    }
    if (carryOn == null) return main;
    return [carryOn, ...main.where((t) => t.id != carryOn.id)].take(3).toList();
  }

  /// Everything not on the start page, with "My goal" first while it is
  /// offered.
  List<LiteracyHubTile> _moreTiles(PreReaderTrack track, PictureGoal? goal) {
    final shown = _startTiles(track, goal).map((t) => t.id).toSet();
    return [
      if (ref.read(pictureGoalsOfferedProvider)) literacyWantTile,
      if (ref.read(goalFinderEnabledProvider)) literacyBasicsCheckTile,
      ..._allTiles.where((t) => !shown.contains(t.id)),
    ];
  }

  /// Whether the start page's first picture is "Carry on".
  bool _firstIsCarryOn(PictureGoal? goal) =>
      _carryOn != null && _startTiles(_track, goal).first.id == _carryOn!.id;

  /// One short instruction per page, action last, in one pattern
  /// (rules 15–16).
  String _currentInstruction() {
    if (_firstTryFor != null) {
      return _firstTrySucceeded
          ? FirstTryPage.success(_track)
          : FirstTryPage.prompt(_track);
    }
    final section = _activeSection;
    if (section == null) {
      if (_showMore) return FoundationalLiteracyScreen.startPrompt;
      final goal = _goal;
      if (goal != null) return PictureGoalWords.startScreen(goal);
      if (_carryOn != null) return FoundationalLiteracyScreen.carryOnPrompt;
      return _track == PreReaderTrack.youth
          ? FoundationalLiteracyScreen.startPromptYouth
          : FoundationalLiteracyScreen.startPrompt;
    }
    switch (section) {
      case LiteracyHubSection.letters:
        final letter = foundationalPhonicsCatalog[_activeItemIndex].letter;
        return _activeLetterSubTab == 0
            ? 'Letter $letter. Listen to the sound, '
                  'then tap the picture that starts with it.'
            : 'Letter $letter. To write it, follow the dot with your finger.';
      case LiteracyHubSection.blending:
        return 'Words. Tap each sound to hear it, '
            'then put the sounds together.';
      case LiteracyHubSection.survival:
        return 'Signs. To hear what a sign says, tap it.';
      case LiteracyHubSection.personalId:
        return 'My name. Practice writing your name, address and phone number.';
      case LiteracyHubSection.stories:
        return 'Stories. To hear a line, tap the play button.';
      case LiteracyHubSection.diagnostic:
        return 'Quick check. Answer three picture questions '
            'to find where to start.';
      case LiteracyHubSection.topics:
        return 'Life skills. To learn about driving, money, health or safety, '
            'tap a picture.';
      case LiteracyHubSection.pilot:
        return 'Field pilot. Practice and see how much you have learned.';
    }
  }

  /// What lights up while the page's instruction is spoken: the thing it
  /// tells the learner to tap.
  String _instructionTarget() {
    if (_firstTryFor != null) return _firstTryPicture;
    if (_activeSection != null) return 'instruction';
    if (!_showMore) {
      final goal = _goal;
      if (_firstIsCarryOn(goal)) return 'carry-on';
      if (goal != null) return 'tile-${_startTiles(_track, goal).first.id}';
    }
    return _allPictures;
  }

  void _announce() =>
      speakHighlighted(_instructionTarget(), _currentInstruction());

  PicturePathSounds get _sounds => ref.read(picturePathSoundsProvider);

  /// Rule 19: after a quiet spell, point again. With "speak by itself" off
  /// it only shows (the speaker pulses and the pictures light up).
  void _reprompt() {
    _pulse.forward(from: 0);
    if (ref.read(preReaderProvider).autoSpeakScreens) {
      _announce();
    } else {
      flashHighlight(_instructionTarget());
    }
  }

  /// The re-prompt waits longer on the picture pages and for grown-ups, and
  /// stays out of the name-and-address form, where people type.
  bool get _repromptEnabled =>
      _activeSection != LiteracyHubSection.personalId &&
      _activeSection != LiteracyHubSection.pilot;

  /// The letter activities (sounds and tracing) speak their own prompt as
  /// they open and when the letter changes; speaking ours too would cut it
  /// off. "Hear this again" still says ours.
  bool get _activitySpeaksItself =>
      _firstTryFor == null && _activeSection == LiteracyHubSection.letters;

  void _afterPageChange() {
    _pulse.forward(from: 0);
    if (ref.read(preReaderProvider).autoSpeakScreens &&
        !_activitySpeaksItself) {
      _announce();
    }
  }

  void _openTile(LiteracyHubTile tile) {
    _sounds.tap();
    // The goal and "My goal" open other pages: they are never "Carry on".
    if (tile.route == null && tile.id != literacyGoalTileId) {
      _saveCarryOn(tile);
      _carryOn = tile;
    }
    // "My goal" only asks a question: the first try waits for the first
    // activity it leads to.
    if (!_firstTryDone.contains(_track) && tile.id != literacyWantTile.id) {
      // Rule 36: the very first thing is a sure success.
      setState(() {
        _firstTryFor = tile;
        _firstTrySucceeded = false;
      });
      _afterPageChange();
      return;
    }
    _enterTile(tile);
  }

  void _enterTile(LiteracyHubTile tile) {
    final route = tile.route;
    if (route != null) {
      _push(route);
      return;
    }
    setState(() {
      _activeSection = tile.section;
      if (tile.section == LiteracyHubSection.letters) {
        _activeLetterSubTab = tile.subTab;
      }
    });
    _afterPageChange();
  }

  Future<void> _push(String route) async {
    final open = await context.push<String>(route);
    if (!mounted || open == null) return;
    setState(() {
      _showMore = false;
      _activeSection = null;
    });
    _openPicture(open);
  }

  void _firstTryTapped() {
    if (_firstTrySucceeded) {
      _sounds.tap();
    } else {
      _sounds.right();
      setState(() => _firstTrySucceeded = true);
    }
    speakHighlighted(_firstTryPicture, FirstTryPage.success(_track));
  }

  void _finishFirstTry() {
    final tile = _firstTryFor;
    if (tile == null) return;
    _sounds.tap();
    _saveFirstTryDone(_track);
    setState(() => _firstTryFor = null);
    _enterTile(tile);
  }

  void _back() {
    _sounds.tap();
    setState(() {
      if (_firstTryFor != null) {
        _firstTryFor = null;
      } else if (_activeSection != null) {
        _activeSection = null;
      } else {
        _showMore = false;
      }
    });
    _afterPageChange();
  }

  void _showMorePage() {
    _sounds.tap();
    setState(() => _showMore = true);
    _afterPageChange();
  }

  Future<void> _openHelperMenu() async {
    _sounds.tap();
    if (_track == PreReaderTrack.youth) {
      final ok = await GrownUpGate.check(context, ref);
      if (!ok || !mounted) return;
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      // Sized to its items: with the goal's item it is taller than the
      // default half screen on a small phone.
      isScrollControlled: true,
      builder: (sheetContext) => Consumer(
        builder: (context, ref, _) {
          final autoSpeak = ref.watch(preReaderProvider).autoSpeakScreens;
          return SafeArea(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    key: const Key('literacy-watch-how'),
                    leading: const Icon(Icons.smart_display_rounded),
                    title: const Text(WatchHowScreen.label),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      context.push(WatchHowScreen.pathFor(_track));
                    },
                  ),
                  ListTile(
                    key: const Key('literacy-change-who'),
                    leading: const Icon(Icons.people_alt_rounded),
                    title: const Text('Change who is learning'),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      context.push('/literacy/who');
                    },
                  ),
                  SwitchListTile(
                    key: const Key('literacy-auto-speak'),
                    secondary: const Icon(Icons.record_voice_over_rounded),
                    title: const Text('Speak each screen by itself'),
                    value: autoSpeak,
                    onChanged: (_) =>
                        ref.read(preReaderProvider.notifier).toggleAutoSpeak(),
                  ),
                  if (ref.watch(activePictureGoalProvider) != null)
                    ListTile(
                      key: const Key('literacy-remove-goal'),
                      leading: const Icon(Icons.flag_outlined),
                      title: const Text(PictureGoalWords.remove),
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        ref.read(pictureGoalStoreProvider.notifier).clear();
                      },
                    ),
                  ListTile(
                    key: const Key('literacy-caseworker-btn'),
                    leading: const Icon(Icons.admin_panel_settings_outlined),
                    title: const Text('Helper setup (shared device)'),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      CaseworkerSetupDialog.show(context);
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(preReaderProvider);
    final goal = ref.watch(activePictureGoalProvider);
    ref.watch(pictureGoalsOfferedProvider);
    final firstTry = _firstTryFor;
    final onPictures = _activeSection == null && firstTry == null;
    final onStartPage = onPictures && !_showMore;

    return HidesGlobalNarrationControls(
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: onStartPage
              ? IconButton(
                  key: const Key('literacy-home'),
                  tooltip: 'Back to Learn',
                  iconSize: 28,
                  icon: const Icon(Icons.home_rounded),
                  onPressed: () {
                    _sounds.tap();
                    context.go('/learn');
                  },
                )
              : IconButton(
                  key: const Key('literacy-back'),
                  tooltip: 'Back to the pictures',
                  iconSize: 28,
                  icon: const Icon(Icons.arrow_back_rounded),
                  onPressed: _back,
                ),
          actions: [
            ScaleTransition(
              scale: TweenSequence<double>([
                TweenSequenceItem(tween: Tween(begin: 1, end: 1.18), weight: 1),
                TweenSequenceItem(tween: Tween(begin: 1.18, end: 1), weight: 1),
                TweenSequenceItem(tween: Tween(begin: 1, end: 1.18), weight: 1),
                TweenSequenceItem(tween: Tween(begin: 1.18, end: 1), weight: 1),
              ]).animate(_pulse),
              child: PicturePathSpeaker(
                key: const Key('literacy-hear-again'),
                filled: true,
                onHearAgain: _announce,
              ),
            ),
            const HelpAction(),
            IconButton(
              key: const Key('literacy-helper-menu'),
              tooltip: 'Helper settings',
              icon: const Icon(Icons.more_vert_rounded),
              onPressed: _openHelperMenu,
            ),
            const SizedBox(width: DesignTokens.space1),
          ],
        ),
        body: IdleReprompt(
          timing: RepromptTiming.of(profile.track, inActivity: !onPictures),
          enabled: _repromptEnabled,
          page: (
            _activeSection,
            _showMore,
            _activeItemIndex,
            _activeLetterSubTab,
            firstTry?.id,
          ),
          onReprompt: _reprompt,
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: firstTry != null
                    ? FirstTryPage(
                        key: const ValueKey('first-try'),
                        track: profile.track,
                        done: _firstTrySucceeded,
                        glowPicture: spokenTarget == _firstTryPicture,
                        glowPromise: spokenTarget == _firstTryPromise,
                        onPicture: _firstTryTapped,
                        onPromise: () {
                          _sounds.tap();
                          speakHighlighted(
                            _firstTryPromise,
                            FirstTryPage.promise,
                          );
                        },
                        onGoOn: _finishFirstTry,
                      )
                    : onPictures
                    ? LiteracyPicturePage(
                        key: ValueKey(_showMore ? 'more' : 'start'),
                        tiles: _showMore
                            ? _moreTiles(profile.track, goal)
                            : _startTiles(profile.track, goal),
                        firstIsCarryOn: !_showMore && _firstIsCarryOn(goal),
                        // The basics and the goal are steps 1 and 2.
                        numbered: !_showMore && goal != null,
                        youth: profile.track == PreReaderTrack.youth,
                        onOpen: _openTile,
                        onMore: _showMore ? null : _showMorePage,
                        glowing: (target) =>
                            spokenTarget == _allPictures ||
                            spokenTarget == target,
                        onSpeakTile: (target, spoken) {
                          _sounds.tap();
                          speakHighlighted(target, spoken);
                        },
                      )
                    : ListView(
                        padding: const EdgeInsets.all(DesignTokens.space4),
                        children: _sectionContent(context),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _sectionContent(BuildContext context) {
    final activeItem = foundationalPhonicsCatalog[_activeItemIndex];
    switch (_activeSection!) {
      case LiteracyHubSection.letters:
        return [
          _LetterStepper(
            letter: activeItem.letter,
            glow: spokenTarget == _letterWord,
            onSpeakLetter: () {
              _sounds.tap();
              speakHighlighted(_letterWord, 'Letter ${activeItem.letter}.');
            },
            canGoBack: _activeItemIndex > 0,
            canGoForward:
                _activeItemIndex < foundationalPhonicsCatalog.length - 1,
            onStep: (delta) {
              _sounds.tap();
              setState(() => _activeItemIndex += delta);
              if (!_activitySpeaksItself) _announce();
            },
          ),
          const SizedBox(height: DesignTokens.space3),
          _LetterModeToggle(
            selected: _activeLetterSubTab,
            onSelected: (mode) {
              _sounds.tap();
              setState(() => _activeLetterSubTab = mode);
            },
          ),
          const SizedBox(height: DesignTokens.space4),
          if (_activeLetterSubTab == 0)
            AudioPhonicsWidget(
              key: ValueKey('phonics-${activeItem.letter}'),
              item: activeItem,
              onCompleted: () {
                if (_activeItemIndex < foundationalPhonicsCatalog.length - 1) {
                  final completedIndex = _activeItemIndex;
                  Future.delayed(const Duration(seconds: 2), () {
                    // Never jump the learner to a different letter after
                    // they have switched activity or made another choice.
                    if (!mounted ||
                        _activeSection != LiteracyHubSection.letters ||
                        _activeLetterSubTab != 0 ||
                        _activeItemIndex != completedIndex) {
                      return;
                    }
                    setState(() => _activeItemIndex++);
                  });
                }
              },
            )
          else
            LetterTracingCanvas(
              key: ValueKey('tracing-${activeItem.letter}'),
              letter: activeItem.letter,
            ),
        ];
      case LiteracyHubSection.blending:
        return const [CvcBlendingWidget()];
      case LiteracyHubSection.survival:
        return const [SurvivalWordsWidget()];
      case LiteracyHubSection.personalId:
        return const [PersonalIdFormWidget()];
      case LiteracyHubSection.stories:
        return const [KaraokeStoryReaderWidget()];
      case LiteracyHubSection.diagnostic:
        return const [OralDiagnosticWidget()];
      case LiteracyHubSection.topics:
        return const [PreReaderPictureGridWidget()];
      case LiteracyHubSection.pilot:
        // No picture leads here: it is a tool for running a pilot, not a
        // lesson (PARKED_FEATURES.md). Only `?section=` links open it.
        return [
          PilotProgressCard(
            cohort: _pilotService.getAvailableCohorts().first,
            onContinueSession: () async {
              await _pilotService.startSession(
                participantId: 'learner_pilot_active',
                cohortId: _pilotService.getAvailableCohorts().first.id,
              );
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Pilot session started. Audio guidance on.'),
                  ),
                );
              }
            },
            onTakeAssessment: () {},
          ),
          const SizedBox(height: DesignTokens.space3),
          BeforeAfterAssessmentWidget(
            assessmentService: _outcomeService,
            participantId: 'learner_pilot_active',
            cohortId: _pilotService.getAvailableCohorts().first.id,
            topic: 'Florida Road Signs & Right-of-Way Rules',
          ),
          const SizedBox(height: DesignTokens.space3),
          PilotOutcomeDashboard(assessmentService: _outcomeService),
        ];
    }
  }
}

/// A page of big pictures with nothing to scroll on a phone: up to three
/// tiles (the first one wide) and a "More" button, or the "More" page.
/// Public so the "Watch how" demo can show the real start page.
class LiteracyPicturePage extends StatelessWidget {
  final List<LiteracyHubTile> tiles;
  final bool firstIsCarryOn;
  final bool youth;
  final ValueChanged<LiteracyHubTile> onOpen;
  final VoidCallback? onMore;

  /// Shows "1" and "2" on the first two pictures: the steps of a goal.
  final bool numbered;

  /// Says [spoken] about the tile whose glow id is the first argument.
  final void Function(String target, String spoken) onSpeakTile;

  /// Whether the tile with this glow id is lit up.
  final bool Function(String target) glowing;

  const LiteracyPicturePage({
    super.key,
    required this.tiles,
    required this.firstIsCarryOn,
    required this.youth,
    required this.onOpen,
    required this.onMore,
    required this.onSpeakTile,
    required this.glowing,
    this.numbered = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ReadingPathColors.of(context);

    Widget tile(LiteracyHubTile t, {bool carryOn = false}) {
      final index = tiles.indexOf(t);
      final target = carryOn ? 'carry-on' : 'tile-${t.id}';
      return PicturePathGlow(
        key: Key('literacy-glow-${carryOn ? 'carry-on' : t.id}'),
        on: glowing(target),
        borderRadius: BorderRadius.circular(DesignTokens.radiusXl),
        child: _HubTileButton(
          key: Key(
            carryOn ? 'literacy-tile-carry-on' : 'literacy-tile-${t.id}',
          ),
          tile: t,
          carryOn: carryOn,
          step: numbered && index >= 0 && index < 2 ? index + 1 : null,
          colors: colors,
          big: youth,
          onTap: () => onOpen(t),
          onSpeak: () => onSpeakTile(
            target,
            carryOn ? 'Carry on. ${t.spokenName}' : t.spokenName,
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = DesignTokens.space3;
        final rows = <Widget>[];
        if (onMore != null && tiles.isNotEmpty) {
          // Start page: one wide picture, then two side by side.
          rows.add(
            Expanded(
              flex: 5,
              child: tile(tiles.first, carryOn: firstIsCarryOn),
            ),
          );
          if (tiles.length > 1) {
            rows.add(const SizedBox(height: gap));
            rows.add(
              Expanded(
                flex: 4,
                child: Row(
                  children: [
                    for (var i = 1; i < tiles.length; i++) ...[
                      if (i > 1) const SizedBox(width: gap),
                      Expanded(child: tile(tiles[i])),
                    ],
                  ],
                ),
              ),
            );
          }
          rows.add(const SizedBox(height: gap));
          rows.add(
            SizedBox(
              height: 64,
              child: OutlinedButton.icon(
                key: const Key('literacy-more'),
                onPressed: onMore,
                icon: const Icon(Icons.apps_rounded, size: 30),
                label: const Text('More'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.text,
                  side: BorderSide(color: colors.border, width: 1.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          );
        } else {
          // "More" page: pairs of pictures.
          for (var i = 0; i < tiles.length; i += 2) {
            if (i > 0) rows.add(const SizedBox(height: gap));
            rows.add(
              Expanded(
                child: Row(
                  children: [
                    Expanded(child: tile(tiles[i])),
                    const SizedBox(width: gap),
                    Expanded(
                      child: i + 1 < tiles.length
                          ? tile(tiles[i + 1])
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            );
          }
        }
        return Padding(
          padding: const EdgeInsets.all(DesignTokens.space4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: rows,
          ),
        );
      },
    );
  }
}

class _HubTileButton extends StatelessWidget {
  final LiteracyHubTile tile;
  final bool carryOn;

  /// The step number in the top corner (FIO-5), or null.
  final int? step;
  final bool big;
  final ReadingPathColors colors;
  final VoidCallback onTap;
  final VoidCallback onSpeak;

  const _HubTileButton({
    super.key,
    required this.tile,
    required this.carryOn,
    this.step,
    required this.big,
    required this.colors,
    required this.onTap,
    required this.onSpeak,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pictureSize = big ? 64.0 : 52.0;
    final picture = tile.glyph != null
        ? Text(
            tile.glyph!,
            maxLines: 1,
            style: TextStyle(
              fontFamily: 'Georgia',
              fontFamilyFallback: const ['serif'],
              fontSize: pictureSize * (tile.glyph!.length > 2 ? 0.62 : 0.9),
              fontWeight: FontWeight.w800,
              color: colors.text,
            ),
          )
        : Icon(tile.icon, size: pictureSize, color: colors.text);

    return Material(
      color: colors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(DesignTokens.radiusXl),
        side: BorderSide(color: colors.border, width: 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: Semantics(
              container: true,
              button: true,
              label: carryOn ? 'Carry on: ${tile.label}' : tile.label,
              excludeSemantics: true,
              onTap: onTap,
              child: InkWell(
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.all(DesignTokens.space2),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (carryOn) ...[
                                Icon(
                                  Icons.play_circle_rounded,
                                  size: pictureSize,
                                  color: colors.text,
                                ),
                                const SizedBox(width: DesignTokens.space2),
                              ],
                              picture,
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: DesignTokens.space1),
                      // A short label for helpers and people who read a
                      // little; never the only way to know the tile.
                      Text(
                        carryOn ? 'Carry on' : tile.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: colors.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (step != null)
            Positioned(
              top: DesignTokens.space2,
              left: DesignTokens.space2,
              child: PicturePathStepNumber(step: step!, colors: colors),
            ),
          Positioned(
            top: 0,
            right: 0,
            child: IconButton(
              key: Key('literacy-tile-speak-${carryOn ? 'carry-on' : tile.id}'),
              tooltip: 'Hear what this is',
              color: colors.text,
              icon: const Icon(Icons.volume_up_rounded),
              onPressed: onSpeak,
            ),
          ),
        ],
      ),
    );
  }
}

/// A step number in a round badge ("1", "2"): the order of a goal's steps
/// (FIO-5). Numbers need no reading (research rule 25).
class PicturePathStepNumber extends StatelessWidget {
  final int step;
  final ReadingPathColors colors;

  /// On a filled picture: light badge, dark number.
  final bool inverted;

  const PicturePathStepNumber({
    super.key,
    required this.step,
    required this.colors,
    this.inverted = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      key: Key('literacy-step-$step'),
      width: 32,
      height: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: inverted ? colors.onButton : colors.button,
        shape: BoxShape.circle,
      ),
      child: Text(
        '$step',
        style: TextStyle(
          color: inverted ? colors.button : colors.onButton,
          fontSize: 18,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// The current letter with big back and next arrows, instead of an A–Z strip
/// that runs off the side of the screen (rule 12).
class _LetterStepper extends StatelessWidget {
  final String letter;
  final bool canGoBack;
  final bool canGoForward;
  final ValueChanged<int> onStep;

  /// The letter speaks when touched, and lights up while it does (rule 17).
  final bool glow;
  final VoidCallback onSpeakLetter;

  const _LetterStepper({
    required this.letter,
    required this.glow,
    required this.onSpeakLetter,
    required this.canGoBack,
    required this.canGoForward,
    required this.onStep,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ReadingPathColors.of(context);
    final arrowStyle = IconButton.styleFrom(
      minimumSize: const Size(64, 64),
      foregroundColor: colors.text,
      side: BorderSide(color: colors.border, width: 1.5),
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton.outlined(
          key: const Key('literacy-letter-previous'),
          tooltip: 'Letter before',
          iconSize: 34,
          style: arrowStyle,
          onPressed: canGoBack ? () => onStep(-1) : null,
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        const SizedBox(width: DesignTokens.space2),
        PicturePathGlow(
          on: glow,
          borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
          child: InkWell(
            key: const Key('literacy-speak-letter'),
            borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
            onTap: onSpeakLetter,
            child: SizedBox(
              width: 112,
              height: 72,
              child: Center(
                child: Text(
                  '$letter${letter.toLowerCase()}',
                  key: const Key('literacy-current-letter'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Georgia',
                    fontFamilyFallback: const ['serif'],
                    fontSize: 52,
                    fontWeight: FontWeight.w800,
                    color: colors.text,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: DesignTokens.space2),
        IconButton.outlined(
          key: const Key('literacy-letter-next'),
          tooltip: 'Next letter',
          iconSize: 34,
          style: arrowStyle,
          onPressed: canGoForward ? () => onStep(1) : null,
          icon: const Icon(Icons.arrow_forward_rounded),
        ),
      ],
    );
  }
}

/// Two picture buttons: hear the sound (ear) or write it (pencil).
class _LetterModeToggle extends StatelessWidget {
  final int selected;
  final ValueChanged<int> onSelected;

  const _LetterModeToggle({required this.selected, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    final colors = ReadingPathColors.of(context);
    Widget mode(int value, IconData icon, String label, Key key) {
      final on = selected == value;
      return Expanded(
        child: SizedBox(
          height: 64,
          child: Semantics(
            selected: on,
            child: OutlinedButton.icon(
              key: key,
              onPressed: () => onSelected(value),
              icon: Icon(icon, size: 30),
              label: Text(label),
              style: OutlinedButton.styleFrom(
                backgroundColor: on ? colors.button : null,
                foregroundColor: on ? colors.onButton : colors.text,
                side: BorderSide(color: colors.border, width: on ? 2 : 1.5),
                textStyle: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        mode(
          0,
          Icons.hearing_rounded,
          'Sounds',
          const Key('literacy-mode-sounds'),
        ),
        const SizedBox(width: DesignTokens.space3),
        mode(1, Icons.draw_rounded, 'Write', const Key('literacy-mode-write')),
      ],
    );
  }
}

/// Keeps a child out of grown-up settings (research rule 34): it says "Ask a
/// grown-up to help" and asks for a number written in words, which needs
/// reading. A simple sum would not stop a six-year-old.
class GrownUpGate extends ConsumerStatefulWidget {
  final int answer;

  const GrownUpGate({super.key, required this.answer});

  static const List<String> _tens = [
    '',
    '',
    'twenty',
    'thirty',
    'forty',
    'fifty',
    'sixty',
    'seventy',
    'eighty',
    'ninety',
  ];
  static const List<String> _ones = [
    '',
    'one',
    'two',
    'three',
    'four',
    'five',
    'six',
    'seven',
    'eight',
    'nine',
  ];

  /// 21–99 in words, avoiding round tens ("forty-seven").
  static String words(int n) => '${_tens[n ~/ 10]}-${_ones[n % 10]}';

  static Future<bool> check(
    BuildContext context,
    WidgetRef ref, {
    Random? random,
  }) async {
    final rng = random ?? Random();
    var n = 21 + rng.nextInt(79);
    if (n % 10 == 0) n += 1;
    ref
        .read(preReaderProvider.notifier)
        .speak('These settings are for grown-ups. Ask a grown-up to help.');
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => GrownUpGate(answer: n),
    );
    return ok ?? false;
  }

  @override
  ConsumerState<GrownUpGate> createState() => _GrownUpGateState();
}

class _GrownUpGateState extends ConsumerState<GrownUpGate> {
  final _controller = TextEditingController();
  bool _wrong = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (int.tryParse(_controller.text.trim()) == widget.answer) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _wrong = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const Key('grown-up-gate'),
      title: const Text('For grown-ups'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Type this number in digits: ${GrownUpGate.words(widget.answer)}',
          ),
          const SizedBox(height: DesignTokens.space3),
          TextField(
            key: const Key('grown-up-gate-input'),
            controller: _controller,
            keyboardType: TextInputType.number,
            autofocus: true,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'Number',
              errorText: _wrong ? 'That is not the number.' : null,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('grown-up-gate-ok'),
          onPressed: _submit,
          child: const Text('OK'),
        ),
      ],
    );
  }
}
