import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/user.dart';
import 'package:naivisense/features/center_head/widgets/child_assignments_editor.dart';

void main() {
  testWidgets(
    'explicit routine removal preserves other clinician and does not mutate the source',
    (tester) async {
      final original = <Map<String, dynamic>>[
        {
          'therapist_id': 't1',
          'therapy_type': 'speech',
          'schedule': [
            {
              'enrollment_mode': 'offline',
              'days': [1],
              'from_time': '09:00',
              'to_time': '10:00',
            },
            {
              'enrollment_mode': 'online',
              'days': [3],
              'from_time': '14:00',
              'to_time': '15:00',
            },
          ],
        },
        {
          'therapist_id': 't2',
          'therapy_type': 'speech',
          'schedule': [
            {
              'enrollment_mode': 'offline',
              'days': [5],
              'from_time': '11:00',
              'to_time': '12:00',
            },
          ],
        },
      ];
      List<Map<String, dynamic>>? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await editChildAssignments(
                    context,
                    original,
                    const [
                      UserModel(
                        id: 't1',
                        name: 'First',
                        phone: '+919000000001',
                        role: 'therapist',
                      ),
                      UserModel(
                        id: 't2',
                        name: 'Second',
                        phone: '+919000000002',
                        role: 'lead_therapist',
                      ),
                    ],
                    {'speech': 'Speech Therapy'},
                  );
                },
                child: const Text('Edit all'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Edit all'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Remove routine').first);
      await tester.tap(find.text('Remove routine').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply to form'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(result!.length, 2);
      expect((result!.first['schedule'] as List).length, 1);
      expect(result!.first['schedule'][0]['enrollment_mode'], 'online');
      expect(result!.last['therapist_id'], 't2');
      expect((original.first['schedule'] as List).length, 2);
    },
  );
}
