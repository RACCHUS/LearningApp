import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/learning_context.dart';
import 'package:learning_pwa/providers/child_profile_provider.dart';
import 'package:learning_pwa/providers/display_name_provider.dart';
import 'package:learning_pwa/providers/learning_context_provider.dart';
import 'package:learning_pwa/providers/people_provider.dart';
import 'package:learning_pwa/providers/school_provider.dart';
import 'package:learning_pwa/services/people/people_service.dart';
import 'package:learning_pwa/services/people/school_service.dart';

/// Answers Manager mode RPCs from a table and records every call, so tests
/// can check exactly what the screens send to the server.
class FakePeopleServer {
  FakePeopleServer([Map<String, Object? Function(Map<String, dynamic>?)>? answers])
      : answers = {...?answers};

  final Map<String, Object? Function(Map<String, dynamic>?)> answers;
  final List<({String fn, Map<String, dynamic>? params})> calls = [];

  /// A refusal the server would raise, such as `not_shared`.
  static Object? Function(Map<String, dynamic>?) refuse(String code) =>
      (_) => throw PeopleProblem(code);

  Future<Object?> _answer(String fn, Map<String, dynamic>? params) async {
    calls.add((fn: fn, params: params));
    final answer = answers[fn];
    if (answer == null) return null;
    return answer(params);
  }

  PeopleService get service => PeopleService.withRpc(_answer);

  /// Schools (Phase 7) answer from the same table and record into [calls].
  SchoolService get schoolService => SchoolService.withRpc(_answer);

  List<Map<String, dynamic>?> paramsOf(String fn) =>
      [for (final c in calls) if (c.fn == fn) c.params];
}

class _StubContexts extends LearningContextsNotifier {
  _StubContexts(List<LearningContext> contexts)
      : super.stub(LearningContextsState(contexts: contexts));
}

/// Overrides for the People screens: switch, account, server, studied items.
/// [enabledOverride] replaces the fixed Manager mode switch, for tests that
/// drive it from the site switch snapshot.
List<Override> peopleOverrides(
  FakePeopleServer server, {
  bool enabled = true,
  Override? enabledOverride,
  bool hasAccount = true,
  bool replies = false,
  bool groupTools = false,
  bool organisations = false,
  bool schools = false,
  List<LearningContext> contexts = const [],
  String displayName = 'Sam',
}) =>
    [
      enabledOverride ?? peopleFeatureEnabledProvider.overrideWithValue(enabled),
      peopleAccountReadyProvider.overrideWithValue(hasAccount),
      peopleRepliesEnabledProvider.overrideWithValue(enabled && replies),
      peopleGroupToolsEnabledProvider.overrideWithValue(enabled && groupTools),
      peopleOrganisationsEnabledProvider.overrideWithValue(enabled && organisations),
      peopleSchoolsEnabledProvider.overrideWithValue(enabled && schools),
      peopleServiceProvider.overrideWithValue(server.service),
      schoolServiceProvider.overrideWithValue(server.schoolService),
      learningContextsProvider.overrideWith((_) => _StubContexts(contexts)),
      displayNameProvider.overrideWith((_) async => displayName),
      // Children's profiles (CP-1) are tested on their own.
      isChildProfileProvider.overrideWithValue(false),
      childProfilesOverviewProvider.overrideWith((_) async => null),
    ];

Widget peopleApp(List<Override> overrides, Widget home) => ProviderScope(
      overrides: overrides,
      child: MaterialApp(home: home),
    );
