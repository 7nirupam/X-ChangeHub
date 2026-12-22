import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xchangehub/models/skill_exchange_model.dart';
import 'package:xchangehub/screens/video/zoho_meeting_room_screen.dart';
import 'package:xchangehub/services/zoho_meeting_service.dart';
import 'package:xchangehub/widgets/exchange_dialogs.dart';

SkillExchangeModel _sampleExchange({
  String sessionType = 'zoho_meet',
  String? zohoMeetingKey = '9988776655',
  String? meetingLink = 'https://meeting.zoho.in/join?key=9988776655',
  String? meetingProvider = 'zoho',
}) {
  return SkillExchangeModel(
    id: 'ex_test_001',
    requesterId: 'learner_001',
    requesterName: 'Bob Learner',
    teacherId: 'teacher_001',
    teacherName: 'Alice Mentor',
    skillOffered: 'Python',
    skillRequested: 'Flutter Architecture',
    status: ExchangeStatus.accepted,
    scheduledTime: DateTime(2026, 12, 15, 18, 30),
    duration: 60,
    meetingLink: meetingLink,
    sessionType: sessionType,
    zohoMeetingKey: zohoMeetingKey,
    meetingProvider: meetingProvider,
    createdAt: DateTime(2026, 12, 1, 10, 0),
  );
}

void main() {
  group('SkillExchangeModel Backward Compatibility & Zoho Fields', () {
    test('preserves legacy xchangehub WebRTC record without sessionType', () {
      final model = SkillExchangeModel.fromMap({
        'id': 'ex_legacy_webrtc',
        'requesterId': 'u1',
        'requesterName': 'Learner',
        'teacherId': 'u2',
        'teacherName': 'Mentor',
        'skillOffered': 'Dart',
        'skillRequested': 'UI',
        'createdAt': '2026-10-01T10:00:00.000',
      });

      expect(model.sessionType, 'xchangehub');
      expect(model.isWebRTCRoom, isTrue);
      expect(model.isZohoMeeting, isFalse);
      expect(model.isGoogleMeet, isFalse);
    });

    test('preserves legacy google_meet record with meetingLink only', () {
      final model = SkillExchangeModel.fromMap({
        'id': 'ex_legacy_gmeet',
        'requesterId': 'u1',
        'requesterName': 'Learner',
        'teacherId': 'u2',
        'teacherName': 'Mentor',
        'skillOffered': 'Dart',
        'skillRequested': 'UI',
        'meetingLink': 'https://meet.google.com/abc-defg-hij',
        'createdAt': '2026-10-01T10:00:00.000',
      });

      expect(model.sessionType, 'google_meet');
      expect(model.isGoogleMeet, isTrue);
      expect(model.isZohoMeeting, isFalse);
      expect(model.isWebRTCRoom, isFalse);
    });

    test('round-trips zoho_meet metadata without storing host startUrl', () {
      final original = _sampleExchange();
      final map = original.toMap();

      expect(map['sessionType'], 'zoho_meet');
      expect(map['zohoMeetingKey'], '9988776655');
      expect(map['meetingProvider'], 'zoho');
      expect(map['meetingLink'], 'https://meeting.zoho.in/join?key=9988776655');
      expect(map.containsKey('startUrl'), isFalse);
      expect(map.containsKey('startLink'), isFalse);

      final decoded = SkillExchangeModel.fromMap(map);
      expect(decoded.isZohoMeeting, isTrue);
      expect(decoded.zohoMeetingKey, '9988776655');
      expect(decoded.meetingProvider, 'zoho');
    });
  });

  group('ZohoMeetingService Tests', () {
    test('createZohoMeeting sends payload and returns host startUrl + joinUrl', () async {
      String? calledFn;
      Map<String, dynamic>? sentPayload;

      final service = ZohoMeetingService(
        callableInvoker: (fn, payload) async {
          calledFn = fn;
          sentPayload = payload;
          return {
            'success': true,
            'reused': false,
            'exchangeId': 'ex_test_001',
            'meetingKey': '9988776655',
            'meetingProvider': 'zoho',
            'role': 'host',
            'joinUrl': 'https://meeting.zoho.in/join?key=9988776655',
            'startUrl': 'https://meeting.zoho.in/meeting-start?key=host_secret',
          };
        },
      );

      final result = await service.createZohoMeeting(
        exchangeId: 'ex_test_001',
        topic: 'XchangeHub: Flutter Architecture',
        durationMinutes: 60,
      );

      expect(calledFn, 'createZohoMeeting');
      expect(sentPayload?['exchangeId'], 'ex_test_001');
      expect(sentPayload?['timezone'], 'Asia/Kolkata');
      expect(result.isHost, isTrue);
      expect(result.preferredLaunchUrl, 'https://meeting.zoho.in/meeting-start?key=host_secret');
    });

    test('getZohoMeetingAccess strips startUrl if role is participant', () async {
      final service = ZohoMeetingService(
        callableInvoker: (fn, payload) async => {
          'success': true,
          'exchangeId': 'ex_test_001',
          'meetingKey': '9988776655',
          'meetingProvider': 'zoho',
          'role': 'participant',
          'joinUrl': 'https://meeting.zoho.in/join?key=9988776655',
          'startUrl': 'should_be_ignored',
        },
      );

      final access = await service.getZohoMeetingAccess(exchangeId: 'ex_test_001');
      expect(access.isHost, isFalse);
      expect(access.startUrl, isNull);
      expect(access.preferredLaunchUrl, 'https://meeting.zoho.in/join?key=9988776655');
    });

    test('deleteZohoMeeting invokes deleteZohoMeeting and maps FirebaseFunctionsException', () async {
      final service = ZohoMeetingService(
        callableInvoker: (fn, payload) async {
          expect(fn, 'deleteZohoMeeting');
          return {'success': true, 'deleted': true};
        },
      );
      expect(await service.deleteZohoMeeting(exchangeId: 'ex_test_001'), isTrue);

      final failingService = ZohoMeetingService(
        callableInvoker: (fn, payload) async {
          throw FirebaseFunctionsException(
            code: 'permission-denied',
            message: 'Only the exchange teacher/mentor can delete this Zoho Meeting.',
          );
        },
      );
      await expectLater(
        () => failingService.deleteZohoMeeting(exchangeId: 'ex_test_001'),
        throwsA(isA<Exception>()),
      );
    });
  });

  group('ScheduleExchangeDialog Session Methods', () {
    testWidgets('shows XchangeHub Room, Zoho Meeting, and Google Meet options',
        (tester) async {
      final exchange = _sampleExchange(
        sessionType: 'xchangehub',
        zohoMeetingKey: null,
        meetingLink: null,
        meetingProvider: null,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ScheduleExchangeDialog(exchange: exchange),
          ),
        ),
      );

      expect(find.text('XchangeHub Room'), findsOneWidget);
      expect(find.text('Zoho Meeting'), findsOneWidget);
      expect(find.text('Google Meet'), findsOneWidget);

      await tester.ensureVisible(find.text('Zoho Meeting'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Zoho Meeting'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('A secure Zoho Meeting will be created automatically'),
        findsOneWidget,
      );
    });
  });

  group('ZohoMeetingRoomScreen Lobby Widget Tests', () {
    testWidgets('teacher gets host role and launches startUrl', (tester) async {
      Uri? launchedUri;
      final service = ZohoMeetingService(
        callableInvoker: (fn, payload) async => {
          'success': true,
          'exchangeId': 'ex_test_001',
          'meetingKey': '9988776655',
          'meetingProvider': 'zoho',
          'role': 'host',
          'joinUrl': 'https://meeting.zoho.in/join?key=9988776655',
          'startUrl': 'https://meeting.zoho.in/meeting-start?key=host_123',
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ZohoMeetingRoomScreen(
            exchange: _sampleExchange(),
            currentUserId: 'teacher_001',
            zohoService: service,
            mediaPermissionChecker: () async => const ZohoMediaCheckResult(
              granted: true,
              message: 'Camera and microphone are ready.',
            ),
            urlLauncher: (uri, mode) async {
              launchedUri = uri;
              return true;
            },
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Host • Mentor'), findsOneWidget);
      expect(find.text('Host Start Access Verified'), findsOneWidget);
      expect(find.text('Start Zoho Meeting (Host)'), findsOneWidget);

      await tester.ensureVisible(find.text('Start Zoho Meeting (Host)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start Zoho Meeting (Host)'));
      await tester.pump();

      expect(
        launchedUri?.toString(),
        'https://meeting.zoho.in/meeting-start?key=host_123',
      );
      expect(find.text('Complete Session & Review'), findsOneWidget);
    });

    testWidgets('learner gets participant role and launches joinUrl only',
        (tester) async {
      Uri? launchedUri;
      final service = ZohoMeetingService(
        callableInvoker: (fn, payload) async => {
          'success': true,
          'exchangeId': 'ex_test_001',
          'meetingKey': '9988776655',
          'meetingProvider': 'zoho',
          'role': 'participant',
          'joinUrl': 'https://meeting.zoho.in/join?key=9988776655',
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ZohoMeetingRoomScreen(
            exchange: _sampleExchange(),
            currentUserId: 'learner_001',
            zohoService: service,
            mediaPermissionChecker: () async => const ZohoMediaCheckResult(
              granted: true,
              message: 'Camera and microphone are ready.',
            ),
            urlLauncher: (uri, mode) async {
              launchedUri = uri;
              return true;
            },
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Participant • Learner'), findsOneWidget);
      expect(find.text('Participant Join Access Verified'), findsOneWidget);
      expect(find.text('Join Zoho Meeting'), findsOneWidget);

      await tester.ensureVisible(find.text('Join Zoho Meeting'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Join Zoho Meeting'));
      await tester.pump();

      expect(
        launchedUri?.toString(),
        'https://meeting.zoho.in/join?key=9988776655',
      );
    });

    testWidgets('shows error and retry, plus teacher provisioning when unlinked',
        (tester) async {
      int attempts = 0;
      final service = ZohoMeetingService(
        callableInvoker: (fn, payload) async {
          if (fn == 'getZohoMeetingAccess') {
            attempts++;
            throw FirebaseFunctionsException(
              code: 'failed-precondition',
              message: 'No Zoho Meeting is linked to this exchange.',
            );
          }
          if (fn == 'createZohoMeeting') {
            return {
              'success': true,
              'reused': false,
              'exchangeId': 'ex_test_001',
              'meetingKey': '5544332211',
              'meetingProvider': 'zoho',
              'role': 'host',
              'joinUrl': 'https://meeting.zoho.in/join?key=5544332211',
              'startUrl': 'https://meeting.zoho.in/meeting-start?key=host_5544',
            };
          }
          return {'success': false};
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ZohoMeetingRoomScreen(
            exchange: _sampleExchange(zohoMeetingKey: null, meetingLink: null),
            currentUserId: 'teacher_001',
            zohoService: service,
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Meeting Access Unavailable'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Provision Zoho Meeting'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(attempts, 2);

      await tester.tap(find.text('Provision Zoho Meeting'));
      await tester.pumpAndSettle();
      expect(find.text('Host Start Access Verified'), findsOneWidget);
      expect(find.text('Meeting Key: 5544332211'), findsOneWidget);
    });
  });
}
