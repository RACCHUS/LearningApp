import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/people/people_models.dart';
import 'package:learning_pwa/models/people/school_models.dart';
import 'package:learning_pwa/providers/display_name_provider.dart';
import 'package:learning_pwa/providers/people_provider.dart';
import 'package:learning_pwa/providers/school_provider.dart';
import 'package:learning_pwa/screens/people/people_screen.dart';
import 'package:learning_pwa/services/people/people_service.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';
import 'package:learning_pwa/widgets/people/people_forms.dart';
import 'package:learning_pwa/widgets/people/schools_card.dart';

final _schoolPreviewProvider = FutureProvider.autoDispose
    .family<SchoolCodePreview, String>((ref, code) async {
  // Asked again after the age question is answered on this screen.
  ref.watch(peopleOverviewProvider);
  return ref.read(schoolServiceProvider).preview(code);
});

String _names(List<SchoolPerson> people) {
  final names = people.map((p) => p.displayName).toList();
  if (names.length <= 1) return names.join();
  return '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
}

/// `/progress/people/school-join?code=…`: a teacher's link to a school's
/// staff, or a class link for students. Names the class, the school and the
/// teachers, and lists exactly what the teachers will see (plan §7).
class SchoolJoinScreen extends ConsumerWidget {
  const SchoolJoinScreen({super.key, required this.code});

  final String? code;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(peopleSchoolsEnabledProvider);
    final hasAccount = ref.watch(peopleAccountReadyProvider);
    final c = code?.trim() ?? '';
    Widget body;
    if (!enabled) {
      body = const Text("Schools aren't available right now.",
          key: ValueKey('school-join-off'));
    } else if (!hasAccount) {
      body = const Column(
        key: ValueKey('school-join-sign-in'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PeopleSignInNote(),
          SizedBox(height: DesignTokens.space3),
          Text('After signing in, open the class link again.'),
        ],
      );
    } else if (c.isEmpty) {
      body = Text(schoolProblemText(const PeopleProblem('invalid_code')));
    } else {
      body = ref.watch(_schoolPreviewProvider(c)).when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Text(schoolProblemText(e)),
            data: (p) => _JoinBody(code: c, preview: p),
          );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Join a class'),
        actions: const [HelpAction()],
      ),
      body: ListView(
        padding: const EdgeInsets.all(DesignTokens.space4),
        children: [
          Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: DesignTokens.maxCardWidth),
              child: body,
            ),
          ),
        ],
      ),
    );
  }
}

class _JoinBody extends ConsumerStatefulWidget {
  const _JoinBody({required this.code, required this.preview});

  final String code;
  final SchoolCodePreview preview;

  @override
  ConsumerState<_JoinBody> createState() => _JoinBodyState();
}

class _JoinBodyState extends ConsumerState<_JoinBody> {
  final _name = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // The account name may still be loading; fill it in if nothing is typed.
    ref.listenManual<AsyncValue<String?>>(displayNameProvider, (_, next) {
      final name = next.valueOrNull;
      if (name != null && _name.text.isEmpty) _name.text = name;
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(schoolServiceProvider)
          .join(code: widget.code, displayName: _name.text.trim());
      refreshSchools(ref);
      if (mounted) context.go('/progress/people');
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
    final p = widget.preview;
    final theme = Theme.of(context);
    if (!p.valid) {
      return Text(schoolProblemText(const PeopleProblem('invalid_code')),
          key: const ValueKey('school-join-invalid'));
    }
    if (p.age == AgeBand.unknown) return const AgeQuestionCard();
    if (!p.forTeacher && p.age == AgeBand.tooYoung) {
      return const Text('Classes are for students 13 and over.',
          key: ValueKey('school-join-too-young'));
    }
    if (p.forTeacher && p.age != AgeBand.adult) {
      return Text(schoolProblemText(const PeopleProblem('adults_only')),
          key: const ValueKey('school-join-adults-only'));
    }
    if (p.alreadyIn) {
      return Text(
          p.forTeacher
              ? "You're already on ${p.schoolName}'s staff."
              : "You're already in ${p.className}.",
          key: const ValueKey('school-join-already'));
    }
    final teachers = _names(p.teachers);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          p.forTeacher
              ? 'Join ${p.schoolName} as a teacher?'
              : 'Join ${p.className} at ${p.schoolName}?',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: DesignTokens.space2),
        if (p.forTeacher)
          const Text(
            'Teachers make classes and see the students in the classes they '
            'teach, for those classes\' courses only.',
          )
        else ...[
          Text(
            'Your teachers${teachers.isEmpty ? '' : ' ($teachers)'} will see '
            'when you last studied, how many days you studied this week, how '
            'their suggestions are going, and the topics you keep missing in '
            "this class's courses. They won't see your answers, your scores or "
            'anything else you learn.',
            key: const ValueKey('school-join-what-teachers-see'),
          ),
          if (p.courses.isNotEmpty) ...[
            const SizedBox(height: DesignTokens.space2),
            Text('Courses: ${p.courses.map((c) => c.title).join(', ')}'),
          ],
          const SizedBox(height: DesignTokens.space2),
          const Text('You can leave the class at any time in People.'),
        ],
        const SizedBox(height: DesignTokens.space3),
        TextField(
          key: const ValueKey('school-join-name'),
          controller: _name,
          maxLength: 40,
          decoration: InputDecoration(
            labelText: p.forTeacher
                ? 'What to call you'
                : 'Your name in this class',
          ),
        ),
        if (_error != null)
          Semantics(liveRegion: true, child: Text(_error!)),
        const SizedBox(height: DesignTokens.space2),
        FilledButton(
          key: const ValueKey('school-join-go'),
          onPressed: _busy ? null : _join,
          child: Text(p.forTeacher ? 'Join as a teacher' : 'Join class'),
        ),
      ],
    );
  }
}
