import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:xchangehub/screens/growth/events.dart';
import 'package:xchangehub/screens/growth/event_chat.dart';
import 'package:xchangehub/services/growth.dart';

const id = 'aaaaaaaa-bbbb-cccc-dddd-000000000000';

class EventHub extends Growth {
  EventHub() : super(false);
  String? attendance;
  bool host = false;
  final calls = <String>[];
  @override
  Future<dynamic> request(
    String endpoint, [
    Data body = const {},
    String? bearer,
  ]) async {
    expect(endpoint, 'groupEvent');
    calls.add(body['op']);
    switch (body['op']) {
      case 'manage':
      case 'list':
        return {
          'items': [
            {
              'id': id,
              'title': 'Flutter workshop',
              'details': 'Hands-on',
              'kind': 'Meetup',
              'audience': 'All',
              'mode': 'Hybrid',
              'venue': 'Hall A',
              'starts': '2026-12-22T09:00Z',
              'ends': '2026-12-22T10:00Z',
              'live': true,
              'attending': attendance,
              'host': host,
            },
          ],
        };
      case 'rsvp':
        attendance = body['mode'];
        return {'ok': true};
      case 'feed':
        return {'items': []};
      case 'comment':
        return {
          'items': [
            {'id': 1, 'body': body['body'], 'mine': true},
          ],
        };
      default:
        throw StateError('Unexpected request');
    }
  }
}

void main() {
  testWidgets(
    'Admin can inspect lifecycle actions without accidentally deleting',
    (t) async {
      final h = EventHub();
      await t.pumpWidget(
        ChangeNotifierProvider<Growth>.value(
          value: h,
          child: const MaterialApp(home: Events(admin: true)),
        ),
      );
      await t.pumpAndSettle();
      expect(h.calls, contains('manage'));
      await t.ensureVisible(find.byTooltip('Manage event'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Manage event'));
      await t.pumpAndSettle();
      expect(find.text('Unpublish'), findsOneWidget);
      expect(find.text('Cancel event'), findsOneWidget);
      await t.tap(find.text('Delete event'));
      await t.pumpAndSettle();
      await t.tap(find.text('Go back'));
      await t.pumpAndSettle();
      expect(h.calls, isNot(contains('delete')));
      await t.pumpWidget(const SizedBox());
      h.dispose();
    },
  );

  test('invitation accepts only event UUIDs', () {
    expect(eventParam(Uri.parse(eventLink(id))), id);
    expect(eventParam(Uri.parse(eventLink('../other'))), isNull);
    expect(Uri.parse(eventLink(id)).host, 'app.xchangehub.in');
  });
  testWidgets(
    'virtual RSVP is required and only presenters see streaming controls',
    (t) async {
      final h = EventHub();
      addTearDown(h.dispose);
      await t.binding.setSurfaceSize(const Size(320, 700));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        ChangeNotifierProvider<Growth>.value(
          value: h,
          child: const MaterialApp(home: Events(id: id)),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Start streaming'), findsNothing);
      expect(find.text('Join stream'), findsNothing);
      await t.tap(find.text('RSVP · In person'));
      await t.pumpAndSettle();
      expect(find.text('Join stream'), findsNothing);
      await t.tap(find.text('Switch · Virtual'));
      await t.pumpAndSettle();
      expect(find.text('Join stream'), findsOneWidget);
      h.host = true;
      await t.tap(find.byIcon(Icons.refresh));
      await t.pumpAndSettle();
      expect(find.text('Start streaming'), findsOneWidget);
      await t.tap(find.text('Start streaming'));
      await t.pumpAndSettle();
      expect(find.textContaining('4K'), findsOneWidget);
      expect(h.calls.contains('grant'), isFalse);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets('comment feed uses event endpoint without mic or camera', (
    t,
  ) async {
    final h = EventHub();
    addTearDown(h.dispose);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: EventChat(h, id))));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Can we see another example?');
    await t.tap(find.byTooltip('Post comment'));
    await t.pumpAndSettle();
    expect(h.calls, ['feed', 'comment']);
    expect(
      find.textContaining('another example', findRichText: true),
      findsOneWidget,
    );
    await t.pumpWidget(const SizedBox());
  });
}
