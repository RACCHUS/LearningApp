import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/providers/study_provider.dart';

/// Study session state without a server. A lesson opens straight in the
/// reader and starts a session, so every test that shows a lesson needs one.
class FakeStudyNotifier extends StateNotifier<StudyState>
    implements StudyNotifier {
  FakeStudyNotifier() : super(StudyState.initial());

  @override
  void resetStudySession() => state = StudyState.initial();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
