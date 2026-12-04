import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/user_concept_state.dart';

void main() {
  group('UserConceptState.computeBandAndConfidence (§8.2)', () {
    test('returns unassessed for 0 evidence', () {
      final res = UserConceptState.computeBandAndConfidence(accuracy: 0.0, evidenceCount: 0);
      expect(res.band, equals(RetrievalBand.unassessed));
      expect(res.confidence, equals(ConceptConfidence.low));
    });

    test('returns needsReinforcement for accuracy < 0.6', () {
      final res = UserConceptState.computeBandAndConfidence(accuracy: 0.5, evidenceCount: 3);
      expect(res.band, equals(RetrievalBand.needsReinforcement));
      expect(res.confidence, equals(ConceptConfidence.medium));
    });

    test('returns developing for 0.6 <= accuracy < 0.85', () {
      final res = UserConceptState.computeBandAndConfidence(accuracy: 0.75, evidenceCount: 4);
      expect(res.band, equals(RetrievalBand.developing));
      expect(res.confidence, equals(ConceptConfidence.medium));
    });

    test('returns wellRetained for accuracy >= 0.85 and evidenceCount >= 3', () {
      final res = UserConceptState.computeBandAndConfidence(accuracy: 0.88, evidenceCount: 3);
      expect(res.band, equals(RetrievalBand.wellRetained));
      expect(res.confidence, equals(ConceptConfidence.medium));
    });

    test('returns wellEstablished for accuracy >= 0.90, evidenceCount >= 5, and high confidence', () {
      final res = UserConceptState.computeBandAndConfidence(accuracy: 0.95, evidenceCount: 6);
      expect(res.band, equals(RetrievalBand.wellEstablished));
      expect(res.confidence, equals(ConceptConfidence.high));
    });
  });

  group('TargetReadiness.evaluate (§9 Formula & Qualitative Bands)', () {
    test('returns notYetAssessed when no concepts or 0 evidence', () {
      final readiness = TargetReadiness.evaluate(
        targetVersionId: 'v1',
        coreConcepts: [
          (conceptId: 'c1', weight: 1.0),
          (conceptId: 'c2', weight: 1.0),
        ],
        userConceptStates: {},
      );

      expect(readiness.band, equals(TargetReadinessBand.notYetAssessed));
      expect(readiness.totalCoreConcepts, equals(2));
      expect(readiness.assessedConceptsCount, equals(0));
      expect(readiness.score, equals(0.0));
      expect(readiness.bandDistribution[RetrievalBand.unassessed], equals(2));
    });

    test('evaluates weighted readiness and assigns strongCoverage when score >= 0.85', () {
      final readiness = TargetReadiness.evaluate(
        targetVersionId: 'v1',
        coreConcepts: [
          (conceptId: 'c1', weight: 1.0),
          (conceptId: 'c2', weight: 1.0),
        ],
        userConceptStates: {
          'c1': UserConceptState(
            userId: 'u1',
            conceptId: 'c1',
            retrievalBand: RetrievalBand.wellEstablished,
            confidence: ConceptConfidence.high,
            evidenceCount: 5,
            weightedCorrect: 5.0,
            weightedTotal: 5.0,
            updatedAt: DateTime.now(),
          ),
          'c2': UserConceptState(
            userId: 'u1',
            conceptId: 'c2',
            retrievalBand: RetrievalBand.wellRetained,
            confidence: ConceptConfidence.medium,
            evidenceCount: 3,
            weightedCorrect: 2.8,
            weightedTotal: 3.0,
            updatedAt: DateTime.now(),
          ),
        },
      );

      // (1.0 * 1.0 + 0.85 * 1.0) / 2.0 = 0.925
      expect(readiness.band, equals(TargetReadinessBand.strongCoverage));
      expect(readiness.score, closeTo(0.925, 0.01));
      expect(readiness.assessedConceptsCount, equals(2));
      expect(readiness.bandDistribution[RetrievalBand.wellEstablished], equals(1));
      expect(readiness.bandDistribution[RetrievalBand.wellRetained], equals(1));
    });

    test('evaluates developing band when 0.60 <= score < 0.85', () {
      final readiness = TargetReadiness.evaluate(
        targetVersionId: 'v1',
        coreConcepts: [
          (conceptId: 'c1', weight: 1.0),
        ],
        userConceptStates: {
          'c1': UserConceptState(
            userId: 'u1',
            conceptId: 'c1',
            retrievalBand: RetrievalBand.developing,
            confidence: ConceptConfidence.medium,
            evidenceCount: 3,
            weightedCorrect: 2.0,
            weightedTotal: 3.0,
            updatedAt: DateTime.now(),
          ),
        },
      );

      expect(readiness.band, equals(TargetReadinessBand.developing));
      expect(readiness.score, closeTo(0.60, 0.01));
    });

    test('evaluates needsReinforcement band when score < 0.60', () {
      final readiness = TargetReadiness.evaluate(
        targetVersionId: 'v1',
        coreConcepts: [
          (conceptId: 'c1', weight: 1.0),
        ],
        userConceptStates: {
          'c1': UserConceptState(
            userId: 'u1',
            conceptId: 'c1',
            retrievalBand: RetrievalBand.needsReinforcement,
            confidence: ConceptConfidence.low,
            evidenceCount: 2,
            weightedCorrect: 0.5,
            weightedTotal: 2.0,
            updatedAt: DateTime.now(),
          ),
        },
      );

      expect(readiness.band, equals(TargetReadinessBand.needsReinforcement));
      expect(readiness.score, closeTo(0.25, 0.01));
    });
  });

  // Same cases as supabase/tests/item_analytics_and_readiness_v2_test.sql,
  // which tests the server's version of this rule.
  group('TargetReadiness.evaluate: little evidence is not weak knowledge', () {
    TargetReadiness evaluate(List<(double right, int given)> answers) {
      final states = <String, UserConceptState>{};
      for (final (i, (right, given)) in answers.indexed) {
        if (given == 0) continue;
        final computed = UserConceptState.computeBandAndConfidence(
          accuracy: right / given,
          evidenceCount: given,
        );
        states['c$i'] = UserConceptState(
          userId: 'u1',
          conceptId: 'c$i',
          retrievalBand: computed.band,
          confidence: computed.confidence,
          evidenceCount: given,
          weightedCorrect: right,
          weightedTotal: given.toDouble(),
          updatedAt: DateTime(2026),
        );
      }
      return TargetReadiness.evaluate(
        targetVersionId: 'v1',
        coreConcepts: [
          for (var i = 0; i < answers.length; i++) (conceptId: 'c$i', weight: 1.0),
        ],
        userConceptStates: states,
      );
    }

    test('no answers: not yet assessed', () {
      expect(evaluate([(0, 0), (0, 0)]).band, TargetReadinessBand.notYetAssessed);
    });

    test('few answers, all right: developing', () {
      final readiness = evaluate([(2, 2), (2, 2), (2, 2), (2, 2)]);
      expect(readiness.band, TargetReadinessBand.developing);
      expect(readiness.bandDistribution[RetrievalBand.needsReinforcement], 0);
    });

    test('concepts not asked about yet are not counted as wrong', () {
      final readiness = evaluate([(1, 1), (1, 1), (0, 0), (0, 0)]);
      expect(readiness.band, TargetReadinessBand.developing);
      expect(readiness.score, closeTo(0.30, 0.001), reason: 'the score is not raised');
    });

    test('mixed: 6 of 8 right is developing, 4 of 8 needs reinforcement', () {
      expect(evaluate([(2, 2), (2, 2), (1, 2), (1, 2)]).band, TargetReadinessBand.developing);
      expect(evaluate([(2, 2), (1, 2), (1, 2), (0, 2)]).band,
          TargetReadinessBand.needsReinforcement);
    });

    test('wrong answers need reinforcement, whether few or many', () {
      expect(evaluate([(0, 2), (0, 2), (0, 2), (0, 2)]).band,
          TargetReadinessBand.needsReinforcement);
      expect(evaluate([(4, 10), (3, 10), (5, 10), (2, 10)]).band,
          TargetReadinessBand.needsReinforcement);
    });

    test('exactly 60% right on three concepts is developing', () {
      expect(evaluate([(3, 5), (3, 5), (3, 5)]).band, TargetReadinessBand.developing);
    });

    test('enough right answers: strong coverage, one or two each: never', () {
      expect(evaluate([(5, 5), (5, 5), (5, 5), (5, 5)]).band, TargetReadinessBand.strongCoverage);
      expect(evaluate([(1, 1), (2, 2), (1, 1), (2, 2)]).band, TargetReadinessBand.developing);
    });
  });
}
