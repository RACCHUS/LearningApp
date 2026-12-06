import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/curriculum_node.dart';
import '../models/knowledge_concept.dart';
import '../models/learning_target.dart';
import '../services/analytics/feature_failures.dart';
import '../services/learning_target_service.dart';
import 'product_telemetry_provider.dart';

final learningTargetServiceProvider = Provider<LearningTargetService>((ref) {
  final failures = ref.watch(featureFailureReporterProvider);
  return LearningTargetService(
    onListFailed: failures.libraryReadFailed,
    onTargetFailed: (error) => failures.report(ObservedFeature.goal, error),
  );
});

final targetsListProvider =
    FutureProvider.family<
      List<LearningTarget>,
      ({TargetType? type, List<TargetType>? types, String? search})
    >((ref, args) async {
      final service = ref.watch(learningTargetServiceProvider);
      return service.getTargets(
        type: args.type,
        types: args.types,
        search: args.search,
      );
    });

/// Goals with something to study, or null when that could not be checked.
final targetIdsWithContentProvider = FutureProvider<Set<String>?>(
  (ref) => ref.watch(learningTargetServiceProvider).getTargetIdsWithContent(),
);

/// Published goals that have something to study, ordered by title. Empty
/// when that could not be checked. Learn's zero state picks its examples
/// from these (`lib/widgets/learn/example_goals.dart`).
final goalsWithContentProvider = FutureProvider<List<LearningTarget>>((
  ref,
) async {
  final ids = await ref.watch(targetIdsWithContentProvider.future);
  if (ids == null || ids.isEmpty) return const [];
  return ref.watch(learningTargetServiceProvider).getTargetsByIds(ids);
});

/// Eligible official and reviewed community records for goal-form suggestions.
final targetSuggestionsProvider =
    FutureProvider.family<List<LearningTarget>, TargetType>((ref, type) async {
      return ref
          .watch(learningTargetServiceProvider)
          .getSuggestionTargets(type: type);
    });

final targetDetailProvider = FutureProvider.family<LearningTarget?, String>((
  ref,
  id,
) async {
  final service = ref.watch(learningTargetServiceProvider);
  return service.getTarget(id);
});

final targetVersionProvider = FutureProvider.family<TargetVersion?, String>((
  ref,
  targetId,
) async {
  final service = ref.watch(learningTargetServiceProvider);
  return service.getLatestVersion(targetId);
});

final targetCurriculumNodesProvider =
    FutureProvider.family<List<CurriculumNode>, String>((ref, versionId) async {
      final service = ref.watch(learningTargetServiceProvider);
      return service.getCurriculumNodes(versionId);
    });

final conceptDetailProvider = FutureProvider.family<KnowledgeConcept?, String>((
  ref,
  conceptId,
) async {
  final service = ref.watch(learningTargetServiceProvider);
  return service.getConcept(conceptId);
});

final searchConceptsProvider =
    FutureProvider.family<List<KnowledgeConcept>, String>((ref, query) async {
      final service = ref.watch(learningTargetServiceProvider);
      return service.searchConcepts(query: query);
    });

final nodeLessonsProvider =
    FutureProvider.family<List<CurriculumNodeLesson>, String>((
      ref,
      nodeId,
    ) async {
      final service = ref.watch(learningTargetServiceProvider);
      return service.getNodeLessons(nodeId);
    });
