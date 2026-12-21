import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

enum WebRTCCallState {
  idle,
  initializing,
  permissionDenied,
  calling,
  answering,
  connected,
  reconnecting,
  ended,
  error,
}

enum ParticipantRole {
  caller,
  callee,
}

class WebRTCSignalingService {
  final FirebaseFirestore _firestore;

  WebRTCSignalingService({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  MediaStream? _remoteStream;

  final RTCVideoRenderer localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer remoteRenderer = RTCVideoRenderer();

  StreamSubscription<DocumentSnapshot>? _sessionSubscription;
  StreamSubscription<QuerySnapshot>? _candidateSubscription;

  final List<RTCIceCandidate> _queuedRemoteCandidates = [];
  String? _currentSessionId;

  WebRTCCallState _callState = WebRTCCallState.idle;
  WebRTCCallState get callState => _callState;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  bool _isMicMuted = false;
  bool get isMicMuted => _isMicMuted;

  bool _isCameraOff = false;
  bool get isCameraOff => _isCameraOff;

  bool _isScreenSharing = false;
  bool get isScreenSharing => _isScreenSharing;

  Function(WebRTCCallState state)? onStateChanged;
  Function(String? error)? onError;

  // ICE Server configuration supporting STUN/TURN via environment variables
  Map<String, dynamic> _getIceServerConfig() {
    const turnUrl = String.fromEnvironment('TURN_URL', defaultValue: '');
    const turnUser = String.fromEnvironment('TURN_USERNAME', defaultValue: '');
    const turnPass = String.fromEnvironment('TURN_CREDENTIAL',
        defaultValue: String.fromEnvironment('TURN_PASSWORD', defaultValue: ''));

    final iceServers = <Map<String, dynamic>>[
      {
        'urls': [
          'stun:stun.l.google.com:19302',
          'stun:stun1.l.google.com:19302',
          'stun:stun2.l.google.com:19302',
          'stun:stun3.l.google.com:19302',
        ],
      },
    ];

    if (turnUrl.isNotEmpty) {
      iceServers.add({
        'urls': turnUrl,
        if (turnUser.isNotEmpty) 'username': turnUser,
        if (turnPass.isNotEmpty) 'credential': turnPass,
      });
      debugPrint('🌐 WebRTC ICE Configured with TURN server: $turnUrl');
    } else {
      debugPrint('🌐 WebRTC ICE Configured in STUN-only mode (No TURN server provided)');
    }

    return {
      'iceServers': iceServers,
      'sdpSemantics': 'unified-plan',
    };
  }

  String _parseCandidateType(String candidateStr) {
    if (candidateStr.contains('typ host')) return 'host';
    if (candidateStr.contains('typ srflx')) return 'srflx';
    if (candidateStr.contains('typ relay')) return 'relay';
    if (candidateStr.contains('typ prflx')) return 'prflx';
    return 'unknown';
  }

  String _parseCandidateProtocol(String candidateStr) {
    final lower = candidateStr.toLowerCase();
    if (lower.contains(' udp ')) return 'UDP';
    if (lower.contains(' tcp ')) return 'TCP';
    return 'unknown';
  }

  /// Initialize renderers
  Future<void> initializeRenderers() async {
    await localRenderer.initialize();
    await remoteRenderer.initialize();
  }

  void _updateState(WebRTCCallState state) {
    _callState = state;
    onStateChanged?.call(state);
  }

  void _setError(String message) {
    _errorMessage = message;
    _updateState(WebRTCCallState.error);
    onError?.call(message);
  }

  /// Request local user media (camera & microphone) with ideal constraints and fallback
  Future<bool> _openUserMedia() async {
    try {
      final mediaConstraints = <String, dynamic>{
        'audio': true,
        'video': {
          'facingMode': 'user',
          'width': {'ideal': 1280},
          'height': {'ideal': 720},
        },
      };

      _localStream = await navigator.mediaDevices.getUserMedia(mediaConstraints);
      localRenderer.srcObject = _localStream;
      return true;
    } catch (e) {
      debugPrint('⚠️ WebRTC ideal media constraints failed, attempting fallback constraints: $e');
      try {
        final fallbackConstraints = <String, dynamic>{
          'audio': true,
          'video': true,
        };
        _localStream = await navigator.mediaDevices.getUserMedia(fallbackConstraints);
        localRenderer.srcObject = _localStream;
        return true;
      } catch (fallbackError) {
        debugPrint('❌ WebRTC Media Error: $fallbackError');
        final errStr = fallbackError.toString();
        if (errStr.contains('Permission') ||
            errStr.contains('NotAllowedError') ||
            errStr.contains('Denied')) {
          _updateState(WebRTCCallState.permissionDenied);
          _setError('Camera or Microphone permission was denied.');
        } else if (errStr.contains('Null') ||
            errStr.contains('JSObject') ||
            errStr.contains('mediaDevices')) {
          _setError('Camera and microphone access requires HTTPS or a Secure Context on web browsers.');
        } else {
          _setError('Failed to access camera or microphone: $fallbackError');
        }
        return false;
      }
    }
  }

  /// Concurrency-safe role negotiation logic.
  /// Determines whether the current user should act as caller (initiator) or callee (joiner).
  static ParticipantRole determineRole({
    required bool exists,
    required Map<String, dynamic>? data,
    required String currentUserId,
    required String peerId,
    DateTime? now,
  }) {
    final currentTime = now ?? DateTime.now();

    if (!exists || data == null) {
      return ParticipantRole.caller;
    }

    final status = data['status'] as String? ?? 'ended';
    final callerUid = data['callerUid'] as String?;

    // Check if session is expired (older than 30 minutes)
    bool isExpired = false;
    final updatedAt = data['updatedAt'];
    if (updatedAt is Timestamp) {
      final diff = currentTime.difference(updatedAt.toDate());
      if (diff.inMinutes > 30) {
        isExpired = true;
      }
    }

    final bool isSessionInactive = status == 'ended' || isExpired;
    if (isSessionInactive) {
      return ParticipantRole.caller;
    }

    // Active session exists ('initiating', 'offering', 'connected')
    if (callerUid == currentUserId) {
      return ParticipantRole.caller;
    } else {
      return ParticipantRole.callee;
    }
  }

  static ParticipantRole determineRoleFromSnapshot({
    required DocumentSnapshot? snapshot,
    required String currentUserId,
    required String peerId,
    DateTime? now,
  }) {
    final exists = snapshot != null && snapshot.exists;
    final data = exists ? snapshot.data() as Map<String, dynamic>? : null;
    return determineRole(
      exists: exists,
      data: data,
      currentUserId: currentUserId,
      peerId: peerId,
      now: now,
    );
  }

  /// Concurrency-safe dynamic session negotiation using Firestore Transactions.
  /// Determines whether the current user should act as caller (initiator) or callee (joiner).
  Future<void> negotiateAndStartSession({
    required String exchangeId,
    required String currentUserId,
    required String peerId,
  }) async {
    _updateState(WebRTCCallState.initializing);

    try {
      final roomRef = _firestore
          .collection('skill_exchanges')
          .doc(exchangeId)
          .collection('webrtc_signaling')
          .doc('session');

      final role = await _firestore.runTransaction<ParticipantRole>((transaction) async {
        final snapshot = await transaction.get(roomRef);
        final now = DateTime.now();
        final resolvedRole = determineRoleFromSnapshot(
          snapshot: snapshot,
          currentUserId: currentUserId,
          peerId: peerId,
          now: now,
        );

        if (resolvedRole == ParticipantRole.caller) {
          final newSessionId = 'sess_${now.millisecondsSinceEpoch}_$currentUserId';
          transaction.set(roomRef, {
            'sessionId': newSessionId,
            'status': 'initiating',
            'callerUid': currentUserId,
            'calleeUid': peerId,
            'offer': FieldValue.delete(),
            'answer': FieldValue.delete(),
            'endedAt': FieldValue.delete(),
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        }

        return resolvedRole;
      });

      debugPrint('🎯 WebRTC Dynamic Negotiation resolved role for $currentUserId: $role');

      if (role == ParticipantRole.caller) {
        await createRoom(
          exchangeId: exchangeId,
          callerUid: currentUserId,
          calleeUid: peerId,
        );
      } else {
        await joinRoom(
          exchangeId: exchangeId,
          callerUid: peerId,
          calleeUid: currentUserId,
        );
      }
    } catch (e) {
      debugPrint('❌ WebRTC Dynamic Negotiation Error: $e');
      _setError('Failed to negotiate WebRTC learning session: $e');
    }
  }

  /// Add a remote ICE candidate immediately if remote description is set,
  /// or queue it safely until remote description is applied.
  Future<void> _addOrQueueRemoteCandidate(RTCIceCandidate candidate) async {
    if (_peerConnection != null) {
      final remoteDesc = await _peerConnection!.getRemoteDescription();
      if (remoteDesc != null) {
        await _peerConnection!.addCandidate(candidate);
        return;
      }
    }
    _queuedRemoteCandidates.add(candidate);
    debugPrint('📦 Queued remote ICE candidate (waiting for remote description). Queue size: ${_queuedRemoteCandidates.length}');
  }

  /// Drain all buffered remote ICE candidates once remote description is set.
  Future<void> _drainQueuedCandidates() async {
    if (_peerConnection == null || _queuedRemoteCandidates.isEmpty) return;
    debugPrint('🚚 Draining ${_queuedRemoteCandidates.length} queued remote ICE candidates...');
    for (final candidate in List<RTCIceCandidate>.from(_queuedRemoteCandidates)) {
      try {
        await _peerConnection!.addCandidate(candidate);
      } catch (e) {
        debugPrint('⚠️ Error draining queued candidate: $e');
      }
    }
    _queuedRemoteCandidates.clear();
  }

  /// Create room and start call (Caller Flow)
  Future<void> createRoom({
    required String exchangeId,
    required String callerUid,
    required String calleeUid,
    String? sessionId,
  }) async {
    _updateState(WebRTCCallState.initializing);
    _queuedRemoteCandidates.clear();

    final mediaSuccess = await _openUserMedia();
    if (!mediaSuccess) return;

    try {
      final configuration = _getIceServerConfig();
      _peerConnection = await createPeerConnection(configuration);

      _registerPeerConnectionListeners();

      // Add local stream tracks to peer connection
      _localStream?.getTracks().forEach((track) {
        _peerConnection?.addTrack(track, _localStream!);
      });

      // Handle remote stream tracks directly from native SDP negotiation
      _peerConnection?.onTrack = (RTCTrackEvent event) {
        if (event.streams.isNotEmpty) {
          _remoteStream = event.streams[0];
          remoteRenderer.srcObject = _remoteStream;
          _updateState(_callState);
        }
      };

      final roomRef = _firestore
          .collection('skill_exchanges')
          .doc(exchangeId)
          .collection('webrtc_signaling')
          .doc('session');

      _currentSessionId = sessionId ?? 'sess_${DateTime.now().millisecondsSinceEpoch}_$callerUid';
      final callerCandidatesCollection = roomRef.collection('callerCandidates');

      // Listen for ICE candidates from local connection and write to Firestore
      _peerConnection?.onIceCandidate = (RTCIceCandidate candidate) {
        if (candidate.candidate != null && candidate.candidate!.isNotEmpty) {
          final cStr = candidate.candidate!;
          debugPrint('📡 LOCAL ICE Candidate (Caller): typ=${_parseCandidateType(cStr)}, proto=${_parseCandidateProtocol(cStr)}');
          callerCandidatesCollection.add({
            'sessionId': _currentSessionId,
            'candidate': candidate.candidate,
            'sdpMid': candidate.sdpMid,
            'sdpMLineIndex': candidate.sdpMLineIndex,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
      };

      // Create Offer
      final offer = await _peerConnection!.createOffer();
      await _peerConnection!.setLocalDescription(offer);

      _updateState(WebRTCCallState.calling);

      // Save offer to Firestore room session document
      final roomWithOffer = {
        'sessionId': _currentSessionId,
        'status': 'offering',
        'callerUid': callerUid,
        'calleeUid': calleeUid,
        'offer': {
          'type': offer.type,
          'sdp': offer.sdp,
        },
        'updatedAt': FieldValue.serverTimestamp(),
      };

      await roomRef.set(roomWithOffer, SetOptions(merge: true));

      // Listen for answer from callee
      _sessionSubscription = roomRef.snapshots().listen((snapshot) async {
        if (!snapshot.exists || snapshot.data() == null) return;
        final data = snapshot.data() as Map<String, dynamic>;

        // Verify session ID to prevent cross-session stale processing
        if (data['sessionId'] != null && data['sessionId'] != _currentSessionId) {
          return;
        }

        // If callee has provided an answer and we don't have remote description set
        if (_peerConnection != null &&
            data['answer'] != null &&
            await _peerConnection!.getRemoteDescription() == null) {
          final answer = RTCSessionDescription(
            data['answer']['sdp'],
            data['answer']['type'],
          );
          await _peerConnection!.setRemoteDescription(answer);
          await _drainQueuedCandidates();
          _updateState(WebRTCCallState.connected);
        }

        // If session status set to ended by peer
        if (data['status'] == 'ended') {
          _updateState(WebRTCCallState.ended);
        }
      });

      // Listen for ICE candidates from callee
      _candidateSubscription = roomRef
          .collection('calleeCandidates')
          .snapshots()
          .listen((snapshot) async {
        for (var change in snapshot.docChanges) {
          if (change.type == DocumentChangeType.added) {
            final data = change.doc.data() as Map<String, dynamic>;
            if (data['sessionId'] != null && data['sessionId'] != _currentSessionId) {
              continue; // Skip stale candidates from previous session
            }

            final cStr = data['candidate'] as String? ?? '';
            debugPrint('📩 REMOTE ICE Candidate (from Callee): typ=${_parseCandidateType(cStr)}, proto=${_parseCandidateProtocol(cStr)}');
            final candidate = RTCIceCandidate(
              data['candidate'],
              data['sdpMid'],
              data['sdpMLineIndex'],
            );
            await _addOrQueueRemoteCandidate(candidate);
          }
        }
      });
    } catch (e) {
      debugPrint('❌ WebRTC Create Room Error: $e');
      _setError('Failed to create WebRTC room: $e');
    }
  }

  /// Join existing room (Callee Flow)
  Future<void> joinRoom({
    required String exchangeId,
    required String callerUid,
    required String calleeUid,
  }) async {
    _updateState(WebRTCCallState.initializing);
    _queuedRemoteCandidates.clear();

    final mediaSuccess = await _openUserMedia();
    if (!mediaSuccess) return;

    try {
      final roomRef = _firestore
          .collection('skill_exchanges')
          .doc(exchangeId)
          .collection('webrtc_signaling')
          .doc('session');

      final roomSnapshot = await roomRef.get();
      Map<String, dynamic>? roomData =
          roomSnapshot.exists ? roomSnapshot.data() : null;

      // If caller is in initiating state, wait for the offer to be published
      if (roomData == null || roomData['offer'] == null) {
        debugPrint('⏳ Waiting for caller SDP offer to be published...');
        final offerCompleter = Completer<Map<String, dynamic>>();

        final waitingSub = roomRef.snapshots().listen((snapshot) {
          if (!snapshot.exists || snapshot.data() == null) return;
          final d = snapshot.data() as Map<String, dynamic>;
          if (d['offer'] != null && !offerCompleter.isCompleted) {
            offerCompleter.complete(d);
          } else if (d['status'] == 'ended' && !offerCompleter.isCompleted) {
            offerCompleter.completeError('Learning session was ended by peer before connection.');
          }
        });

        try {
          roomData = await offerCompleter.future.timeout(
            const Duration(seconds: 25),
            onTimeout: () {
              throw TimeoutException('Timed out waiting for peer to prepare room offer.');
            },
          );
        } finally {
          await waitingSub.cancel();
        }
      }

      _currentSessionId = roomData['sessionId'] as String?;

      final configuration = _getIceServerConfig();
      _peerConnection = await createPeerConnection(configuration);

      _registerPeerConnectionListeners();

      // Add local stream tracks
      _localStream?.getTracks().forEach((track) {
        _peerConnection?.addTrack(track, _localStream!);
      });

      // Handle remote stream tracks directly from native SDP negotiation
      _peerConnection?.onTrack = (RTCTrackEvent event) {
        if (event.streams.isNotEmpty) {
          _remoteStream = event.streams[0];
          remoteRenderer.srcObject = _remoteStream;
          _updateState(_callState);
        }
      };

      // Listen for local ICE candidates and send to calleeCandidates
      final calleeCandidatesCollection = roomRef.collection('calleeCandidates');
      _peerConnection?.onIceCandidate = (RTCIceCandidate candidate) {
        if (candidate.candidate != null && candidate.candidate!.isNotEmpty) {
          final cStr = candidate.candidate!;
          debugPrint('📡 LOCAL ICE Candidate (Callee): typ=${_parseCandidateType(cStr)}, proto=${_parseCandidateProtocol(cStr)}');
          calleeCandidatesCollection.add({
            'sessionId': _currentSessionId,
            'candidate': candidate.candidate,
            'sdpMid': candidate.sdpMid,
            'sdpMLineIndex': candidate.sdpMLineIndex,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
      };

      // Set Remote Description from offer
      final offer = RTCSessionDescription(
        roomData['offer']['sdp'],
        roomData['offer']['type'],
      );
      await _peerConnection!.setRemoteDescription(offer);
      await _drainQueuedCandidates();

      // Create Answer
      final answer = await _peerConnection!.createAnswer();
      await _peerConnection!.setLocalDescription(answer);

      _updateState(WebRTCCallState.answering);

      // Update room session with Answer
      await roomRef.update({
        'answer': {
          'type': answer.type,
          'sdp': answer.sdp,
        },
        'status': 'connected',
        'updatedAt': FieldValue.serverTimestamp(),
      });

      // Listen for caller ICE candidates
      _candidateSubscription = roomRef
          .collection('callerCandidates')
          .snapshots()
          .listen((snapshot) async {
        for (var change in snapshot.docChanges) {
          if (change.type == DocumentChangeType.added) {
            final data = change.doc.data() as Map<String, dynamic>;
            if (data['sessionId'] != null && data['sessionId'] != _currentSessionId) {
              continue; // Skip stale candidates from previous session
            }

            final cStr = data['candidate'] as String? ?? '';
            debugPrint('📩 REMOTE ICE Candidate (from Caller): typ=${_parseCandidateType(cStr)}, proto=${_parseCandidateProtocol(cStr)}');
            final candidate = RTCIceCandidate(
              data['candidate'],
              data['sdpMid'],
              data['sdpMLineIndex'],
            );
            await _addOrQueueRemoteCandidate(candidate);
          }
        }
      });

      // Listen for session termination
      _sessionSubscription = roomRef.snapshots().listen((snapshot) {
        if (!snapshot.exists || snapshot.data() == null) return;
        final data = snapshot.data() as Map<String, dynamic>;
        if (data['sessionId'] != null && data['sessionId'] != _currentSessionId) {
          return;
        }
        if (data['status'] == 'ended') {
          _updateState(WebRTCCallState.ended);
        }
      });
    } catch (e) {
      debugPrint('❌ WebRTC Join Room Error: $e');
      _setError('Failed to join WebRTC room: $e');
    }
  }

  void _registerPeerConnectionListeners() {
    _peerConnection?.onIceConnectionState = (RTCIceConnectionState state) {
      debugPrint('📶 ICE Connection State: $state');
      if (state == RTCIceConnectionState.RTCIceConnectionStateConnected ||
          state == RTCIceConnectionState.RTCIceConnectionStateCompleted) {
        _updateState(WebRTCCallState.connected);
      } else if (state == RTCIceConnectionState.RTCIceConnectionStateDisconnected) {
        _updateState(WebRTCCallState.reconnecting);
      } else if (state == RTCIceConnectionState.RTCIceConnectionStateFailed) {
        _setError('Unable to establish a direct connection (ICE Connection Failed). A TURN relay server may be required for NAT/Firewall traversal.');
      }
    };

    _peerConnection?.onIceGatheringState = (RTCIceGatheringState state) {
      debugPrint('📡 ICE Gathering State: $state');
    };

    _peerConnection?.onConnectionState = (RTCPeerConnectionState state) {
      debugPrint('🔗 Peer Connection State: $state');
    };
  }

  /// Toggle Microphone Mute/Unmute
  void toggleMic() {
    if (_localStream != null) {
      final audioTracks = _localStream!.getAudioTracks();
      if (audioTracks.isNotEmpty) {
        _isMicMuted = !_isMicMuted;
        audioTracks.first.enabled = !_isMicMuted;
      }
    }
  }

  /// Toggle Camera On/Off
  void toggleCamera() {
    if (_localStream != null) {
      final videoTracks = _localStream!.getVideoTracks();
      if (videoTracks.isNotEmpty) {
        _isCameraOff = !_isCameraOff;
        videoTracks.first.enabled = !_isCameraOff;
      }
    }
  }

  /// Switch Camera (Front/Back)
  Future<void> switchCamera() async {
    if (_localStream != null) {
      final videoTracks = _localStream!.getVideoTracks();
      if (videoTracks.isNotEmpty) {
        await Helper.switchCamera(videoTracks.first);
      }
    }
  }

  /// Toggle Screen Sharing with proper sender track replacement
  Future<void> toggleScreenShare() async {
    try {
      if (_isScreenSharing) {
        // Switch back to camera
        await _openUserMedia();
        if (_localStream != null && _localStream!.getVideoTracks().isNotEmpty) {
          final cameraTrack = _localStream!.getVideoTracks().first;
          final senders = await _peerConnection?.getSenders();
          final videoSender = senders?.firstWhere(
            (sender) => sender.track?.kind == 'video',
          );
          if (videoSender != null) {
            await videoSender.replaceTrack(cameraTrack);
          }
        }
        _isScreenSharing = false;
      } else {
        final screenStream = await navigator.mediaDevices.getDisplayMedia({
          'video': true,
          'audio': false,
        });

        _localStream = screenStream;
        localRenderer.srcObject = _localStream;

        final videoTrack = _localStream!.getVideoTracks().first;
        final senders = await _peerConnection?.getSenders();
        final videoSender = senders?.firstWhere(
          (sender) => sender.track?.kind == 'video',
        );
        if (videoSender != null) {
          await videoSender.replaceTrack(videoTrack);
        }

        // Handle user stopping screen share via system/browser control
        videoTrack.onEnded = () async {
          if (_isScreenSharing) {
            await toggleScreenShare();
          }
        };

        _isScreenSharing = true;
      }
    } catch (e) {
      debugPrint('⚠️ Screen Share Error: $e');
    }
  }

  /// End Call & Cleanup Resources
  Future<void> endCall(String exchangeId) async {
    try {
      _updateState(WebRTCCallState.ended);

      // Notify Firestore that call has ended
      final roomRef = _firestore
          .collection('skill_exchanges')
          .doc(exchangeId)
          .collection('webrtc_signaling')
          .doc('session');

      await roomRef.set({
        'status': 'ended',
        'endedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      await _sessionSubscription?.cancel();
      _sessionSubscription = null;
      await _candidateSubscription?.cancel();
      _candidateSubscription = null;

      _queuedRemoteCandidates.clear();

      _localStream?.getTracks().forEach((track) => track.stop());
      await _localStream?.dispose();
      _localStream = null;

      _remoteStream?.getTracks().forEach((track) => track.stop());
      await _remoteStream?.dispose();
      _remoteStream = null;

      await _peerConnection?.close();
      _peerConnection = null;

      localRenderer.srcObject = null;
      remoteRenderer.srcObject = null;
    } catch (e) {
      debugPrint('⚠️ WebRTC Cleanup Error: $e');
    }
  }

  /// Dispose Renderers
  Future<void> dispose() async {
    await localRenderer.dispose();
    await remoteRenderer.dispose();
  }
}

