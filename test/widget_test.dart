import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xchangehub/services/studio.dart';

void main() {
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
