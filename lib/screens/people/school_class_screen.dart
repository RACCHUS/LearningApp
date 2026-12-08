import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/people/people_models.dart';
import 'package:learning_pwa/models/people/school_models.dart';
import 'package:learning_pwa/providers/people_provider.dart';
import 'package:learning_pwa/providers/school_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/screens/people/people_screen.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';
import 'package:learning_pwa/widgets/people/schools_card.dart';

String _ago(BuildContext context, DateTime? at) {
  if (at == null) return 'Not yet';
  final days = DateTime.now().difference(at.toLocal()).inDays;
  if (days <= 0) return 'Today';
  if (days == 1) return 'Yesterday';
  if (days < 14) return '$days days ago';
  return MaterialLocalizations.of(context).formatMediumDate(at.toLocal());
}

String _status(PeopleAssignment a) => switch (a.status) {
      'done' => 'Done',
      'started' => 'Started',
      _ => 'Not started',
    };

String _missed(int n) => n == 1
    ? 'Missed once in the last 30 days'
    : 'Missed $n times in the last 30 days';

void _snack(BuildContext context, String text) =>
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(text)));

/// The frame both teacher screens share: People off, guests, then the body.
class _SchoolFrame extends ConsumerWidget {
  const _SchoolFrame({
    required this.title,
    required this.onRefresh,
    required this.child,
  });

  final String title;
  final VoidCallback onRefresh;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(peopleFeatureEnabledProvider);
    final switchesPending = ref.watch(siteFeatureSnapshotPendingProvider);
    final hasAccount = ref.watch(peopleAccountReadyProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: onRefresh,
          ),
          const HelpAction(),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(DesignTokens.space4),
        children: [
          Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: DesignTokens.maxCardWidth),
              child: !enabled
                  ? (switchesPending
                      ? const Center(child: CircularProgressIndicator())
                      : const Text("People isn't available right now.",
                          key: ValueKey('people-off')))
                  : !hasAccount
                      ? const PeopleSignInNote()
                      : child,
            ),
          ),
        ],
      ),
    );
  }
}

/// `/progress/people/class/:classId`: a class, for a teacher of it or the
/// school's owner. Students in name order with when they last studied and
/// how many of the class's suggestions they have done. No scores, no ranking,
/// no "behind" label (plan §6).
class SchoolClassScreen extends ConsumerWidget {
  const SchoolClassScreen({super.key, required this.classId});

  final String classId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(schoolClassProvider(classId));
    return _SchoolFrame(
      title: view.valueOrNull?.name ?? 'Class',
      onRefresh: () => ref.invalidate(schoolClassProvider(classId)),
      child: view.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Text(schoolProblemText(e),
            key: const ValueKey('school-class-refused')),
        data: (c) => _ClassBody(view: c),
      ),
    );
  }
}

class _ClassBody extends ConsumerWidget {
  const _ClassBody({required this.view});

  final SchoolClassView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final c = view;
    final teacherNames = c.teachers.map((t) => t.displayName).join(', ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(schoolPurposeLine,
            key: const ValueKey('school-class-purpose'),
            style: theme.textTheme.titleSmall),
        const SizedBox(height: DesignTokens.space1),
        Text('${c.schoolName} · Teachers: $teacherNames',
            style: theme.textTheme.bodySmall),
        const SizedBox(height: DesignTokens.space3),
        Card(
          key: const ValueKey('school-class-courses'),
          child: Padding(
            padding: const EdgeInsets.all(DesignTokens.space4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Class courses', style: theme.textTheme.titleMedium),
                const SizedBox(height: DesignTokens.space1),
                Text(c.courses.map((i) => i.title).join(', ')),
                if (c.iTeach)
                  Wrap(
                    spacing: DesignTokens.space2,
                    children: [
                      TextButton(
                        key: const ValueKey('school-class-edit-courses'),
                        onPressed: () => _editCourses(context, ref),
                        child: const Text('Change courses'),
                      ),
                      TextButton(
                        key: const ValueKey('school-class-suggest-all'),
                        onPressed: () => _suggest(context, ref, null),
                        child: const Text('Suggest to the class'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        Card(
          key: const ValueKey('school-class-code'),
          child: Padding(
            padding: const EdgeInsets.all(DesignTokens.space4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Class code', style: theme.textTheme.titleMedium),
                const SizedBox(height: DesignTokens.space1),
                Text(c.openCodes.isEmpty
                    ? 'No open code.'
                    : c.openCodes.length == 1
                        ? '1 open code.'
                        : '${c.openCodes.length} open codes.'),
                for (final code in c.openCodes)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(code.expiresAt == null
                        ? 'Open'
                        : 'Works until ${MaterialLocalizations.of(context).formatMediumDate(code.expiresAt!.toLocal())}'),
                    trailing: TextButton(
                      key: ValueKey('school-code-revoke-${code.id}'),
                      onPressed: () => _revoke(context, ref, code.id),
                      child: const Text('Stop it working'),
                    ),
                  ),
                if (c.iTeach)
                  TextButton.icon(
                    key: const ValueKey('school-class-new-code'),
                    onPressed: () async {
                      await showDialog<void>(
                        context: context,
                        builder: (_) => SchoolCodeDialog.forClass(
                            classId: c.id, className: c.name),
                      );
                      ref.invalidate(schoolClassProvider(c.id));
                    },
                    icon: const Icon(Icons.link),
                    label: const Text('Make a class link'),
                  ),
              ],
            ),
          ),
        ),
        Card(
          key: const ValueKey('school-class-students'),
          child: Padding(
            padding: const EdgeInsets.all(DesignTokens.space4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Students', style: theme.textTheme.titleMedium),
                const SizedBox(height: DesignTokens.space1),
                if (c.students.isEmpty)
                  const Text('No students yet. Share the class link.'),
                for (final s in c.students)
                  ListTile(
                    key: ValueKey('school-student-${s.userId}'),
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.person_outline),
                    title: Text(s.displayName),
                    subtitle: Text([
                      'Last studied: ${_ago(context, s.lastStudiedAt)}',
                      if (s.suggestions > 0)
                        'Suggestions done: ${s.suggestionsDone} of ${s.suggestions}',
                    ].join(' · ')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context
                        .push('/progress/people/class/${c.id}/${s.userId}'),
                  ),
              ],
            ),
          ),
        ),
        if (c.otherStaff.isNotEmpty && c.teachers.length < 5)
          TextButton.icon(
            key: const ValueKey('school-class-add-teacher'),
            onPressed: () => _addTeacher(context, ref),
            icon: const Icon(Icons.person_add_alt_outlined),
            label: const Text('Add a teacher to this class'),
          ),
        TextButton(
          key: const ValueKey('school-class-delete'),
          onPressed: () => _delete(context, ref),
          child: const Text('Delete this class'),
        ),
      ],
    );
  }

  Future<void> _editCourses(BuildContext context, WidgetRef ref) async {
    final saved = await showDialog<String>(
      context: context,
      builder: (_) => ClassCoursesDialog.edit(classView: view),
    );
    if (saved != null) {
      ref.invalidate(schoolClassProvider(view.id));
      refreshSchools(ref);
    }
  }

  Future<void> _suggest(
      BuildContext context, WidgetRef ref, ClassStudent? student) async {
    final sent = await showDialog<bool>(
      context: context,
      builder: (_) => SchoolSuggestDialog(
        classId: view.id,
        courses: view.courses,
        studentId: student?.userId,
        toName: student?.displayName ?? view.name,
      ),
    );
    if (sent == true) ref.invalidate(schoolClassProvider(view.id));
  }

  Future<void> _revoke(BuildContext context, WidgetRef ref, String id) async {
    try {
      await ref.read(schoolServiceProvider).revokeCode(id);
      ref.invalidate(schoolClassProvider(view.id));
    } catch (e) {
      if (context.mounted) _snack(context, schoolProblemText(e));
    }
  }

  Future<void> _addTeacher(BuildContext context, WidgetRef ref) async {
    final member = await showDialog<SchoolPerson>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text('Add a teacher to ${view.name}'),
        children: [
          for (final p in view.otherStaff)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(p),
              child: Text(p.displayName),
            ),
        ],
      ),
    );
    if (member == null) return;
    try {
      await ref.read(schoolServiceProvider).addClassTeacher(view.id, member.userId);
      ref.invalidate(schoolClassProvider(view.id));
      refreshSchools(ref);
    } catch (e) {
      if (context.mounted) _snack(context, schoolProblemText(e));
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${view.name}?'),
        content: const Text(
          'Every student leaves the class, and its suggestions and notes go. '
          "Students keep their own progress. It can't be undone.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete class'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await ref.read(schoolServiceProvider).deleteClass(view.id);
      refreshSchools(ref);
      if (context.mounted) context.pop();
    } catch (e) {
      if (context.mounted) _snack(context, schoolProblemText(e));
    }
  }
}

/// `/progress/people/class/:classId/:studentId`: one student, for the class's
/// courses only. Never answers, scores, readiness or time spent (plan §6).
class SchoolStudentScreen extends ConsumerWidget {
  const SchoolStudentScreen({
    super.key,
    required this.classId,
    required this.studentId,
  });

  final String classId;
  final String studentId;

  SchoolStudentKey get _key => (classId: classId, studentId: studentId);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(schoolStudentProvider(_key));
    return _SchoolFrame(
      title: summary.valueOrNull?.displayName ?? 'Student',
      onRefresh: () => ref.invalidate(schoolStudentProvider(_key)),
      child: summary.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Text(schoolProblemText(e),
            key: const ValueKey('school-student-refused')),
        data: (s) => _StudentBody(summary: s, studentKey: _key),
      ),
    );
  }
}

class _StudentBody extends ConsumerWidget {
  const _StudentBody({required this.summary, required this.studentKey});

  final SchoolStudentSummary summary;
  final SchoolStudentKey studentKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final s = summary;
    final classView =
        ref.watch(schoolClassProvider(studentKey.classId)).valueOrNull;
    final iTeach = classView?.iTeach ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(schoolPurposeLine,
            key: const ValueKey('school-student-purpose'),
            style: theme.textTheme.titleSmall),
        const SizedBox(height: DesignTokens.space1),
        Text(
          '${s.className}: ${s.courses.map((c) => c.title).join(', ')}',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: DesignTokens.space3),
        Card(
          key: const ValueKey('school-student-activity'),
          child: Padding(
            padding: const EdgeInsets.all(DesignTokens.space4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Last studied: ${_ago(context, s.lastStudiedAt)}'),
                Text('Days studied this week: ${s.daysLast7}'),
              ],
            ),
          ),
        ),
        Card(
          key: const ValueKey('school-student-suggestions'),
          child: Padding(
            padding: const EdgeInsets.all(DesignTokens.space4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Suggestions', style: theme.textTheme.titleMedium),
                if (s.suggestions.isEmpty) const Text('Nothing suggested yet.'),
                for (final a in s.suggestions)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(a.item.title),
                    subtitle: Text([
                      _status(a),
                      'from ${a.mine ? 'you' : a.fromName}',
                      if (a.dueOn != null)
                        'for ${MaterialLocalizations.of(context).formatMediumDate(a.dueOn!)}',
                      if (a.note != null) a.note!,
                    ].join(' · ')),
                  ),
                if (iTeach)
                  Wrap(
                    spacing: DesignTokens.space2,
                    children: [
                      TextButton(
                        key: const ValueKey('school-student-suggest'),
                        onPressed: () => _suggest(context, ref, classView!),
                        child: const Text('Suggest something'),
                      ),
                      TextButton(
                        key: const ValueKey('school-student-note'),
                        onPressed: () => _note(context, ref),
                        child: const Text('Leave a note'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        Card(
          key: const ValueKey('school-student-topics'),
          child: Padding(
            padding: const EdgeInsets.all(DesignTokens.space4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Topics to revisit', style: theme.textTheme.titleMedium),
                if (s.showsQuestions)
                  Text(
                    'Tap a topic to see the questions behind it.',
                    style: theme.textTheme.bodySmall,
                  ),
                if (s.missedConcepts.isEmpty)
                  const Text('Nothing stands out right now.'),
                for (final c in s.missedConcepts)
                  s.showsQuestions
                      ? _TopicTile(concept: c, studentKey: studentKey)
                      : ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(c.name),
                          subtitle: Text(_missed(c.missedLast30Days)),
                        ),
              ],
            ),
          ),
        ),
        if (s.notes.isNotEmpty)
          Card(
            key: const ValueKey('school-student-notes'),
            child: Padding(
              padding: const EdgeInsets.all(DesignTokens.space4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Notes', style: theme.textTheme.titleMedium),
                  for (final n in s.notes)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(n.body),
                      subtitle: Text([
                        'from ${n.mine ? 'you' : n.fromName}',
                        n.seen ? 'Seen' : 'Not seen yet',
                      ].join(' · ')),
                    ),
                ],
              ),
            ),
          ),
        TextButton(
          key: const ValueKey('school-student-remove'),
          onPressed: () => _remove(context, ref),
          child: const Text('Remove from class'),
        ),
      ],
    );
  }

  Future<void> _suggest(
      BuildContext context, WidgetRef ref, SchoolClassView view) async {
    final sent = await showDialog<bool>(
      context: context,
      builder: (_) => SchoolSuggestDialog(
        classId: view.id,
        courses: view.courses,
        studentId: studentKey.studentId,
        toName: summary.displayName,
      ),
    );
    if (sent == true) ref.invalidate(schoolStudentProvider(studentKey));
  }

  Future<void> _note(BuildContext context, WidgetRef ref) async {
    final sent = await showDialog<bool>(
      context: context,
      builder: (_) => SchoolNoteDialog(
        studentKey: studentKey,
        studentName: summary.displayName,
      ),
    );
    if (sent == true) ref.invalidate(schoolStudentProvider(studentKey));
  }

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${summary.displayName} from ${summary.className}?'),
        content: const Text(
          "Their class suggestions and notes go. They keep their own progress.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await ref
          .read(schoolServiceProvider)
          .removeStudent(studentKey.classId, studentKey.studentId);
      ref.invalidate(schoolClassProvider(studentKey.classId));
      refreshSchools(ref);
      if (context.mounted) context.pop();
    } catch (e) {
      if (context.mounted) _snack(context, schoolProblemText(e));
    }
  }
}

class _TopicTile extends ConsumerStatefulWidget {
  const _TopicTile({required this.concept, required this.studentKey});

  final MissedConcept concept;
  final SchoolStudentKey studentKey;

  @override
  ConsumerState<_TopicTile> createState() => _TopicTileState();
}

class _TopicTileState extends ConsumerState<_TopicTile> {
  Future<List<ConceptQuestion>>? _questions;

  @override
  Widget build(BuildContext context) {
    final c = widget.concept;
    return ExpansionTile(
      key: ValueKey('school-topic-${c.conceptId}'),
      tilePadding: EdgeInsets.zero,
      title: Text(c.name),
      subtitle: Text(_missed(c.missedLast30Days)),
      onExpansionChanged: (open) {
        if (open && _questions == null) {
          final k = widget.studentKey;
          final questions = ref
              .read(schoolServiceProvider)
              .loadConceptQuestions(k.classId, k.studentId, c.conceptId);
          setState(() {
            _questions = questions;
          });
        }
      },
      children: [
        FutureBuilder<List<ConceptQuestion>>(
          future: _questions,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.all(DesignTokens.space2),
                child: LinearProgressIndicator(),
              );
            }
            if (snap.hasError) return Text(schoolProblemText(snap.error!));
            final qs = snap.data ?? const [];
            if (qs.isEmpty) {
              return const Text('No questions to show for this topic.');
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final q in qs)
                  Padding(
                    padding: const EdgeInsets.only(bottom: DesignTokens.space2),
                    child: Text('• ${q.prompt}'),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Suggest one of the class's courses or lessons to one student, or to the
/// whole class, with a short "why" and an optional date.
class SchoolSuggestDialog extends ConsumerStatefulWidget {
  const SchoolSuggestDialog({
    super.key,
    required this.classId,
    required this.courses,
    required this.toName,
    this.studentId,
  });

  final String classId;
  final List<PeopleItem> courses;

  /// The student's name, or the class's name for the whole class.
  final String toName;
  final String? studentId;

  @override
  ConsumerState<SchoolSuggestDialog> createState() =>
      _SchoolSuggestDialogState();
}

class _SchoolSuggestDialogState extends ConsumerState<SchoolSuggestDialog> {
  PeopleItem? _item;
  final _note = TextEditingController();
  DateTime? _due;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
      initialDate: _due ?? now.add(const Duration(days: 7)),
    );
    if (picked != null) setState(() => _due = picked);
  }

  Future<void> _send() async {
    final item = _item;
    if (item == null) {
      setState(() => _error = 'Choose what to suggest.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final count = await ref.read(schoolServiceProvider).suggest(
            classId: widget.classId,
            studentId: widget.studentId,
            item: item,
            note: _note.text.trim().isEmpty ? null : _note.text.trim(),
            dueOn: _due,
          );
      if (mounted) {
        if (widget.studentId == null) {
          _snack(context,
              count == 1 ? 'Suggested to 1 student' : 'Suggested to $count students');
        }
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = schoolProblemText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.studentId == null
            ? 'Suggest something to everyone in ${widget.toName}'
            : 'Suggest something to ${widget.toName}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DropdownButtonFormField<PeopleItem>(
                key: const ValueKey('school-suggest-item'),
                initialValue: _item,
                isExpanded: true,
                decoration:
                    const InputDecoration(labelText: 'What to study'),
                items: [
                  for (final c in widget.courses)
                    DropdownMenuItem(
                        value: c,
                        child: Text(c.title, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() => _item = v),
              ),
              const SizedBox(height: DesignTokens.space2),
              TextField(
                key: const ValueKey('school-suggest-note'),
                controller: _note,
                maxLength: 280,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Why (optional)',
                  hintText: 'For your test on Friday',
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(_due == null
                        ? 'No date'
                        : 'For ${MaterialLocalizations.of(context).formatMediumDate(_due!)}'),
                  ),
                  TextButton(
                      onPressed: _pickDate, child: const Text('Add a date')),
                ],
              ),
              if (_error != null)
                Semantics(liveRegion: true, child: Text(_error!)),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('school-suggest-send'),
            onPressed: _busy ? null : _send,
            child: const Text('Suggest'),
          ),
        ],
      );
}

/// A teacher's short note to one student. Students can't reply in a class.
class SchoolNoteDialog extends ConsumerStatefulWidget {
  const SchoolNoteDialog({
    super.key,
    required this.studentKey,
    required this.studentName,
  });

  final SchoolStudentKey studentKey;
  final String studentName;

  @override
  ConsumerState<SchoolNoteDialog> createState() => _SchoolNoteDialogState();
}

class _SchoolNoteDialogState extends ConsumerState<SchoolNoteDialog> {
  final _body = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_body.text.trim().isEmpty) {
      setState(() => _error = 'Write a few words first.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(schoolServiceProvider).addNote(
            classId: widget.studentKey.classId,
            studentId: widget.studentKey.studentId,
            body: _body.text.trim(),
          );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = schoolProblemText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Leave ${widget.studentName} a note'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const ValueKey('school-note-body'),
              controller: _body,
              maxLength: 500,
              maxLines: 4,
            ),
            Text(
              "${widget.studentName} sees it in People. Students can't reply "
              'in a class.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (_error != null)
              Semantics(liveRegion: true, child: Text(_error!)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('school-note-send'),
            onPressed: _busy ? null : _send,
            child: const Text('Send'),
          ),
        ],
      );
}
