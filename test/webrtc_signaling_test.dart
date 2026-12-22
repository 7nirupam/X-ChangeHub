import 'package:flutter_test/flutter_test.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:xchangehub/services/webrtc_signaling_service.dart';

void main() {
  group('WebRTC Signaling & Session Negotiation Tests', () {
    const String currentUserId = 'user_requester_101';
    const String peerId = 'user_teacher_202';
    final DateTime baseTime = DateTime(2026, 11, 10, 18, 0, 0);

    test('1. WebRTCCallState enum exposes all expected call states', () {
      expect(WebRTCCallState.values, contains(WebRTCCallState.idle));
      expect(WebRTCCallState.values, contains(WebRTCCallState.initializing));
      expect(WebRTCCallState.values, contains(WebRTCCallState.permissionDenied));
      expect(WebRTCCallState.values, contains(WebRTCCallState.calling));
      expect(WebRTCCallState.values, contains(WebRTCCallState.answering));
      expect(WebRTCCallState.values, contains(WebRTCCallState.connected));
      expect(WebRTCCallState.values, contains(WebRTCCallState.reconnecting));
      expect(WebRTCCallState.values, contains(WebRTCCallState.ended));
      expect(WebRTCCallState.values, contains(WebRTCCallState.error));
    });

    test('2. First participant (requester or teacher) becomes caller when no session exists', () {
      final role = WebRTCSignalingService.determineRole(
        exists: false,
        data: null,
        currentUserId: currentUserId,
        peerId: peerId,
        now: baseTime,
      );

      expect(role, equals(ParticipantRole.caller));
    });

    test('3. Teacher becomes caller when joining first with no existing session', () {
      final role = WebRTCSignalingService.determineRole(
        exists: false,
        data: null,
        currentUserId: peerId, // teacher
        peerId: currentUserId, // requester
        now: baseTime,
      );

      expect(role, equals(ParticipantRole.caller));
    });

    test('4. Second participant becomes callee when peer initiated active session', () {
      final data = {
        'sessionId': 'sess_12345',
        'status': 'offering',
        'callerUid': peerId,
        'calleeUid': currentUserId,
        'offer': {'type': 'offer', 'sdp': 'v=0...'},
        'updatedAt': Timestamp.fromDate(baseTime.subtract(const Duration(minutes: 1))),
      };

      final role = WebRTCSignalingService.determineRole(
        exists: true,
        data: data,
        currentUserId: currentUserId,
        peerId: peerId,
        now: baseTime,
      );

      expect(role, equals(ParticipantRole.callee));
    });

    test('5. Rejoining caller retains caller role in active session', () {
      final data = {
        'sessionId': 'sess_12345',
        'status': 'offering',
        'callerUid': currentUserId,
        'calleeUid': peerId,
        'offer': {'type': 'offer', 'sdp': 'v=0...'},
        'updatedAt': Timestamp.fromDate(baseTime.subtract(const Duration(minutes: 2))),
      };

      final role = WebRTCSignalingService.determineRole(
        exists: true,
        data: data,
        currentUserId: currentUserId,
        peerId: peerId,
        now: baseTime,
      );

      expect(role, equals(ParticipantRole.caller));
    });

    test('6. Inactive or ended session causes next participant to start fresh session as caller', () {
      final data = {
        'sessionId': 'sess_old',
        'status': 'ended',
        'callerUid': peerId,
        'calleeUid': currentUserId,
        'endedAt': Timestamp.fromDate(baseTime.subtract(const Duration(minutes: 5))),
        'updatedAt': Timestamp.fromDate(baseTime.subtract(const Duration(minutes: 5))),
      };

      final role = WebRTCSignalingService.determineRole(
        exists: true,
        data: data,
        currentUserId: currentUserId,
        peerId: peerId,
        now: baseTime,
      );

      expect(role, equals(ParticipantRole.caller));
    });

    test('7. Stale or expired session (>30 min) is automatically superseded by fresh caller', () {
      final data = {
        'sessionId': 'sess_abandoned',
        'status': 'offering',
        'callerUid': peerId,
        'calleeUid': currentUserId,
        'updatedAt': Timestamp.fromDate(baseTime.subtract(const Duration(minutes: 45))),
      };

      final role = WebRTCSignalingService.determineRole(
        exists: true,
        data: data,
        currentUserId: currentUserId,
        peerId: peerId,
        now: baseTime,
      );

      expect(role, equals(ParticipantRole.caller));
    });

    test('8. Non-expired active session (e.g. 5 min old) correctly preserves callee role', () {
      final data = {
        'sessionId': 'sess_live',
        'status': 'offering',
        'callerUid': peerId,
        'calleeUid': currentUserId,
        'updatedAt': Timestamp.fromDate(baseTime.subtract(const Duration(minutes: 5))),
      };

      final role = WebRTCSignalingService.determineRole(
        exists: true,
        data: data,
        currentUserId: currentUserId,
        peerId: peerId,
        now: baseTime,
      );

      expect(role, equals(ParticipantRole.callee));
    });
  });
}
