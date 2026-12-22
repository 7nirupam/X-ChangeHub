import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../config/theme.dart';
import '../../services/webrtc_signaling_service.dart';

class VideoLearningRoomScreen extends StatefulWidget {
  final String exchangeId;
  final String currentUserId;
  final String peerId;
  final String peerName;
  final String? peerImageUrl;
  final String skillName;
  final bool? isCaller;
  final String? googleMeetFallbackLink;

  const VideoLearningRoomScreen({
    super.key,
    required this.exchangeId,
    required this.currentUserId,
    required this.peerId,
    required this.peerName,
    this.peerImageUrl,
    required this.skillName,
    this.isCaller,
    this.googleMeetFallbackLink,
  });

  @override
  State<VideoLearningRoomScreen> createState() => _VideoLearningRoomScreenState();
}

class _VideoLearningRoomScreenState extends State<VideoLearningRoomScreen> {
  final WebRTCSignalingService _signalingService = WebRTCSignalingService();

  Timer? _durationTimer;
  int _secondsElapsed = 0;

  bool _isMicMuted = false;
  bool _isCameraOff = false;
  bool _isScreenSharing = false;

  @override
  void initState() {
    super.initState();
    _setupWebRTC();
  }

  Future<void> _setupWebRTC() async {
    await _signalingService.initializeRenderers();

    _signalingService.onStateChanged = (state) {
      if (!mounted) return;
      setState(() {});

      if (state == WebRTCCallState.connected) {
        _startTimer();
      } else if (state == WebRTCCallState.ended) {
        _stopTimer();
      }
    };

    _signalingService.onError = (errorMsg) {
      if (!mounted) return;
      setState(() {});
    };

    if (widget.isCaller != null) {
      if (widget.isCaller!) {
        await _signalingService.createRoom(
          exchangeId: widget.exchangeId,
          callerUid: widget.currentUserId,
          calleeUid: widget.peerId,
        );
      } else {
        await _signalingService.joinRoom(
          exchangeId: widget.exchangeId,
          callerUid: widget.peerId,
          calleeUid: widget.currentUserId,
        );
      }
    } else {
      await _signalingService.negotiateAndStartSession(
        exchangeId: widget.exchangeId,
        currentUserId: widget.currentUserId,
        peerId: widget.peerId,
      );
    }
  }

  void _startTimer() {
    _durationTimer?.cancel();
    _secondsElapsed = 0;
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() {
        _secondsElapsed++;
      });
    });
  }

  void _stopTimer() {
    _durationTimer?.cancel();
  }

  String _formatDuration(int seconds) {
    final mins = seconds ~/ 60;
    final secs = seconds % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  Future<void> _launchGoogleMeetFallback() async {
    final fallbackUrl = widget.googleMeetFallbackLink?.isNotEmpty == true
        ? widget.googleMeetFallbackLink!
        : const String.fromEnvironment('DEFAULT_MEET_FALLBACK_URL', defaultValue: '');

    if (fallbackUrl.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No Google Meet link configured for this exchange.'),
          backgroundColor: AppTheme.warningColor,
        ),
      );
      return;
    }

    try {
      final uri = Uri.parse(fallbackUrl);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        throw Exception('Could not launch Google Meet fallback URL.');
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error opening Google Meet: $e'),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    }
  }

  Future<void> _handleEndCall() async {
    await _signalingService.endCall(widget.exchangeId);
    if (!mounted) return;
    Navigator.pop(context);
  }

  @override
  void dispose() {
    _stopTimer();
    _signalingService.endCall(widget.exchangeId);
    _signalingService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = _signalingService.callState;

    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      body: SafeArea(
        child: Stack(
          children: [
            // 1. Remote Video / Background Canvas
            _buildRemoteVideoView(),

            // 2. Local Video Picture-in-Picture
            _buildLocalVideoPip(),

            // 3. Top Header Bar
            _buildHeaderBar(),

            // 4. State Overlay (Connecting / Permission Denied / Error)
            if (state != WebRTCCallState.connected) _buildStateOverlay(state),

            // 5. Bottom Call Controls Bar
            _buildControlBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildRemoteVideoView() {
    final isConnected = _signalingService.callState == WebRTCCallState.connected;

    return Positioned.fill(
      child: isConnected
          ? RTCVideoView(
              _signalingService.remoteRenderer,
              objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
            )
          : Container(
              color: const Color(0xFF1E1E2C),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircleAvatar(
                      radius: 54,
                      backgroundColor: AppTheme.primaryColor.withOpacity(0.3),
                      backgroundImage: widget.peerImageUrl != null
                          ? NetworkImage(widget.peerImageUrl!)
                          : null,
                      child: widget.peerImageUrl == null
                          ? Text(
                              widget.peerName.isNotEmpty ? widget.peerName[0].toUpperCase() : 'P',
                              style: const TextStyle(fontSize: 42, color: Colors.white, fontWeight: FontWeight.bold),
                            )
                          : null,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      widget.peerName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Learning: ${widget.skillName}',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.7),
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildLocalVideoPip() {
    return Positioned(
      top: 70,
      right: 16,
      width: 110,
      height: 150,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withOpacity(0.3), width: 2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.5),
              blurRadius: 10,
              spreadRadius: 2,
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            _isCameraOff
                ? Container(
                    color: Colors.grey.shade900,
                    child: const Center(
                      child: Icon(Icons.videocam_off, color: Colors.white54, size: 28),
                    ),
                  )
                : RTCVideoView(
                    _signalingService.localRenderer,
                    mirror: true,
                    objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                  ),
            if (_isMicMuted)
              Positioned(
                bottom: 8,
                right: 8,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(
                    color: Colors.red,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.mic_off, color: Colors.white, size: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderBar() {
    return Positioned(
      top: 12,
      left: 16,
      right: 16,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.6),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withOpacity(0.1)),
        ),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.white),
              onPressed: () => _handleEndCall(),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.peerName,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    'Skill: ${widget.skillName}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _getStatusColor().withOpacity(0.2),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _getStatusColor()),
              ),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: _getStatusColor(),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _getStatusText(),
                    style: TextStyle(
                      color: _getStatusColor(),
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _getStatusColor() {
    switch (_signalingService.callState) {
      case WebRTCCallState.connected:
        return AppTheme.successColor;
      case WebRTCCallState.reconnecting:
        return Colors.amber;
      case WebRTCCallState.calling:
      case WebRTCCallState.answering:
      case WebRTCCallState.initializing:
        return AppTheme.primaryColor;
      case WebRTCCallState.ended:
      case WebRTCCallState.error:
      case WebRTCCallState.permissionDenied:
        return AppTheme.errorColor;
      default:
        return Colors.grey;
    }
  }

  String _getStatusText() {
    switch (_signalingService.callState) {
      case WebRTCCallState.connected:
        return _formatDuration(_secondsElapsed);
      case WebRTCCallState.calling:
        return 'Calling...';
      case WebRTCCallState.answering:
        return 'Connecting...';
      case WebRTCCallState.initializing:
        return 'Starting...';
      case WebRTCCallState.reconnecting:
        return 'Reconnecting';
      case WebRTCCallState.ended:
        return 'Ended';
      case WebRTCCallState.permissionDenied:
        return 'Permission Error';
      case WebRTCCallState.error:
        return 'Error';
      default:
        return 'Offline';
    }
  }

  Widget _buildStateOverlay(WebRTCCallState state) {
    if (state == WebRTCCallState.permissionDenied) {
      return Center(
        child: Container(
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: const Color(0xFF1E1E2C),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.red.shade400, width: 1.5),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.videocam_off, color: Colors.red, size: 54),
              const SizedBox(height: 16),
              const Text(
                'Camera / Microphone Access Required',
                style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              const Text(
                'XchangeHub needs permission to use your camera and microphone for real-time learning sessions.',
                style: TextStyle(color: Colors.white70, fontSize: 14),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: _launchGoogleMeetFallback,
                icon: const Icon(Icons.open_in_new),
                label: const Text('Join via Google Meet Fallback'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryColor,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (state == WebRTCCallState.error) {
      return Center(
        child: Container(
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: const Color(0xFF1E1E2C),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.amber.shade400, width: 1.5),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 54),
              const SizedBox(height: 16),
              const Text(
                'Connection Failed',
                style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                _signalingService.errorMessage ?? 'Unable to establish peer-to-peer WebRTC connection.',
                style: const TextStyle(color: Colors.white70, fontSize: 14),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  OutlinedButton(
                    onPressed: _setupWebRTC,
                    child: const Text('Retry Connection', style: TextStyle(color: Colors.white)),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton(
                    onPressed: _launchGoogleMeetFallback,
                    style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryColor),
                    child: const Text('Google Meet'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    if (state == WebRTCCallState.calling || state == WebRTCCallState.initializing || state == WebRTCCallState.answering) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(color: AppTheme.primaryColor),
            const SizedBox(height: 20),
            Text(
              state == WebRTCCallState.calling
                  ? 'Waiting for ${widget.peerName} to join...'
                  : 'Establishing secure WebRTC video room...',
              style: const TextStyle(color: Colors.white70, fontSize: 16),
            ),
          ],
        ),
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildControlBar() {
    return Positioned(
      bottom: 24,
      left: 20,
      right: 20,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.85),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: Colors.white.withOpacity(0.15)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.6),
              blurRadius: 16,
              spreadRadius: 4,
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            // Mic Mute Toggle
            _buildControlButton(
              icon: _isMicMuted ? Icons.mic_off : Icons.mic,
              label: 'Mic',
              isActive: !_isMicMuted,
              activeColor: Colors.white.withOpacity(0.2),
              inactiveColor: Colors.red,
              onPressed: () {
                _signalingService.toggleMic();
                setState(() {
                  _isMicMuted = _signalingService.isMicMuted;
                });
              },
            ),

            // Camera Toggle
            _buildControlButton(
              icon: _isCameraOff ? Icons.videocam_off : Icons.videocam,
              label: 'Cam',
              isActive: !_isCameraOff,
              activeColor: Colors.white.withOpacity(0.2),
              inactiveColor: Colors.red,
              onPressed: () {
                _signalingService.toggleCamera();
                setState(() {
                  _isCameraOff = _signalingService.isCameraOff;
                });
              },
            ),

            // Switch Camera (Front/Rear)
            _buildControlButton(
              icon: Icons.flip_camera_ios,
              label: 'Flip',
              isActive: true,
              activeColor: Colors.white.withOpacity(0.2),
              onPressed: () async {
                await _signalingService.switchCamera();
              },
            ),

            // Screen Share Toggle
            _buildControlButton(
              icon: _isScreenSharing ? Icons.stop_screen_share : Icons.screen_share,
              label: 'Share',
              isActive: _isScreenSharing,
              activeColor: AppTheme.primaryColor,
              onPressed: () async {
                await _signalingService.toggleScreenShare();
                setState(() {
                  _isScreenSharing = _signalingService.isScreenSharing;
                });
              },
            ),

            // Fallback Google Meet Action
            _buildControlButton(
              icon: Icons.video_call,
              label: 'Meet',
              isActive: true,
              activeColor: const Color(0xFF4285F4),
              onPressed: _launchGoogleMeetFallback,
            ),

            // End Call Button
            Container(
              decoration: const BoxDecoration(
                color: Colors.red,
                shape: BoxShape.circle,
              ),
              child: IconButton(
                iconSize: 28,
                icon: const Icon(Icons.call_end, color: Colors.white),
                onPressed: _handleEndCall,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildControlButton({
    required IconData icon,
    required String label,
    required bool isActive,
    required Color activeColor,
    Color inactiveColor = Colors.red,
    required VoidCallback onPressed,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          decoration: BoxDecoration(
            color: isActive ? activeColor : inactiveColor,
            shape: BoxShape.circle,
          ),
          child: IconButton(
            iconSize: 22,
            icon: Icon(icon, color: Colors.white),
            onPressed: onPressed,
          ),
        ),
      ],
    );
  }
}
