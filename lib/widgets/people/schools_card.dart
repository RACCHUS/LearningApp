import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/people/people_models.dart';
import 'package:learning_pwa/models/people/school_models.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/display_name_provider.dart';
import 'package:learning_pwa/providers/learning_context_provider.dart';
import 'package:learning_pwa/providers/school_provider.dart';
import 'package:learning_pwa/services/people/people_service.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/people/people_forms.dart';

/// The line on the class screens and in the school agreement (plan §6).
const schoolPurposeLine =
    'For helping students learn. Not for grades or discipline.';

/// What a class's teachers see, in the same words wherever it is shown.
const schoolTeachersSeeLine =
    'Your teachers see: when you last studied, days this week, their '
    "suggestions, topics to revisit in this class's courses";

/// Plain words for a refusal from the school functions.
String schoolProblemText(Object error) {
  final code = error is PeopleProblem ? error.code : '';
  return switch (code) {
    'account_required' => 'Schools need a signed-in account.',
    'feature_disabled' => "Schools aren't available right now.",
    'school_not_active' =>
      "This school can't do this until its agreement is in place.",
    'invalid_code' =>
      "This code has ended or isn't right. Ask for a new one.",
    'invalid_name' => 'Say what to call you, up to 40 characters.',
    'too_young' => 'Classes are for students 13 and over.',
    'already_member' => "You're already in.",
    'student_here' =>
      "You're a student at this school, so you can't join its staff.",
    'staff_here' =>
      "You're on this school's staff, so you can't join a class as a student.",
    'class_full' => 'This class is full.',
    'authority_needed' => "Tick the box to say you're authorised first.",
    'invalid_school' =>
      "Give the school's name and legal name, and say what to call you.",
    'too_many_schools' =>
      "You've asked to set up as many schools as you can for now.",
    'too_many_codes' =>
      'There are as many open codes as there can be. Cancel one first.',
    'invalid_class' => 'Give the class a name, up to 60 characters.',
    'too_many_classes' => 'This school has as many classes as it can.',
    'not_allowed' => "You can't do this here.",
    'item_not_available' =>
      "That can't be suggested: only published goals, courses and lessons can.",
    'course_not_in_group' => "Choose one of the class's courses.",
    'invalid_assignment' =>
      'Keep the note to 280 characters, and the date within a year.',
    'nobody_to_suggest' =>
      'There are no students in this class to suggest it to yet.',
    'too_many_suggestions' =>
      "You've made as many suggestions to this class as you can.",
    'invalid_note' => 'Write a note of up to 500 characters.',
    'too_many_notes' =>
      "You've left this student as many notes this month as you can.",
    'confirmation_required' => 'Type END to confirm.',
    'administrator_required' => 'Only an administrator can do this.',
    'legal_review_required' => 'Record the legal review first.',
    'review_details_required' =>
      'Fill in the reviewer, a summary of at least 20 characters, and a reference.',
    'agreement_details_required' =>
      'Fill in the signatory, their title, the version and a reference. '
          'An end date must be in the future.',
    'not_waiting' => "This school isn't waiting for an agreement.",
    _ => peopleProblemText(error),
  };
}

/// The link a code is sent as. The fragment keeps the code out of server logs.
String schoolJoinLink(String code, [Uri? base]) {
  final b = base ?? Uri.base;
  return '${b.scheme}://${b.authority}${b.path}'
      '#/progress/people/school-join?code=${Uri.encodeQueryComponent(code)}';
}

String _names(List<SchoolPerson> people) {
  final names = people.map((p) => p.displayName).toList();
  if (names.length <= 1) return names.join();
  return '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
}

void _snack(BuildContext context, String text) =>
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(text)));

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          ),
        ],
      ),
    ) ==
    true;

/// People › Schools, for school owners and teachers (plan §13). Shown while
/// the switch is on for adults, and whenever the person is on a school's
/// staff, so they can always leave it or end the agreement.
class SchoolsCard extends ConsumerWidget {
  const SchoolsCard({super.key, required this.isAdult});

  final bool isAdult;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = ref.watch(mySchoolsProvider).valueOrNull ?? MySchools.empty;
    final canStart = mine.enabled && isAdult;
    if (!canStart && mine.schools.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      key: const ValueKey('people-schools'),
      padding: const EdgeInsets.only(top: DesignTokens.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Schools', style: theme.textTheme.titleMedium),
              ),
              if (canStart)
                OutlinedButton.icon(
                  key: const ValueKey('people-school-request'),
                  onPressed: () => _request(context, ref),
                  icon: const Icon(Icons.school_outlined),
                  label: const Text('Set up a school'),
                ),
            ],
          ),
          const SizedBox(height: DesignTokens.space1),
          Text(schoolPurposeLine, style: theme.textTheme.bodySmall),
          for (final s in mine.schools) _SchoolTile(school: s),
        ],
      ),
    );
  }

  Future<void> _request(BuildContext context, WidgetRef ref) async {
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => const RequestSchoolDialog(),
    );
    if (done == true) refreshSchools(ref);
  }
}

class _SchoolTile extends ConsumerWidget {
  const _SchoolTile({required this.school});

  final School school;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final s = school;
    final teachers = s.staff.where((p) => !p.isMe).toList();
    return Card(
      key: ValueKey('people-school-${s.id}'),
      child: Padding(
        padding: const EdgeInsets.all(DesignTokens.space4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.name, style: theme.textTheme.titleSmall),
            Text(s.iOwn ? 'You set it up' : 'You teach here',
                style: theme.textTheme.bodySmall),
            const SizedBox(height: DesignTokens.space2),
            if (s.waiting)
              const Text(
                "Waiting for the school's agreement. The school signs an "
                'agreement with LearningApp before any class can start. '
                "We'll be in touch by email.",
                key: ValueKey('people-school-waiting'),
              )
            else if (s.status == 'ended')
              const Text("This school's agreement has ended.")
            else if (!s.usable)
              const Text(
                "Schools aren't available right now, so classes are paused. "
                'You can still leave, or end the agreement.',
                key: ValueKey('people-school-paused'),
              ),
            if (s.iOwn && !s.waiting) ...[
              const SizedBox(height: DesignTokens.space2),
              Text('Teachers', style: theme.textTheme.labelLarge),
              if (teachers.isEmpty) const Text('No other teachers yet.'),
              for (final t in teachers)
                ListTile(
                  key: ValueKey('people-school-staff-${t.userId}'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: const Icon(Icons.person_outline),
                  title: Text(t.displayName),
                  trailing: PopupMenuButton<String>(
                    tooltip: 'More for ${t.displayName}',
                    onSelected: (v) => v == 'hand'
                        ? _handOver(context, ref, t)
                        : _removeStaff(context, ref, t),
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                          value: 'hand', child: Text('Hand the school over')),
                      PopupMenuItem(value: 'remove', child: Text('Remove')),
                    ],
                  ),
                ),
              if (s.usable)
                TextButton.icon(
                  key: ValueKey('people-school-add-teacher-${s.id}'),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => SchoolCodeDialog.teacher(school: s),
                  ),
                  icon: const Icon(Icons.person_add_alt_outlined),
                  label: const Text('Add a teacher'),
                ),
            ],
            if (!s.waiting) ...[
              const SizedBox(height: DesignTokens.space2),
              Text('Classes', style: theme.textTheme.labelLarge),
              if (s.classes.isEmpty) const Text('No classes yet.'),
              for (final c in s.classes)
                ListTile(
                  key: ValueKey('people-school-class-${c.id}'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: const Icon(Icons.groups_outlined),
                  title: Text(c.name),
                  subtitle: Text(c.studentCount == 1
                      ? '1 student'
                      : '${c.studentCount} students'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: s.usable
                      ? () => context.push('/progress/people/class/${c.id}')
                      : null,
                ),
              if (s.usable)
                TextButton.icon(
                  key: ValueKey('people-school-make-class-${s.id}'),
                  onPressed: () => _makeClass(context, ref),
                  icon: const Icon(Icons.add),
                  label: const Text('Make a class'),
                ),
            ],
            const SizedBox(height: DesignTokens.space2),
            Wrap(
              spacing: DesignTokens.space2,
              children: [
                if (s.iOwn)
                  TextButton(
                    key: ValueKey('people-school-end-${s.id}'),
                    onPressed: () => _end(context, ref),
                    child: Text(s.waiting
                        ? 'Cancel this request'
                        : "End the school's agreement"),
                  )
                else
                  TextButton(
                    key: ValueKey('people-school-leave-${s.id}'),
                    onPressed: () => _leave(context, ref),
                    child: const Text('Leave this school'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _makeClass(BuildContext context, WidgetRef ref) async {
    final id = await showDialog<String>(
      context: context,
      builder: (_) => ClassCoursesDialog(school: school),
    );
    if (id == null) return;
    refreshSchools(ref);
    if (context.mounted) context.push('/progress/people/class/$id');
  }

  Future<void> _handOver(
      BuildContext context, WidgetRef ref, SchoolPerson t) async {
    if (!await _confirm(
      context,
      title: 'Hand ${school.name} over to ${t.displayName}?',
      body: '${t.displayName} becomes the person in charge of the school here. '
          'You stay as a teacher.',
      action: 'Hand over',
    )) {
      return;
    }
    try {
      await ref.read(schoolServiceProvider).handOver(school.id, t.userId);
      refreshSchools(ref);
    } catch (e) {
      if (context.mounted) _snack(context, schoolProblemText(e));
    }
  }

  Future<void> _removeStaff(
      BuildContext context, WidgetRef ref, SchoolPerson t) async {
    if (!await _confirm(
      context,
      title: 'Remove ${t.displayName}?',
      body: '${t.displayName} stops teaching at ${school.name} and no longer '
          'sees any class here.',
      action: 'Remove',
    )) {
      return;
    }
    try {
      await ref.read(schoolServiceProvider).removeStaff(school.id, t.userId);
      refreshSchools(ref);
    } catch (e) {
      if (context.mounted) _snack(context, schoolProblemText(e));
    }
  }

  Future<void> _leave(BuildContext context, WidgetRef ref) async {
    final me = school.staff.where((p) => p.isMe).firstOrNull;
    if (!await _confirm(
      context,
      title: 'Leave ${school.name}?',
      body: 'You stop teaching here and no longer see any class at '
          '${school.name}.',
      action: 'Leave',
    )) {
      return;
    }
    try {
      // A teacher's list of staff is empty: their own id comes from the
      // sign-in. The server lets anyone remove themselves.
      await ref.read(schoolServiceProvider).removeStaff(
          school.id, me?.userId ?? ref.read(_myUserIdProvider) ?? '');
      refreshSchools(ref);
    } catch (e) {
      if (context.mounted) _snack(context, schoolProblemText(e));
    }
  }

  Future<void> _end(BuildContext context, WidgetRef ref) async {
    final ended = await showDialog<bool>(
      context: context,
      builder: (_) => EndSchoolDialog(school: school),
    );
    if (ended == true) refreshSchools(ref);
  }
}

/// The signed-in person's id, for leaving a school's staff.
final _myUserIdProvider = Provider<String?>((ref) {
  final auth = ref.watch(authProvider);
  return auth is AuthSuccess ? auth.user.id : null;
});

/// People › Your classes, for students (plan §7). Shown whenever the person
/// is in a class, whatever the switch says, so they can always leave.
class YourClassesCard extends ConsumerWidget {
  const YourClassesCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final classes =
        ref.watch(mySchoolsProvider).valueOrNull?.classes ?? const [];
    if (classes.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      key: const ValueKey('people-your-classes'),
      padding: const EdgeInsets.only(bottom: DesignTokens.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Your classes', style: theme.textTheme.titleMedium),
          const SizedBox(height: DesignTokens.space2),
          for (final c in classes)
            Card(
              key: ValueKey('people-student-class-${c.id}'),
              child: Padding(
                padding: const EdgeInsets.all(DesignTokens.space4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${c.name} at ${c.schoolName}',
                        style: theme.textTheme.titleSmall),
                    if (c.teachers.isNotEmpty)
                      Text('Teachers: ${_names(c.teachers)}'),
                    if (c.courses.isNotEmpty)
                      Text('Courses: ${c.courses.map((i) => i.title).join(', ')}'),
                    const SizedBox(height: DesignTokens.space2),
                    Text(schoolTeachersSeeLine,
                        style: theme.textTheme.bodySmall),
                    const SizedBox(height: DesignTokens.space2),
                    TextButton(
                      key: ValueKey('people-leave-class-${c.id}'),
                      onPressed: () => _leave(context, ref, c),
                      child: const Text('Leave class'),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _leave(
      BuildContext context, WidgetRef ref, StudentClass c) async {
    if (!await _confirm(
      context,
      title: 'Leave ${c.name}?',
      body: 'Your teachers will no longer see your progress, and their '
          'suggestions and notes go. Your own progress stays.',
      action: 'Leave class',
    )) {
      return;
    }
    try {
      await ref.read(schoolServiceProvider).leaveClass(c.id);
      refreshSchools(ref);
    } catch (e) {
      if (context.mounted) _snack(context, schoolProblemText(e));
    }
  }
}

/// Set up a school: it waits for the signed agreement (plan §5).
class RequestSchoolDialog extends ConsumerStatefulWidget {
  const RequestSchoolDialog({super.key});

  @override
  ConsumerState<RequestSchoolDialog> createState() =>
      _RequestSchoolDialogState();
}

class _RequestSchoolDialogState extends ConsumerState<RequestSchoolDialog> {
  final _name = TextEditingController();
  final _legal = TextEditingController();
  final _me = TextEditingController();
  bool _authorised = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // The account name may still be loading; fill it in if nothing is typed.
    ref.listenManual<AsyncValue<String?>>(displayNameProvider, (_, next) {
      final name = next.valueOrNull;
      if (name != null && _me.text.isEmpty) _me.text = name;
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _name.dispose();
    _legal.dispose();
    _me.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(schoolServiceProvider).requestSchool(
            name: _name.text.trim(),
            legalName: _legal.text.trim(),
            displayName: _me.text.trim(),
            hasAuthority: _authorised,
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
        title: const Text('Set up a school'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                key: const ValueKey('people-school-name'),
                controller: _name,
                maxLength: 80,
                decoration: const InputDecoration(labelText: 'School name'),
              ),
              TextField(
                key: const ValueKey('people-school-legal-name'),
                controller: _legal,
                maxLength: 160,
                decoration: const InputDecoration(
                    labelText: "The school's legal name"),
              ),
              TextField(
                key: const ValueKey('people-school-my-name'),
                controller: _me,
                maxLength: 40,
                decoration:
                    const InputDecoration(labelText: 'What to call you'),
              ),
              CheckboxListTile(
                key: const ValueKey('people-school-authority'),
                contentPadding: EdgeInsets.zero,
                value: _authorised,
                onChanged: (v) => setState(() => _authorised = v ?? false),
                title: const Text(
                    'I am authorised to set this up for the school'),
              ),
              const Text(
                'The school signs an agreement with LearningApp before any '
                'class can start.',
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
            onPressed: _busy ? null : _send,
            child: const Text('Set up'),
          ),
        ],
      );
}

/// A one-use teacher link (7 days) or a class link for students (30 days).
/// The code is shown once; the server keeps only its hash.
class SchoolCodeDialog extends ConsumerStatefulWidget {
  const SchoolCodeDialog.teacher({super.key, required School this.school})
      : classId = null,
        className = null;

  const SchoolCodeDialog.forClass({
    super.key,
    required String this.classId,
    required String this.className,
  }) : school = null;

  final School? school;
  final String? classId;
  final String? className;

  @override
  ConsumerState<SchoolCodeDialog> createState() => _SchoolCodeDialogState();
}

class _SchoolCodeDialogState extends ConsumerState<SchoolCodeDialog> {
  String? _link;
  bool _busy = false;
  String? _error;

  bool get _teacher => widget.school != null;

  Future<void> _make() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final service = ref.read(schoolServiceProvider);
      final code = _teacher
          ? await service.createTeacherCode(widget.school!.id)
          : await service.createClassCode(widget.classId!);
      if (mounted) setState(() => _link = schoolJoinLink(code.code));
    } catch (e) {
      if (mounted) setState(() => _error = schoolProblemText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final link = _link;
    return AlertDialog(
      title: Text(_teacher
          ? 'Add a teacher to ${widget.school!.name}'
          : 'Class code for ${widget.className}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_teacher
                ? 'They join as a teacher: they can make classes and see the '
                    'students in the classes they teach.'
                : 'Students aged 13 and over join this class with the link. '
                    'Before joining, they see what you will see.'),
            if (link != null) ...[
              const SizedBox(height: DesignTokens.space3),
              SelectableText(link, key: const ValueKey('people-school-link')),
              const SizedBox(height: DesignTokens.space2),
              Text(_teacher
                  ? 'Send this link only to the teacher you mean. It works '
                      'once, for 7 days.'
                  : 'Share it only with your class. It works for 30 days.'),
            ],
            if (_error != null)
              Semantics(liveRegion: true, child: Text(_error!)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(link == null ? 'Cancel' : 'Done'),
        ),
        if (link == null)
          FilledButton(
            key: const ValueKey('people-school-make-link'),
            onPressed: _busy ? null : _make,
            child: const Text('Make a link'),
          )
        else
          FilledButton.tonal(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: link));
              if (context.mounted) _snack(context, 'Link copied');
            },
            child: const Text('Copy link'),
          ),
      ],
    );
  }
}

/// End the school's agreement: type END (plan §13). The server deletes every
/// class and everything teachers can see; students keep their own progress.
class EndSchoolDialog extends ConsumerStatefulWidget {
  const EndSchoolDialog({super.key, required this.school});

  final School school;

  @override
  ConsumerState<EndSchoolDialog> createState() => _EndSchoolDialogState();
}

class _EndSchoolDialogState extends ConsumerState<EndSchoolDialog> {
  final _confirmText = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _confirmText.dispose();
    super.dispose();
  }

  Future<void> _end() async {
    if (_confirmText.text.trim() != 'END') {
      setState(() => _error = 'Type END to confirm.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(schoolServiceProvider).endAgreement(widget.school.id);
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
        title: Text(widget.school.waiting
            ? 'Cancel the request for ${widget.school.name}?'
            : "End ${widget.school.name}'s agreement?"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This deletes every class at ${widget.school.name} and '
              'everything teachers can see. Students keep their own progress. '
              "It can't be undone. Type END to confirm.",
            ),
            TextField(
              key: const ValueKey('people-school-end-confirm'),
              controller: _confirmText,
              autocorrect: false,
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
            key: const ValueKey('people-school-end-go'),
            onPressed: _busy ? null : _end,
            child: const Text('End agreement'),
          ),
        ],
      );
}

/// Make a class, or change its courses: 1 to 20 published goals, courses or
/// lessons. Students see and share nothing outside them here.
class ClassCoursesDialog extends ConsumerStatefulWidget {
  const ClassCoursesDialog({super.key, required School this.school})
      : classView = null;

  const ClassCoursesDialog.edit({
    super.key,
    required SchoolClassView this.classView,
  }) : school = null;

  final School? school;
  final SchoolClassView? classView;

  @override
  ConsumerState<ClassCoursesDialog> createState() =>
      _ClassCoursesDialogState();
}

class _ClassCoursesDialogState extends ConsumerState<ClassCoursesDialog> {
  final _name = TextEditingController();
  late Set<PeopleItem> _chosen;
  bool _busy = false;
  String? _error;

  bool get _creating => widget.classView == null;

  @override
  void initState() {
    super.initState();
    _chosen = {...?widget.classView?.courses};
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  List<PeopleItem> _choices() {
    final out = <PeopleItem>[...?widget.classView?.courses];
    for (final i
        in shareableItems(ref.read(learningContextsProvider).contexts)) {
      if (!out.contains(i)) out.add(i);
    }
    return out;
  }

  Future<void> _save() async {
    if (_chosen.isEmpty) {
      setState(() => _error = peopleProblemText(
          const PeopleProblem('choose_one_to_twenty_courses')));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final service = ref.read(schoolServiceProvider);
      if (_creating) {
        final id = await service.createClass(
          schoolId: widget.school!.id,
          name: _name.text.trim(),
          courses: _chosen.toList(),
        );
        if (mounted) Navigator.of(context).pop(id);
      } else {
        await service.setClassCourses(
            widget.classView!.id, _chosen.toList());
        if (mounted) Navigator.of(context).pop(widget.classView!.id);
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
  Widget build(BuildContext context) {
    final choices = _choices();
    return AlertDialog(
      title: Text(_creating
          ? 'Make a class'
          : 'Class courses for ${widget.classView!.name}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_creating)
              TextField(
                key: const ValueKey('people-class-name'),
                controller: _name,
                maxLength: 60,
                decoration: const InputDecoration(labelText: 'Class name'),
              ),
            const Text(
              "Class courses. You see students' progress in these courses "
              'only.',
            ),
            if (choices.isEmpty)
              const Text(
                  'Start the goal or course yourself first, then choose it here.'),
            for (final c in choices)
              CheckboxListTile(
                key: ValueKey('people-class-course-${c.id}'),
                contentPadding: EdgeInsets.zero,
                value: _chosen.contains(c),
                title: Text(c.title),
                onChanged: (v) => setState(() {
                  if (v == true) {
                    _chosen.add(c);
                  } else {
                    _chosen.remove(c);
                  }
                }),
              ),
            if (_error != null)
              Semantics(liveRegion: true, child: Text(_error!)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('people-class-save'),
          onPressed: _busy ? null : _save,
          child: Text(_creating ? 'Make class' : 'Save'),
        ),
      ],
    );
  }
}
