import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/data_snapshot.dart';
import 'package:learning_pwa/services/reset_service.dart';

Map<String, dynamic> row(
  String scope, {
  String? revertedAt,
  String? expires,
}) => {
  'id': 'a0110000-0000-4000-8000-000000000099',
  'user_id': 'a0110000-0000-4000-8000-000000000001',
  'scope': scope,
  'target_id': scope == 'all' ? null : 'a0110000-0000-4000-8000-0000000000c1',
  'target_name': 'Algebra',
  'summary': {'progress_rows': 3, 'course_progress': 1},
  'reason': null,
  'created_at': '2026-12-01T10:00:00+00:00',
  'expires_at': expires ?? '2099-12-31T10:00:00+00:00',
  'reverted_at': revertedAt,
};

void main() {
  group('ANA-011 reset history mapping', () {
    test('each server scope maps to its Reset Center type', () {
      expect(
        snapshotFromResetRow(row('skill')).snapshotType,
        SnapshotType.skillReset,
      );
      expect(
        snapshotFromResetRow(row('career_path')).snapshotType,
        SnapshotType.careerReset,
      );
      expect(
        snapshotFromResetRow(row('course')).snapshotType,
        SnapshotType.courseReset,
      );
      expect(
        snapshotFromResetRow(row('target')).snapshotType,
        SnapshotType.targetReset,
      );
      expect(
        snapshotFromResetRow(row('all')).snapshotType,
        SnapshotType.fullReset,
      );
    });

    test('an open, unexpired reset can be reverted', () {
      final s = snapshotFromResetRow(row('course'));
      expect(s.canRevert, isTrue);
      expect(s.targetName, 'Algebra');
      expect(s.snapshotData['progress_rows'], 3);
    });

    test('reverted or expired resets cannot', () {
      expect(
        snapshotFromResetRow(
          row('course', revertedAt: '2026-12-01T11:00:00Z'),
        ).canRevert,
        isFalse,
      );
      expect(
        snapshotFromResetRow(
          row('course', expires: '2026-01-01T00:00:00Z'),
        ).canRevert,
        isFalse,
      );
    });
  });

  test('ANA-011 guard: reset and revert only go through the server RPCs', () {
    final source = File('lib/services/reset_service.dart').readAsStringSync();
    // Direct table writes from the browser were refused or untrusted.
    expect(source, isNot(contains('.from(')));
    for (final rpc in [
      'reset_my_progress',
      'revert_my_reset',
      'list_my_progress_resets',
    ]) {
      expect(source, contains("'$rpc'"));
    }
  });
}
