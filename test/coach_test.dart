import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xchangehub/services/growth.dart';
import 'package:xchangehub/screens/growth/coach.dart';

class Fixture extends Growth {
  @override
  String get owner => 'fixture';
  Fixture() : super(false) {
    data = {
      'premium': true,
      'expires': DateTime.now().millisecondsSinceEpoch + 60000,
      'daily': {
        'done': [],
        'date': '2026-12-19',
        'points': 1,
        'streak': 1,
        'best': 1,
        'today': 1,
        'week': List.filled(7, false),
        'question': 'Choose',
        'choices': ['Right', 'B', 'C', 'D'],
      },
      'path': {
        'profile': {
          'goal': 'DevOps',
          'rank': ['Projects'],
        },
      },
    };
  }
  @override
  Future<dynamic> request(
    String endpoint, [
    Data body = const {},
    String? bearer,
  ]) async {
    if (endpoint == 'dailyQuiz')
      return <String, dynamic>{
        ...data['daily'],
        'done': ['quiz'],
        'points': 6,
        'why': 'Explained',
      };
    if (body['kind'] == 'lesson') expect(body['consent'], true);
    return {
      'stage': 0,
      'ready': true,
      'remaining': 14,
      'lesson': body['kind'] == 'lesson'
          ? {
              'title': 'Cloud fundamentals',
              'lesson': 'Example',
              'quiz': List.generate(
                3,
                (i) => {
                  'question': 'Q$i',
                  'choices': ['A', 'B', 'C', 'D'],
                },
              ),
            }
          : null,
    };
  }
}

void main() {
  testWidgets('daily quiz shows new points and feedback', (t) async {
    await t.pumpWidget(MaterialApp(home: DailyQuiz(Fixture())));
    await t.tap(find.text('Right'));
    await t.pumpAndSettle();
    expect(find.text('6 points'), findsOneWidget);
    expect(find.textContaining('Explained'), findsOneWidget);
  });
  testWidgets('mentor defaults on and renders a lesson on a narrow phone', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await t.binding.setSurfaceSize(const Size(320, 740));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(MaterialApp(home: CareerCoach(Fixture())));
    await t.pumpAndSettle();
    await t.tap(find.text('Start mission').first);
    await t.pumpAndSettle();
    expect(find.text('Cloud fundamentals'), findsOneWidget);
  });
}
