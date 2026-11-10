import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/assessment.dart';
import 'package:naivisense/data/services/error_handler_service.dart';

void main() {
  test(
    'flat monthly API records retain the actual snapshot and measured values',
    () {
      final record = AssessmentModel.fromJson({
        '_id': 'monthly-2',
        'child_id': 'child',
        'type': 'monthly',
        'date': '2026-11-10T10:00:00Z',
        'is_complete': true,
        'domain_scores': {'attention': 67, 'gross_motor': null},
        'overall_score_pct': 67,
        'assessed_by': 't1',
        'domain_data': {
          'attention': {
            'a': {'score': 2},
          },
        },
      });
      expect(record.latest, isNotNull);
      expect(record.latest!.type, 'monthly');
      expect(record.latest!.assessedBy, 't1');
      expect(record.latest!.domainScores.toKeyedMap(), {'attention': 67});
      expect(record.latest!.domainData, isNotNull);
    },
  );
  test(
    'field summaries expose friendly known fields, never submitted values',
    () {
      final details = [
        {
          'loc': ['body', 'email'],
          'input': 'private@example.com',
        },
        {
          'loc': ['body', 'medical', 'private clinical value'],
          'input': 'do not show',
        },
      ];
      expect(
        ErrorHandlerService.validationMessage(details),
        'Please check: Email address, Medical history.',
      );
      expect(
        ErrorHandlerService.validationMessage(details),
        isNot(contains('private')),
      );
    },
  );
}
