import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/resume/resume.dart';
import 'package:learning_pwa/models/resume/resume_from_app.dart';
import 'package:learning_pwa/models/resume/resume_texts.dart';
import 'package:learning_pwa/providers/resume_from_app_provider.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:url_launcher/url_launcher.dart';

/// NS-4 cards in the résumé builder, shown only while
/// `learning.resume_from_app` is on. Each one only suggests: nothing is put
/// on the résumé until the learner taps it, and everything stays on the
/// device.

class _Panel extends StatelessWidget {
  const _Panel({
    required this.id,
    required this.icon,
    required this.title,
    required this.intro,
    required this.children,
  });

  /// The card's key; its open or closed state is kept under it, so adding
  /// an entry above it (which shifts the list) doesn't close it.
  final String id;
  final IconData icon;
  final String title;
  final String intro;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      key: Key(id),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: DesignTokens.space3),
      child: ExpansionTile(
        key: PageStorageKey<String>('$id-open'),
        leading: Icon(icon),
        title: Text(title),
        childrenPadding: const EdgeInsets.fromLTRB(
          DesignTokens.space4,
          0,
          DesignTokens.space4,
          DesignTokens.space3,
        ),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Its own storage key, so a text field's scroll position isn't
          // kept in the same place as the tile's open state.
          KeyedSubtree(
            key: PageStorageKey<String>('$id-body'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(intro),
                const SizedBox(height: DesignTokens.space2),
                ...children,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "From what you studied here": one line per goal with practised topics.
class ResumeStudyLinesCard extends ConsumerWidget {
  const ResumeStudyLinesCard({
    super.key,
    required this.resume,
    required this.onAdd,
  });

  final Resume resume;
  final ValueChanged<ResumeEducation> onAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lines = ref.watch(resumeStudyLinesProvider);
    return _Panel(
      id: 'resume-from-app-study',
      icon: Icons.school_outlined,
      title: ResumeTexts.fromAppTitle,
      intro: ResumeTexts.fromAppIntro,
      children: [
        lines.when(
          loading: () => const LinearProgressIndicator(),
          error: (_, __) => const Text(ResumeTexts.fromAppEmpty),
          data: (list) => list.isEmpty
              ? const Text(ResumeTexts.fromAppEmpty)
              : Column(
                  children: [
                    for (final line in list)
                      ListTile(
                        key: Key('resume-study-line-${line.key}'),
                        contentPadding: EdgeInsets.zero,
                        title: Text(line.text),
                        subtitle: const Text(ResumeTexts.studyInstitution),
                        trailing: line.isIn(resume)
                            ? const Text(ResumeTexts.addedToEducation)
                            : TextButton(
                                key: Key('resume-study-add-${line.key}'),
                                onPressed: () => onAdd(line.toEducation()),
                                child: const Text(ResumeTexts.addToEducation),
                              ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// "Words for a job": O*NET skills and core tasks for a job the learner
/// looks up. The search runs over the app's own copy of the data.
class ResumeJobWordsCard extends ConsumerStatefulWidget {
  const ResumeJobWordsCard({
    super.key,
    required this.resume,
    required this.onAddSkill,
  });

  final Resume resume;
  final ValueChanged<String> onAddSkill;

  @override
  ConsumerState<ResumeJobWordsCard> createState() => _ResumeJobWordsCardState();
}

class _ResumeJobWordsCardState extends ConsumerState<ResumeJobWordsCard> {
  String _query = '';
  OnetJob? _job;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _Panel(
      id: 'resume-from-app-job-words',
      icon: Icons.work_outline,
      title: ResumeTexts.jobWordsTitle,
      intro: ResumeTexts.jobWordsIntro,
      children: [
        TextField(
          key: const Key('resume-job-words-search'),
          decoration: const InputDecoration(
            labelText: ResumeTexts.jobWordsSearch,
            prefixIcon: Icon(Icons.search),
            border: OutlineInputBorder(),
          ),
          onChanged: (v) => setState(() {
            _query = v;
            _job = null;
          }),
        ),
        const SizedBox(height: DesignTokens.space2),
        ref
            .watch(onetJobWordsProvider)
            .when(
              loading: () => const LinearProgressIndicator(),
              error: (_, __) => const Text(ResumeTexts.jobWordsFailed),
              data: (words) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_job != null)
                    ..._jobWords(context, _job!)
                  else if (_query.trim().length >= 2) ...[
                    for (final job in words.search(_query))
                      ListTile(
                        key: Key('resume-job-${job.code}'),
                        contentPadding: EdgeInsets.zero,
                        title: Text(job.title),
                        onTap: () => setState(() => _job = job),
                      ),
                    if (words.search(_query).isEmpty)
                      const Text(ResumeTexts.jobWordsNone),
                  ],
                  const SizedBox(height: DesignTokens.space2),
                  Text(
                    words.credit,
                    key: const Key('resume-onet-credit'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  TextButton(
                    onPressed: () => launchUrl(
                      Uri.parse(ResumeTexts.onetLicenseUrl),
                      mode: LaunchMode.externalApplication,
                    ),
                    child: const Text(ResumeTexts.onetLicense),
                  ),
                ],
              ),
            ),
      ],
    );
  }

  List<Widget> _jobWords(BuildContext context, OnetJob job) {
    final theme = Theme.of(context);
    final have = {for (final s in widget.resume.skills) s.trim().toLowerCase()};
    return [
      Text(job.title, style: theme.textTheme.titleSmall),
      const SizedBox(height: DesignTokens.space2),
      if (job.skills.isNotEmpty) ...[
        Text(ResumeTexts.jobWordsSkills, style: theme.textTheme.labelLarge),
        const SizedBox(height: DesignTokens.space1),
        Wrap(
          spacing: DesignTokens.space2,
          runSpacing: DesignTokens.space1,
          children: [
            for (final skill in job.skills)
              have.contains(skill.toLowerCase())
                  ? Chip(
                      key: Key('resume-skill-word-$skill'),
                      avatar: const Icon(Icons.check, size: 16),
                      label: Text(skill),
                    )
                  : ActionChip(
                      key: Key('resume-skill-word-$skill'),
                      avatar: const Icon(Icons.add, size: 16),
                      label: Text(skill),
                      onPressed: () {
                        widget.onAddSkill(skill);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text(ResumeTexts.skillAdded)),
                        );
                      },
                    ),
          ],
        ),
        const SizedBox(height: DesignTokens.space3),
      ],
      if (job.tasks.isNotEmpty) ...[
        Text(ResumeTexts.jobWordsTasks, style: theme.textTheme.labelLarge),
        for (final (i, task) in job.tasks.indexed)
          ListTile(
            key: Key('resume-task-$i'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: const Icon(Icons.content_copy, size: 18),
            title: Text(task),
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: task));
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text(ResumeTexts.taskCopied)),
              );
            },
          ),
      ],
    ];
  }
}

/// "Compare with a job ad". The ad lives only in this card's text field.
class ResumeJobAdCard extends StatefulWidget {
  const ResumeJobAdCard({super.key, required this.resumeText});

  /// The résumé as plain text, read when the learner compares.
  final String Function() resumeText;

  @override
  State<ResumeJobAdCard> createState() => _ResumeJobAdCardState();
}

class _ResumeJobAdCardState extends State<ResumeJobAdCard> {
  final _ad = TextEditingController();
  JobAdComparison? _result;

  @override
  void dispose() {
    _ad.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final result = _result;
    return _Panel(
      id: 'resume-from-app-job-ad',
      icon: Icons.compare_arrows,
      title: ResumeTexts.adTitle,
      intro: ResumeTexts.adIntro,
      children: [
        TextField(
          key: const Key('resume-job-ad-text'),
          controller: _ad,
          minLines: 4,
          maxLines: 10,
          keyboardType: TextInputType.multiline,
          decoration: const InputDecoration(
            labelText: ResumeTexts.adField,
            alignLabelWithHint: true,
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: DesignTokens.space2),
        FilledButton.tonal(
          key: const Key('resume-job-ad-compare'),
          onPressed: () => setState(
            () => _result = JobAdComparison.compare(
              _ad.text,
              widget.resumeText(),
            ),
          ),
          child: const Text(ResumeTexts.adCompare),
        ),
        if (result != null) ...[
          const SizedBox(height: DesignTokens.space3),
          if (result.isEmpty)
            const Text(ResumeTexts.adNothing)
          else ...[
            Text(ResumeTexts.adFound, style: theme.textTheme.labelLarge),
            const SizedBox(height: DesignTokens.space1),
            _words('found', result.found, Icons.check),
            const SizedBox(height: DesignTokens.space3),
            Text(ResumeTexts.adMissing, style: theme.textTheme.labelLarge),
            const SizedBox(height: DesignTokens.space1),
            _words('missing', result.missing, Icons.remove),
            const SizedBox(height: DesignTokens.space2),
            Text(ResumeTexts.adMissingNote, style: theme.textTheme.bodySmall),
          ],
        ],
      ],
    );
  }

  Widget _words(String kind, List<String> words, IconData icon) => Wrap(
    key: Key('resume-job-ad-$kind'),
    spacing: DesignTokens.space2,
    runSpacing: DesignTokens.space1,
    children: [
      for (final w in words) Chip(avatar: Icon(icon, size: 16), label: Text(w)),
      if (words.isEmpty) const Text(ResumeTexts.adNone),
    ],
  );
}
