import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xchangehub/models/learning_plan_model.dart';
import 'package:xchangehub/services/studio.dart';

void main() {
  test('LearningPlan model initialization smoke test', () {
    final plan = LearningPlan(
      planId: 'smoke_test_plan',
      exchangeId: 'smoke_test_exchange',
      mentorId: 'mentor_1',
      learnerId: 'learner_1',
      skillName: 'Flutter',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    expect(plan.planId, 'smoke_test_plan');
    expect(plan.status, LearningPlanStatus.draft);
  });

  testWidgets('video launch failure keeps the learner in the app', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () => openStudio(context, 'exchange', 'practice'),
        child: const Text('Join'),
      ),
    ))));
    await tester.tap(find.text('Join'));
    await tester.pump();
    expect(find.textContaining('Unable to open Studio'), findsOneWidget);
    expect(find.text('Join'), findsOneWidget);
  });
}
