// Regression coverage from a visual QA pass on the Parent Session Detail
// screen. Putting the overview card in a half-width column on tablet/
// desktop (this session's change) made a pre-existing gap real: `_InfoItem`
// (Duration/Mode/Therapist, in a `Wrap`) had no `maxLines`/`overflow` guard
// on the value text, so a longer therapist name overflowed instead of
// eliding once the card got narrower. Fixed with the same `Flexible` +
// ellipsis pattern used elsewhere in this redesign.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naivisense/data/models/session.dart';
import 'package:naivisense/features/parent/screens/session_detail_screen.dart';

SessionModel _session() {
  return SessionModel(
    id: 's1',
    childId: 'c1',
    therapistId: 't1',
    scheduledAt: DateTime(2026, 8, 1, 10, 30),
    endAt: DateTime(2026, 8, 1, 11, 15),
    durationMin: 45,
    type: 'ot',
    mode: 'offline',
    status: 'completed',
    hasPendingAttendance: false,
    notes: const SessionNotes(
      mood: 'happy',
      attentionScore: 7,
      communicationScore: 6,
      motorScore: 8,
      behaviorScore: 5,
      activities: ['Sensory play', 'Balance beam'],
    ),
  );
}

Future<void> _pumpAt(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: SessionDetailScreen(
          session: _session(),
          // Realistically long — this is what actually triggered the
          // overflow, a short placeholder name would not have.
          therapistName: 'Dr. Alexandra Featherstonehaugh-Whitmore',
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('SessionDetailScreen renders without error at mobile (390px)', (
    tester,
  ) async {
    await _pumpAt(tester, 390);
    expect(tester.takeException(), isNull);
  });

  testWidgets('SessionDetailScreen renders without error at tablet (768px)', (
    tester,
  ) async {
    await _pumpAt(tester, 768);
    expect(tester.takeException(), isNull);
  });

  testWidgets('SessionDetailScreen renders without error at desktop (1280px)', (
    tester,
  ) async {
    await _pumpAt(tester, 1280);
    expect(tester.takeException(), isNull);
  });
}
