import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

/// Typed access result returned by Firebase Cloud Functions for Zoho Meeting.
///
/// Only the exchange teacher/mentor (`role == 'host'`) receives [startUrl].
/// Participants (`role == 'participant'`) receive only [joinUrl].
class ZohoMeetingAccessResult {
  final String exchangeId;
  final String meetingKey;
  final String meetingProvider;
  final String role; // 'host' or 'participant'
  final String joinUrl;
  final String? startUrl;
  final bool reused;

  const ZohoMeetingAccessResult({
    required this.exchangeId,
    required this.meetingKey,
    required this.meetingProvider,
    required this.role,
    required this.joinUrl,
    this.startUrl,
    this.reused = false,
  });

  bool get isHost => role == 'host';

  /// Returns the role-appropriate URL to launch: host `startUrl` when
  /// authorized and available, otherwise `joinUrl`.
  String get preferredLaunchUrl =>
      (isHost && startUrl != null && startUrl!.isNotEmpty)
          ? startUrl!
          : joinUrl;

  factory ZohoMeetingAccessResult.fromMap(Map<String, dynamic> map) {
    final role = (map['role'] as String?) ?? 'participant';
    final rawStartUrl = map['startUrl'] as String?;
    return ZohoMeetingAccessResult(
      exchangeId: (map['exchangeId'] ?? '').toString(),
      meetingKey: (map['meetingKey'] ?? '').toString(),
      meetingProvider: (map['meetingProvider'] as String?) ?? 'zoho',
      role: role,
      joinUrl: (map['joinUrl'] as String?) ?? '',
      // Defense-in-depth: never retain startUrl if role is not host
      startUrl: role == 'host' ? rawStartUrl : null,
      reused: map['reused'] == true,
    );
  }
}

/// Abstract callable invoker to support unit testing without Firebase init.
typedef ZohoCallableInvoker = Future<Map<String, dynamic>> Function(
  String functionName,
  Map<String, dynamic> payload,
);

/// Service communicating with XchangeHub's Zoho Meeting Firebase Functions
/// (`createZohoMeeting`, `getZohoMeetingAccess`, `deleteZohoMeeting`).
class ZohoMeetingService {
  final ZohoCallableInvoker _invokeCallable;

  ZohoMeetingService({
    FirebaseFunctions? functions,
    ZohoCallableInvoker? callableInvoker,
  }) : _invokeCallable =
            callableInvoker ?? _defaultInvoker(functions ?? FirebaseFunctions.instance);

  static ZohoCallableInvoker _defaultInvoker(FirebaseFunctions functions) {
    return (String functionName, Map<String, dynamic> payload) async {
      final callable = functions.httpsCallable(functionName);
      final response = await callable.call<dynamic>(payload);
      final rawData = response.data;
      if (rawData is Map) {
        return Map<String, dynamic>.from(rawData);
      }
      throw Exception('Unexpected response format from $functionName.');
    };
  }

  /// Creates (or reuses) a Zoho Meeting session for [exchangeId].
  /// Restricted server-side to the exchange `teacherId`.
  Future<ZohoMeetingAccessResult> createZohoMeeting({
    required String exchangeId,
    String? topic,
    String? agenda,
    DateTime? startTime,
    int? durationMinutes,
    String timezone = 'Asia/Kolkata',
  }) async {
    try {
      final payload = <String, dynamic>{
        'exchangeId': exchangeId,
        'timezone': timezone,
      };
      if (topic != null && topic.trim().isNotEmpty) {
        payload['topic'] = topic.trim();
      }
      if (agenda != null && agenda.trim().isNotEmpty) {
        payload['agenda'] = agenda.trim();
      }
      if (startTime != null) {
        payload['startTime'] = startTime.toUtc().toIso8601String();
      }
      if (durationMinutes != null) {
        payload['durationMinutes'] = durationMinutes;
      }

      final result = await _invokeCallable('createZohoMeeting', payload);
      if (result['success'] != true) {
        throw Exception('Zoho Meeting creation did not succeed.');
      }
      return ZohoMeetingAccessResult.fromMap(result);
    } on FirebaseFunctionsException catch (e) {
      debugPrint('Zoho createZohoMeeting Cloud Function error: ${e.code}');
      throw Exception(_friendlyFunctionError(e));
    } catch (e) {
      debugPrint('Zoho createZohoMeeting error: $e');
      rethrow;
    }
  }

  /// Fetches role-scoped Zoho Meeting access (`startUrl` for teacher,
  /// `joinUrl` only for requester) from the authenticated Firebase backend.
  Future<ZohoMeetingAccessResult> getZohoMeetingAccess({
    required String exchangeId,
  }) async {
    try {
      final result = await _invokeCallable(
        'getZohoMeetingAccess',
        <String, dynamic>{'exchangeId': exchangeId},
      );
      if (result['success'] != true) {
        throw Exception('Unable to retrieve Zoho Meeting access.');
      }
      final parsed = ZohoMeetingAccessResult.fromMap(result);
      if (parsed.joinUrl.isEmpty && (parsed.startUrl ?? '').isEmpty) {
        throw Exception('Meeting access details are incomplete.');
      }
      return parsed;
    } on FirebaseFunctionsException catch (e) {
      debugPrint('Zoho getZohoMeetingAccess Cloud Function error: ${e.code}');
      throw Exception(_friendlyFunctionError(e));
    } catch (e) {
      debugPrint('Zoho getZohoMeetingAccess error: $e');
      rethrow;
    }
  }

  /// Deletes the Zoho Meeting associated with [exchangeId].
  /// Restricted server-side to the exchange `teacherId`.
  Future<bool> deleteZohoMeeting({required String exchangeId}) async {
    try {
      final result = await _invokeCallable(
        'deleteZohoMeeting',
        <String, dynamic>{'exchangeId': exchangeId},
      );
      return result['success'] == true && result['deleted'] == true;
    } on FirebaseFunctionsException catch (e) {
      debugPrint('Zoho deleteZohoMeeting Cloud Function error: ${e.code}');
      throw Exception(_friendlyFunctionError(e));
    } catch (e) {
      debugPrint('Zoho deleteZohoMeeting error: $e');
      rethrow;
    }
  }

  static String _friendlyFunctionError(FirebaseFunctionsException e) {
    switch (e.code) {
      case 'unauthenticated':
        return 'Please sign in again to access this Zoho Meeting.';
      case 'permission-denied':
        return e.message ?? 'You do not have permission for this meeting action.';
      case 'not-found':
        return e.message ?? 'The exchange or Zoho Meeting could not be found.';
      case 'failed-precondition':
        return e.message ?? 'A Zoho Meeting is not provisioned for this exchange yet.';
      case 'invalid-argument':
        return e.message ?? 'Invalid meeting scheduling parameters.';
      case 'unavailable':
        return 'Zoho Meeting service is temporarily unavailable. Please retry.';
      default:
        return e.message ?? 'Failed to communicate with Zoho Meeting service (${e.code}).';
    }
  }
}
