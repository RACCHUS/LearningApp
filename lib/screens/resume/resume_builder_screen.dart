import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/resume/resume.dart';
import 'package:learning_pwa/models/resume/resume_texts.dart';
import 'package:learning_pwa/providers/resume_from_app_provider.dart';
import 'package:learning_pwa/providers/resume_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/services/resume/resume_checks.dart';
import 'package:learning_pwa/services/resume/resume_export.dart';
import 'package:learning_pwa/services/resume/resume_files.dart';
import 'package:learning_pwa/services/resume/resume_layout.dart';
import 'package:learning_pwa/services/resume/resume_store.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/utils/account_owner.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';
import 'package:learning_pwa/widgets/resume/resume_from_app_cards.dart';
import 'package:url_launcher/url_launcher.dart';

/// Saving and opening files; replaced in tests.
final resumeFilesProvider = Provider<ResumeFiles>(
  (ref) => const BrowserResumeFiles(),
);

/// Builds the PDF; replaced in tests.
final resumeExportProvider = Provider<ResumeExport>((ref) => ResumeExport());

/// The résumé builder (plan NS-3). Everything stays in this browser: the
/// résumé is saved in a Hive box as it is typed, and every export is a
/// browser download. No analytics are sent from here.
class ResumeBuilderScreen extends ConsumerStatefulWidget {
  const ResumeBuilderScreen({super.key});

  @override
  ConsumerState<ResumeBuilderScreen> createState() =>
      _ResumeBuilderScreenState();
}

class _ResumeBuilderScreenState extends ConsumerState<ResumeBuilderScreen> {
  Resume _resume = const Resume();
  bool _loaded = false;
  String? _owner;
  String? _guestOwner;

  /// Bumped when the whole résumé is replaced (open a backup, delete, use the
  /// guest one), so every field starts again from the new values.
  int _generation = 0;

  /// Stable keys for list entries, so removing one keeps the others' text.
  final _ids = <String, List<int>>{
    'experience': [],
    'education': [],
    'certifications': [],
  };
  int _nextId = 0;

  /// Bumped when a skill is added from "Words for a job", so the Skills
  /// field starts again from the new list (the field owns its text).
  int _skillsRevision = 0;

  Timer? _saveTimer;
  Timer? _pagesTimer;
  int? _pages;

  late final ResumeStore _store;

  @override
  void initState() {
    super.initState();
    _store = ref.read(resumeStoreProvider);
  }

  @override
  void dispose() {
    if (_saveTimer?.isActive ?? false) {
      _saveTimer!.cancel();
      final owner = _owner;
      if (owner != null) unawaited(_store.save(owner, _resume));
    }
    _pagesTimer?.cancel();
    super.dispose();
  }

  Future<void> _load(String owner) async {
    _owner = owner;
    final saved = await _store.load(owner);
    String? guest;
    if (saved == null && isAccountId(owner)) {
      guest = await _store.guestOwnerWithResume();
    }
    if (!mounted || _owner != owner) return;
    setState(() {
      _replace(saved ?? const Resume());
      _guestOwner = guest;
      _loaded = true;
    });
    _schedulePages();
  }

  void _replace(Resume r) {
    _resume = r;
    _generation++;
    _ids['experience'] = [for (final _ in r.experience) _nextId++];
    _ids['education'] = [for (final _ in r.education) _nextId++];
    _ids['certifications'] = [for (final _ in r.certifications) _nextId++];
  }

  void _update(Resume r) {
    setState(() => _resume = r);
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 400), _saveNow);
    _schedulePages();
  }

  Future<void> _saveNow() async {
    final owner = _owner;
    if (owner == null) return;
    await _store.save(owner, _resume);
    if (mounted) ref.read(resumeRevisionProvider.notifier).state++;
  }

  void _schedulePages() {
    _pagesTimer?.cancel();
    if (!_resume.federalJob) {
      if (_pages != null) setState(() => _pages = null);
      return;
    }
    final snapshot = _resume;
    _pagesTimer = Timer(const Duration(milliseconds: 900), () async {
      try {
        final pages = await ref
            .read(resumeExportProvider)
            .pdfPageCount(snapshot);
        if (mounted && identical(snapshot, _resume)) {
          setState(() => _pages = pages);
        }
      } catch (_) {
        // The count is a help, not a gate.
      }
    });
  }

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _download(Uint8List bytes, String ext, String mime) async {
    final ok = await ref
        .read(resumeFilesProvider)
        .download(bytes, ResumeLayout.of(_resume).fileName(ext), mime);
    if (mounted) {
      _snack(ok ? ResumeTexts.downloaded : ResumeTexts.downloadFailed);
    }
  }

  Future<void> _exportPdf() async {
    try {
      final bytes = await ref.read(resumeExportProvider).pdf(_resume);
      await _download(bytes, 'pdf', 'application/pdf');
    } catch (_) {
      if (mounted) _snack(ResumeTexts.downloadFailed);
    }
  }

  Future<void> _copyText() async {
    await Clipboard.setData(
      ClipboardData(text: ResumeLayout.of(_resume).toPlainText()),
    );
    if (mounted) _snack(ResumeTexts.copied);
  }

  Future<bool> _confirm(String title, String body, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text(ResumeTexts.cancel),
            ),
            FilledButton(
              key: const Key('resume-confirm'),
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _import() async {
    final bytes = await ref.read(resumeFilesProvider).pickJson();
    if (bytes == null || !mounted) return;
    final ResumeImport result;
    try {
      result = Resume.fromJsonResume(
        jsonDecode(utf8.decode(bytes)),
        federalJob: _resume.federalJob,
      );
    } catch (_) {
      _snack(ResumeTexts.importFailed);
      return;
    }
    if (!_resume.isEmpty &&
        !await _confirm(
          ResumeTexts.importReplaceTitle,
          ResumeTexts.importReplaceBody,
          ResumeTexts.importReplace,
        )) {
      return;
    }
    if (!mounted) return;
    setState(() => _replace(result.resume));
    _saveTimer?.cancel();
    await _saveNow();
    _schedulePages();
    if (mounted) {
      _snack(
        result.skipped.isEmpty
            ? ResumeTexts.imported
            : ResumeTexts.importedSkipped(result.skipped),
      );
    }
  }

  Future<void> _delete() async {
    if (!await _confirm(
      ResumeTexts.deleteTitle,
      ResumeTexts.deleteBody,
      ResumeTexts.deleteConfirm,
    )) {
      return;
    }
    _saveTimer?.cancel();
    final owner = _owner;
    if (owner != null) await _store.delete(owner);
    if (!mounted) return;
    setState(() => _replace(const Resume()));
    ref.read(resumeRevisionProvider.notifier).state++;
    _schedulePages();
    _snack(ResumeTexts.deleted);
  }

  Future<void> _useGuest() async {
    final from = _guestOwner;
    final owner = _owner;
    if (from == null || owner == null) return;
    await _store.move(from, owner);
    if (!mounted) return;
    setState(() => _loaded = false);
    await _load(owner);
    if (mounted) ref.read(resumeRevisionProvider.notifier).state++;
  }

  @override
  Widget build(BuildContext context) {
    final enabled = ref.watch(resumeBuilderEnabledProvider);
    final childKnown = ref.watch(resumeIsChildProvider);
    final snapshotLoading = ref.watch(siteFeatureSnapshotProvider).isLoading;

    if (!enabled) {
      // Still finding out (switches, or whether this is a child's profile).
      if (snapshotLoading || childKnown == null) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go('/library');
      });
      return const Scaffold(body: SizedBox.shrink());
    }

    final owner = ref.watch(resumeOwnerProvider);
    if (owner != _owner) {
      _loaded = false;
      unawaited(_load(owner));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text(ResumeTexts.screenTitle),
        actions: const [HelpAction()],
      ),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: ListView(
                  key: ValueKey('resume-form-$_generation'),
                  padding: const EdgeInsets.all(DesignTokens.space4),
                  children: _form(context),
                ),
              ),
            ),
    );
  }

  List<Widget> _form(BuildContext context) {
    final theme = Theme.of(context);
    final r = _resume;
    final problems = ResumeChecks.problems(r);
    final saved = ref.watch(savedResumeProvider).valueOrNull ?? false;
    final fromApp = ref.watch(resumeFromAppEnabledProvider);

    return [
      Card(
        key: const Key('resume-shared-device'),
        elevation: 0,
        color: theme.colorScheme.surfaceContainerHighest,
        child: Padding(
          padding: const EdgeInsets.all(DesignTokens.space4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.lock_outline, color: theme.colorScheme.primary),
                  const SizedBox(width: DesignTokens.space2),
                  Expanded(
                    child: Text(
                      ResumeTexts.sharedDevice,
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: DesignTokens.space2),
              const Text(ResumeTexts.backupReminder),
              const SizedBox(height: DesignTokens.space1),
              Text(
                ResumeTexts.templateNote,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
      if (_guestOwner != null && r.isEmpty)
        Card(
          key: const Key('resume-guest-found'),
          child: ListTile(
            title: const Text(ResumeTexts.guestFound),
            trailing: TextButton(
              onPressed: _useGuest,
              child: const Text(ResumeTexts.guestUse),
            ),
          ),
        ),
      const SizedBox(height: DesignTokens.space2),
      Card(
        key: const Key('resume-teen-tips'),
        elevation: 0,
        child: ExpansionTile(
          // A new key once the stated age is known, so a teen sees it open.
          key: ValueKey('resume-teen-tips-${ref.watch(resumeTeenProvider)}'),
          initiallyExpanded: ref.watch(resumeTeenProvider),
          leading: const Icon(Icons.lightbulb_outline),
          title: const Text(ResumeTexts.teenTipsTitle),
          childrenPadding: const EdgeInsets.fromLTRB(
            DesignTokens.space4,
            0,
            DesignTokens.space4,
            DesignTokens.space3,
          ),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final tip in ResumeTexts.teenTips)
              Padding(
                padding: const EdgeInsets.only(bottom: DesignTokens.space1),
                child: Text('• $tip'),
              ),
            TextButton.icon(
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text(ResumeTexts.youthRulesLink),
              onPressed: () => launchUrl(
                Uri.parse(ResumeTexts.youthRulesUrl),
                mode: LaunchMode.externalApplication,
              ),
            ),
          ],
        ),
      ),
      SwitchListTile(
        key: const Key('resume-federal'),
        contentPadding: EdgeInsets.zero,
        title: const Text(ResumeTexts.federal),
        subtitle: const Text(ResumeTexts.federalNote),
        value: r.federalJob,
        onChanged: (v) => _update(r.copyWith(federalJob: v)),
      ),
      if (r.federalJob && (_pages ?? 0) > 2)
        _Warning(
          key: const Key('resume-federal-too-long'),
          text: ResumeTexts.federalTooLong(_pages!),
        ),

      _heading(context, ResumeTexts.contact),
      _field(
        'name',
        ResumeTexts.name,
        r.name,
        (v) => _update(r.copyWith(name: v)),
      ),
      _field(
        'headline',
        ResumeTexts.headline,
        r.headline,
        (v) => _update(r.copyWith(headline: v)),
      ),
      _pair(
        _field(
          'email',
          ResumeTexts.email,
          r.email,
          (v) => _update(r.copyWith(email: v)),
          keyboard: TextInputType.emailAddress,
        ),
        _field(
          'phone',
          ResumeTexts.phone,
          r.phone,
          (v) => _update(r.copyWith(phone: v)),
          keyboard: TextInputType.phone,
        ),
      ),
      _pair(
        _field(
          'city',
          ResumeTexts.city,
          r.city,
          (v) => _update(r.copyWith(city: v)),
        ),
        _field(
          'region',
          ResumeTexts.region,
          r.region,
          (v) => _update(r.copyWith(region: v)),
        ),
      ),
      _field(
        'link',
        ResumeTexts.link,
        r.link,
        (v) => _update(r.copyWith(link: v)),
        keyboard: TextInputType.url,
      ),
      Text(ResumeTexts.noAddress, style: theme.textTheme.bodySmall),

      _heading(context, ResumeTexts.summary),
      _field(
        'summary',
        ResumeTexts.summary,
        r.summary,
        (v) => _update(r.copyWith(summary: v)),
        hint: ResumeTexts.summaryHint,
        lines: 3,
      ),

      _heading(context, ResumeTexts.experience),
      for (final (i, e) in r.experience.indexed)
        _entry(
          id: _ids['experience']![i],
          onRemove: () => _removeAt(
            'experience',
            i,
            () => r.copyWith(experience: [...r.experience]..removeAt(i)),
          ),
          children: [
            _pair(
              _field(
                'exp-$i-title',
                ResumeTexts.jobTitle,
                e.title,
                (v) => _setExperience(i, e.copyWith(title: v)),
              ),
              _field(
                'exp-$i-org',
                ResumeTexts.employer,
                e.organization,
                (v) => _setExperience(i, e.copyWith(organization: v)),
              ),
            ),
            _field(
              'exp-$i-location',
              ResumeTexts.location,
              e.location,
              (v) => _setExperience(i, e.copyWith(location: v)),
            ),
            _dates(
              'exp-$i',
              e.startDate,
              e.endDate,
              (v) => _setExperience(i, e.copyWith(startDate: v)),
              (v) => _setExperience(i, e.copyWith(endDate: v)),
            ),
            _field(
              'exp-$i-highlights',
              ResumeTexts.whatYouDid,
              e.highlights.join('\n'),
              (v) => _setExperience(i, e.copyWith(highlights: v.split('\n'))),
              hint: ResumeTexts.whatYouDidHint,
              lines: 4,
            ),
          ],
        ),
      _add(
        ResumeTexts.addExperience,
        'experience',
        () =>
            r.copyWith(experience: [...r.experience, const ResumeExperience()]),
      ),

      _heading(context, ResumeTexts.education),
      for (final (i, e) in r.education.indexed)
        _entry(
          id: _ids['education']![i],
          onRemove: () => _removeAt(
            'education',
            i,
            () => r.copyWith(education: [...r.education]..removeAt(i)),
          ),
          children: [
            _field(
              'edu-$i-school',
              ResumeTexts.school,
              e.institution,
              (v) => _setEducation(i, e.copyWith(institution: v)),
            ),
            _pair(
              _field(
                'edu-$i-credential',
                ResumeTexts.credential,
                e.credential,
                (v) => _setEducation(i, e.copyWith(credential: v)),
              ),
              _field(
                'edu-$i-area',
                ResumeTexts.area,
                e.area,
                (v) => _setEducation(i, e.copyWith(area: v)),
              ),
            ),
            _dates(
              'edu-$i',
              e.startDate,
              e.endDate,
              (v) => _setEducation(i, e.copyWith(startDate: v)),
              (v) => _setEducation(i, e.copyWith(endDate: v)),
            ),
          ],
        ),
      _add(
        ResumeTexts.addEducation,
        'education',
        () => r.copyWith(education: [...r.education, const ResumeEducation()]),
      ),
      if (fromApp) ResumeStudyLinesCard(resume: r, onAdd: _addEducation),

      _heading(context, ResumeTexts.skills),
      KeyedSubtree(
        key: ValueKey('resume-skills-$_skillsRevision'),
        child: _field(
          'skills',
          ResumeTexts.skillsLabel,
          r.skills.join('\n'),
          (v) => _update(
            r.copyWith(
              skills: v.split(RegExp(r'[\n,]')).map((s) => s.trim()).toList(),
            ),
          ),
          hint: ResumeTexts.skillsHint,
          lines: 4,
        ),
      ),
      if (fromApp) ...[
        ResumeJobWordsCard(resume: r, onAddSkill: _addSkill),
        ResumeJobAdCard(
          resumeText: () => ResumeLayout.of(_resume).toPlainText(),
        ),
      ],

      _heading(context, ResumeTexts.certifications),
      Text(ResumeTexts.certNote, style: theme.textTheme.bodySmall),
      const SizedBox(height: DesignTokens.space2),
      for (final (i, c) in r.certifications.indexed)
        _entry(
          id: _ids['certifications']![i],
          onRemove: () => _removeAt(
            'certifications',
            i,
            () =>
                r.copyWith(certifications: [...r.certifications]..removeAt(i)),
          ),
          children: [
            _field(
              'cert-$i-name',
              ResumeTexts.certName,
              c.name,
              (v) => _setCertification(i, c.copyWith(name: v)),
            ),
            _pair(
              _field(
                'cert-$i-issuer',
                ResumeTexts.certIssuer,
                c.issuer,
                (v) => _setCertification(i, c.copyWith(issuer: v)),
              ),
              _field(
                'cert-$i-date',
                ResumeTexts.certDate,
                c.date,
                (v) => _setCertification(i, c.copyWith(date: v)),
                error: ResumeChecks.validDate(c.date)
                    ? null
                    : ResumeTexts.checkDateFormat(
                        ResumeTexts.certifications,
                        i + 1,
                      ),
              ),
            ),
          ],
        ),
      _add(
        ResumeTexts.addCertification,
        'certifications',
        () => r.copyWith(
          certifications: [...r.certifications, const ResumeCertification()],
        ),
      ),

      _heading(context, ResumeTexts.checksTitle),
      Card(
        key: const Key('resume-checks'),
        elevation: 0,
        color: theme.colorScheme.surfaceContainerHighest,
        child: Padding(
          padding: const EdgeInsets.all(DesignTokens.space3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (problems.isEmpty)
                const Text(ResumeTexts.checksClear)
              else
                for (final p in problems)
                  Padding(
                    padding: const EdgeInsets.only(bottom: DesignTokens.space1),
                    child: Text('• $p'),
                  ),
            ],
          ),
        ),
      ),

      _heading(context, ResumeTexts.exportTitle),
      Wrap(
        spacing: DesignTokens.space2,
        runSpacing: DesignTokens.space2,
        children: [
          FilledButton.icon(
            key: const Key('resume-export-pdf'),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text(ResumeTexts.exportPdf),
            onPressed: r.isEmpty ? null : _exportPdf,
          ),
          OutlinedButton.icon(
            key: const Key('resume-export-docx'),
            icon: const Icon(Icons.description_outlined),
            label: const Text(ResumeTexts.exportDocx),
            onPressed: r.isEmpty
                ? null
                : () => _download(
                    ResumeExport.docx(r),
                    'docx',
                    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
                  ),
          ),
          OutlinedButton.icon(
            key: const Key('resume-copy-text'),
            icon: const Icon(Icons.content_copy),
            label: const Text(ResumeTexts.copyText),
            onPressed: r.isEmpty ? null : _copyText,
          ),
          OutlinedButton.icon(
            key: const Key('resume-export-json'),
            icon: const Icon(Icons.backup_outlined),
            label: const Text(ResumeTexts.exportJson),
            onPressed: r.isEmpty
                ? null
                : () => _download(
                    ResumeExport.json(r),
                    'json',
                    'application/json',
                  ),
          ),
          OutlinedButton.icon(
            key: const Key('resume-import-json'),
            icon: const Icon(Icons.folder_open_outlined),
            label: const Text(ResumeTexts.importJson),
            onPressed: ref.read(resumeFilesProvider).available ? _import : null,
          ),
        ],
      ),
      const SizedBox(height: DesignTokens.space5),
      if (saved || !r.isEmpty)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const Key('resume-delete'),
            style: TextButton.styleFrom(
              foregroundColor: theme.colorScheme.error,
            ),
            icon: const Icon(Icons.delete_outline),
            label: const Text(ResumeTexts.delete),
            onPressed: _delete,
          ),
        ),
      const SizedBox(height: DesignTokens.space6),
    ];
  }

  void _addEducation(ResumeEducation e) {
    _ids['education']!.add(_nextId++);
    _update(_resume.copyWith(education: [..._resume.education, e]));
  }

  void _addSkill(String skill) {
    final skills = [
      for (final s in _resume.skills)
        if (s.trim().isNotEmpty) s.trim(),
    ];
    if (skills.any((s) => s.toLowerCase() == skill.toLowerCase())) return;
    _skillsRevision++;
    _update(_resume.copyWith(skills: [...skills, skill]));
  }

  void _setExperience(int i, ResumeExperience e) =>
      _update(_resume.copyWith(experience: [..._resume.experience]..[i] = e));

  void _setEducation(int i, ResumeEducation e) =>
      _update(_resume.copyWith(education: [..._resume.education]..[i] = e));

  void _setCertification(int i, ResumeCertification c) => _update(
    _resume.copyWith(certifications: [..._resume.certifications]..[i] = c),
  );

  void _removeAt(String list, int i, Resume Function() next) {
    _ids[list]!.removeAt(i);
    _update(next());
  }

  Widget _add(String label, String list, Resume Function() next) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      key: Key('resume-add-$list'),
      icon: const Icon(Icons.add),
      label: Text(label),
      onPressed: () {
        _ids[list]!.add(_nextId++);
        _update(next());
      },
    ),
  );

  Widget _heading(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(
      top: DesignTokens.space5,
      bottom: DesignTokens.space2,
    ),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    ),
  );

  Widget _entry({
    required int id,
    required VoidCallback onRemove,
    required List<Widget> children,
  }) => Card(
    key: ValueKey('resume-entry-$id'),
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        DesignTokens.space3,
        DesignTokens.space3,
        DesignTokens.space3,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...children,
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: onRemove,
              child: const Text(ResumeTexts.remove),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _pair(Widget a, Widget b) => LayoutBuilder(
    builder: (context, box) => box.maxWidth < 520
        ? Column(children: [a, b])
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: a),
              const SizedBox(width: DesignTokens.space3),
              Expanded(child: b),
            ],
          ),
  );

  Widget _dates(
    String key,
    String start,
    String end,
    ValueChanged<String> onStart,
    ValueChanged<String> onEnd,
  ) => _pair(
    _field(
      '$key-start',
      ResumeTexts.start,
      start,
      onStart,
      keyboard: TextInputType.datetime,
      error: ResumeChecks.validDate(start) ? null : ResumeTexts.dateFormat,
    ),
    _field(
      '$key-end',
      ResumeTexts.end,
      end,
      onEnd,
      keyboard: TextInputType.datetime,
      error: ResumeChecks.validDate(end) ? null : ResumeTexts.dateFormat,
    ),
  );

  /// One text field. Starts from [value]; afterwards the field owns its text
  /// and reports each change. Warns when the text looks like an SSN.
  Widget _field(
    String key,
    String label,
    String value,
    ValueChanged<String> onChanged, {
    String? hint,
    int lines = 1,
    TextInputType? keyboard,
    String? error,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: DesignTokens.space3),
    child: TextFormField(
      key: Key('resume-field-$key'),
      initialValue: value,
      onChanged: onChanged,
      minLines: lines,
      maxLines: lines == 1 ? 1 : null,
      keyboardType: lines > 1 ? TextInputType.multiline : keyboard,
      autocorrect: true,
      enableSuggestions: true,
      textCapitalization: keyboard == null
          ? TextCapitalization.sentences
          : TextCapitalization.none,
      decoration: InputDecoration(
        labelText: label,
        helperText: hint,
        helperMaxLines: 3,
        alignLabelWithHint: lines > 1,
        border: const OutlineInputBorder(),
        errorText: ResumeChecks.looksLikeSsn(value)
            ? ResumeTexts.ssnWarning
            : error,
        errorMaxLines: 3,
      ),
    ),
  );
}

class _Warning extends StatelessWidget {
  const _Warning({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: DesignTokens.space2),
      padding: const EdgeInsets.all(DesignTokens.space3),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: scheme.onErrorContainer),
          const SizedBox(width: DesignTokens.space2),
          Expanded(
            child: Text(text, style: TextStyle(color: scheme.onErrorContainer)),
          ),
        ],
      ),
    );
  }
}
