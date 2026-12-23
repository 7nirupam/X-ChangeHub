import 'package:xchangehub/services/completion_rewards.dart';
import 'package:xchangehub/screens/growth/learn.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xchangehub/screens/growth/coach.dart';
import 'package:xchangehub/services/growth.dart';

class FakeHub extends Growth {
  FakeHub(this.owner, {this.stage = 0, this.lesson = true, this.passed = false})
    : super(false) {
    data = {
      'premium': true,
      'expires': DateTime.now().millisecondsSinceEpoch + 600000,
      'path': <String, dynamic>{
        'profile': {'goal': 'DevOps'},
      },
    };
  }
  @override
  final String owner;
  final int stage;
  final bool lesson, passed;
  @override
  Future<dynamic> request(
    String endpoint, [
    Data body = const {},
    String? bearer,
  ]) async => {
    'stage': stage,
    'revision': 3,
    'ready': true,
    'remaining': 900,
    if (lesson)
      'lesson': {
        'title': 'Automation',
        'passed': passed,
        'challenge': 'Create a pipeline',
        'rubric': 'Include tests',
        'lesson': 'Practice',
        'quiz': [
          for (int i = 0; i < 3; i++)
            {
              'question': 'Task $i',
              'choices': ['A', 'B', 'C', 'D'],
            },
        ],
      },
  };
}

void main() {
  test('mentor selector is sent for every action and never on other calls', () {
    for (final kind in ['view', 'lesson', 'review', 'grade', 'chat']) {
      expect(mobileRequest('mentor', {'kind': kind})['provider'], 'jarvislabs');
    }
    expect(mobileRequest('account', {}).containsKey('provider'), false);
  });
  testWidgets('a restart resumes the quiz only for the same member', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(360, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    Future<void> show(FakeHub h) async {
      await t.pumpWidget(const SizedBox());
      await t.pumpAndSettle();
      await t.pumpWidget(MaterialApp(home: CareerCoach(h)));
      await t.pumpAndSettle();
    }

    await show(FakeHub('a'));
    await t.tap(find.text('B'));
    await t.pumpAndSettle();
    await t.tap(find.text('Next question'));
    await t.pumpAndSettle();
    await show(FakeHub('a'));
    expect(find.text('2. Task 1'), findsOneWidget);
    await show(FakeHub('b'));
    expect(find.text('1. Task 0'), findsOneWidget);
    await show(FakeHub('a', stage: 2, lesson: false));
    expect(find.text('2/5'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline), findsNWidgets(2));
    expect(find.byIcon(Icons.check_rounded), findsNWidgets(2));
  });

  testWidgets('assignment draft and final badges survive navigation', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    Future<void> show(FakeHub h) async {
      await t.pumpWidget(const SizedBox());
      await t.pumpAndSettle();
      await t.pumpWidget(MaterialApp(home: CareerCoach(h)));
      await t.pumpAndSettle();
    }

    await show(FakeHub('a', passed: true));
    await t.scrollUntilVisible(
      find.byType(TextField),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await t.enterText(find.byType(TextField), 'My CI example');
    await t.pumpAndSettle();
    await show(FakeHub('a', passed: true));
    await t.scrollUntilVisible(
      find.byType(TextField),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('My CI example'), findsOneWidget);
    await show(FakeHub('b', passed: true));
    await t.scrollUntilVisible(
      find.byType(TextField),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('My CI example'), findsNothing);
    await show(FakeHub('a', stage: 5, lesson: false));
    expect(find.text('ALL BADGES EARNED'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline), findsNothing);
  });
  testWidgets('weekly practice is separate from graded progress', (t) async {
    SharedPreferences.setMockInitialValues({});
    final h = FakeHub('a');
    h.path!['result'] = {
      'weeks': List.generate(
        4,
        (i) => {
          'read': 'Read $i',
          'practice': 'Try',
          'project': 'Build',
          'peer': 'Review',
        },
      ),
    };
    Future<void> show() async {
      await t.pumpWidget(const SizedBox());
      await t.pumpAndSettle();
      await t.pumpWidget(MaterialApp(home: Roadmap(h)));
      await t.pumpAndSettle();
    }

    await show();
    await t.tap(find.text('Week 2'));
    await t.pumpAndSettle();
    await t.tap(find.text('Read 1'));
    await t.pumpAndSettle();
    await show();
    expect(find.text('Read 1'), findsOneWidget);
    expect(find.textContaining('1 of 16'), findsOneWidget);
  });

  test('closed exchanges skip rewards and invalid transitions fail', () {
    final row = {'requesterId': 'a', 'teacherId': 'b', 'status': 'accepted'};
    expect(shouldCompleteExchange(row, 'a', 'b'), isTrue);
    expect(shouldCompleteExchange(row, 'b', 'a'), isTrue);
    row['status'] = 'completed';
    expect(shouldCompleteExchange(row, 'a', 'b'), isFalse);
    expect(() => shouldCompleteExchange(row, 'c', 'b'), throwsStateError);
    row['status'] = 'cancelled';
    expect(() => shouldCompleteExchange(row, 'a', 'b'), throwsStateError);
  });
}
