import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/content/content_freshness.dart';
import 'package:learning_pwa/models/goal_finder/deep_dive.dart';
import 'package:learning_pwa/models/goal_finder/job_finder.dart';
import 'package:learning_pwa/models/goal_finder/question_map.dart';
import 'package:learning_pwa/models/learning_target.dart';
import 'package:learning_pwa/models/resume/resume_from_app.dart';
import 'package:learning_pwa/providers/content_freshness_provider.dart';
import 'package:learning_pwa/providers/goal_finder/job_finder_provider.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/providers/resume_from_app_provider.dart';
import 'package:learning_pwa/screens/library/catalog_source.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/content/freshness_label.dart';

/// A big picture answer, the same size as the interview's own (plan §3.3).
class DigPictureCard extends StatelessWidget {
  const DigPictureCard({
    super.key,
    required this.picture,
    required this.label,
    required this.spoken,
    required this.onTap,
    this.detail,
  });

  final String picture;
  final String label;
  final String? detail;
  final String spoken;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: DesignTokens.space2),
      child: Semantics(
        button: true,
        label: spoken,
        excludeSemantics: true,
        child: Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: DesignTokens.space4,
                  vertical: DesignTokens.space3,
                ),
                child: Row(
                  children: [
                    Text(picture, style: const TextStyle(fontSize: 28)),
                    const SizedBox(width: DesignTokens.space3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (detail != null)
                            Text(
                              detail!,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A tile to tap on and off, for "Tap what you got".
class DigPickTile extends StatelessWidget {
  const DigPickTile({
    super.key,
    required this.picture,
    required this.label,
    required this.spoken,
    required this.selected,
    required this.onTap,
    this.detail,
  });

  final String picture;
  final String label;
  final String? detail;
  final String spoken;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: spoken,
      excludeSemantics: true,
      // With a line under the name the tile grows to fit it (big text).
      child: SizedBox(
        width: 160,
        height: detail == null ? 112 : null,
        child: Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          color: selected ? theme.colorScheme.primaryContainer : null,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
            side: BorderSide(
              color: selected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(DesignTokens.space2),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: detail == null
                    ? MainAxisSize.max
                    : MainAxisSize.min,
                children: [
                  Text(picture, style: const TextStyle(fontSize: 30)),
                  const SizedBox(height: DesignTokens.space1),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: detail == null ? null : FontWeight.w600,
                    ),
                  ),
                  if (detail != null)
                    Text(
                      detail!,
                      textAlign: TextAlign.center,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The hand-off's freshness label (plan §4.2): checked on, by whom and
/// against what, and when it's due again. Hidden while freshness labels are
/// off.
ContentFreshness handOffFreshness(HandOff h, DateTime today) =>
    ContentFreshness(
      status: ContentFreshness.statusFor(
        today: today,
        checkedAt: h.checkedOn,
        result: 'confirmed',
        checkBy: h.checkBy,
      ),
      checkBy: h.checkBy,
      lastCheck: FreshnessCheck(
        checkedAt: h.checkedOn,
        checkerKind: h.checkedBy,
        checkerLabel: h.checkerLabel,
        result: 'confirmed',
        sources: [FreshnessSource(title: h.name, url: h.url)],
      ),
    );

/// The hand-off card (plan §4.2): what it is and who runs it, what to do
/// there, what to bring back, and **Go there**, which opens a new tab.
class HandOffCardView extends ConsumerWidget {
  const HandOffCardView({
    super.key,
    required this.handOff,
    required this.onGo,
    required this.onOtherWays,
  });

  final HandOff handOff;
  final VoidCallback onGo;
  final VoidCallback onOtherWays;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final h = handOff;
    final labelsOn = ref.watch(contentFreshnessLabelsEnabledProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Row(
            children: [
              Text(h.picture, style: const TextStyle(fontSize: 32)),
              const SizedBox(width: DesignTokens.space3),
              Expanded(
                child: Text(
                  h.name,
                  key: const Key('handoff-name'),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: DesignTokens.space3),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(DesignTokens.space4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(h.about, key: const Key('handoff-about')),
                const SizedBox(height: DesignTokens.space3),
                _Label('What to do there'),
                for (final (i, step) in h.steps.indexed)
                  Padding(
                    padding: const EdgeInsets.only(top: DesignTokens.space1),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(radius: 12, child: Text('${i + 1}')),
                        const SizedBox(width: DesignTokens.space2),
                        Expanded(child: Text(step)),
                      ],
                    ),
                  ),
                const SizedBox(height: DesignTokens.space3),
                _Label('What to bring back'),
                Text(
                  h.bringBack,
                  key: const Key('handoff-bring-back'),
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (labelsOn) ...[
                  const SizedBox(height: DesignTokens.space2),
                  FreshnessLabel(
                    freshness: handOffFreshness(
                      h,
                      ref.watch(freshnessTodayProvider),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: DesignTokens.space4),
        FilledButton.icon(
          key: const Key('handoff-go'),
          onPressed: onGo,
          icon: const Icon(Icons.open_in_new_rounded),
          label: const Text('Go there'),
        ),
        Padding(
          padding: const EdgeInsets.only(top: DesignTokens.space1),
          child: Text(
            'Opens in a new tab. This page waits for you here.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(height: DesignTokens.space2),
        TextButton(
          key: const Key('handoff-other-ways'),
          onPressed: onOtherWays,
          child: const Text('Other ways to dig in'),
        ),
      ],
    );
  }
}

/// "I'm back: what did you find?" (plan §4.3): the way back that fits the
/// card, plus **I didn't finish** and **It didn't help**. All by tapping or
/// picking: no photos, screenshots, pasted links or typed notes.
class HandOffReturnView extends ConsumerStatefulWidget {
  const HandOffReturnView({
    super.key,
    required this.handOff,
    required this.areaTiles,
    required this.tiles,
    required this.maxPicks,
    required this.onResult,
    required this.onNotFinished,
    required this.onDidNotHelp,
    required this.onOpenAgain,
  });

  final HandOff handOff;
  final List<AreaTile> areaTiles;
  final List<InterestTile> tiles;

  /// How many areas or tiles may be tapped.
  final int maxPicks;
  final ValueChanged<DigResult> onResult;
  final VoidCallback onNotFinished;
  final VoidCallback onDidNotHelp;
  final VoidCallback onOpenAgain;

  @override
  ConsumerState<HandOffReturnView> createState() => _HandOffReturnViewState();
}

class _HandOffReturnViewState extends ConsumerState<HandOffReturnView> {
  /// In the order tapped: the first is the top one.
  final List<String> _picks = [];
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _toggle(String id) => setState(() {
    if (!_picks.remove(id) && _picks.length < widget.maxPicks) _picks.add(id);
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final h = widget.handOff;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            "I'm back: what did you find?",
            key: const Key('handoff-back-heading'),
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: DesignTokens.space1),
        Text(
          'From ${h.name}.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: DesignTokens.space4),
        ..._way(context),
        const SizedBox(height: DesignTokens.space5),
        OutlinedButton(
          key: const Key('handoff-not-finished'),
          onPressed: widget.onNotFinished,
          child: const Text("I didn't finish"),
        ),
        const SizedBox(height: DesignTokens.space2),
        OutlinedButton(
          key: const Key('handoff-did-not-help'),
          onPressed: widget.onDidNotHelp,
          child: const Text("It didn't help"),
        ),
        const SizedBox(height: DesignTokens.space2),
        TextButton.icon(
          key: const Key('handoff-open-again'),
          onPressed: widget.onOpenAgain,
          icon: const Icon(Icons.open_in_new_rounded),
          label: Text('Open ${h.name} again'),
        ),
      ],
    );
  }

  List<Widget> _way(BuildContext context) => switch (widget.handOff.back) {
    HandOffBack.areas => [
      Text(_upTo('Tap your top areas', widget.maxPicks)),
      const SizedBox(height: DesignTokens.space3),
      Wrap(
        spacing: DesignTokens.space2,
        runSpacing: DesignTokens.space2,
        children: [
          for (final a in widget.areaTiles)
            DigPickTile(
              key: Key('handoff-area-${a.id}'),
              picture: a.picture,
              label: a.label,
              detail: a.detail,
              spoken: a.spoken,
              selected: _picks.contains(a.id),
              onTap: () => _toggle(a.id),
            ),
        ],
      ),
      const SizedBox(height: DesignTokens.space4),
      _continue(() => widget.onResult(DigAreas([..._picks]))),
    ],
    HandOffBack.tiles => [
      Text(_upTo('Tap what they liked', widget.maxPicks)),
      const SizedBox(height: DesignTokens.space3),
      Wrap(
        spacing: DesignTokens.space2,
        runSpacing: DesignTokens.space2,
        children: [
          for (final t in widget.tiles)
            DigPickTile(
              key: Key('handoff-tile-${t.id}'),
              picture: t.picture,
              label: t.label,
              spoken: t.spoken,
              selected: _picks.contains(t.id),
              onTap: () => _toggle(t.id),
            ),
        ],
      ),
      const SizedBox(height: DesignTokens.space4),
      _continue(() => widget.onResult(DigTiles([..._picks]))),
    ],
    HandOffBack.job || HandOffBack.goal => [
      Text(
        widget.handOff.back == HandOffBack.job
            ? 'Pick the job you liked from our list.'
            : 'Pick what you found from our list.',
      ),
      const SizedBox(height: DesignTokens.space3),
      Semantics(
        container: true,
        child: TextField(
          key: const Key('handoff-search'),
          controller: _search,
          textInputAction: TextInputAction.search,
          onChanged: (v) => setState(() => _query = v.trim()),
          decoration: InputDecoration(
            labelText: widget.handOff.back == HandOffBack.job
                ? 'Type a job'
                : 'Type its name',
            prefixIcon: const Icon(Icons.search_rounded),
          ),
        ),
      ),
      const SizedBox(height: DesignTokens.space3),
      Semantics(
        container: true,
        child: _query.length < 2
            ? const SizedBox()
            : widget.handOff.back == HandOffBack.job
            ? _JobPicks(
                query: _query,
                onPick: (j) => widget.onResult(DigJob(j.code, j.title)),
              )
            : _GoalPicks(
                query: _query,
                onPick: (t) => widget.onResult(DigGoal(t.id, t.title)),
              ),
      ),
    ],
    HandOffBack.none => [
      FilledButton(
        key: const Key('handoff-carry-on'),
        onPressed: () => widget.onResult(const DigNothing()),
        child: const Text('Carry on'),
      ),
    ],
  };

  static String _upTo(String what, int max) =>
      max <= 1 ? '$what: one.' : '$what: one to $max.';

  Widget _continue(VoidCallback onDone) => FilledButton(
    key: const Key('handoff-continue'),
    onPressed: _picks.isEmpty ? null : onDone,
    child: const Text('Continue'),
  );
}

class _JobPicks extends ConsumerWidget {
  const _JobPicks({required this.query, required this.onPick});

  final String query;
  final ValueChanged<OnetJob> onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final words = ref.watch(onetJobWordsProvider);
    final finder = ref.watch(jobFinderProvider);
    if (words.isLoading || finder.isLoading) return const _Loading();
    final list = words.valueOrNull;
    final matches = list == null
        ? const <JobMatch>[]
        : findJobs(list, finder.valueOrNull, query, limit: 6);
    if (matches.isEmpty) return _nothing(query);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final m in matches)
          Card(
            key: Key('handoff-job-${m.job.code}'),
            child: ListTile(
              leading: const Icon(Icons.work_outline_rounded),
              title: Text(m.job.title),
              subtitle: m.alsoCalled == null
                  ? null
                  : Text('Also called ${m.alsoCalled}'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => onPick(m.job),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: DesignTokens.space2),
          child: Text(
            list!.credit,
            key: const Key('handoff-onet-credit'),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class _GoalPicks extends ConsumerWidget {
  const _GoalPicks({required this.query, required this.onPick});

  final String query;
  final ValueChanged<LearningTarget> onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final targets = ref.watch(
      targetsListProvider((type: null, types: null, search: query)),
    );
    final withContent = ref.watch(targetIdsWithContentProvider).valueOrNull;
    if (targets.isLoading) return const _Loading();
    final goals = (targets.valueOrNull ?? const <LearningTarget>[])
        .where((t) => CatalogSource.trusted.shows(t, userId: null))
        .where((t) => withContent == null || withContent.contains(t.id))
        .take(6)
        .toList();
    if (goals.isEmpty) return _nothing(query);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final g in goals)
          Card(
            key: Key('handoff-goal-${g.id}'),
            child: ListTile(
              title: Text(g.title),
              subtitle: Text(g.targetType.displayName),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => onPick(g),
            ),
          ),
      ],
    );
  }
}

Widget _nothing(String query) => Text(
  'Nothing matches "$query" here yet. Try other words, or tap '
  "It didn't help.",
  key: const Key('handoff-no-match'),
);

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: DesignTokens.space1),
      child: Text(
        text,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(DesignTokens.space4),
    child: Center(child: CircularProgressIndicator()),
  );
}
