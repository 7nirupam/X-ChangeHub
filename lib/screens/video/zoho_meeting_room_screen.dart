import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../config/theme.dart';
import '../../models/skill_exchange_model.dart';
import '../../services/zoho_meeting_service.dart';
import '../learning_plan/learning_plan_screen.dart';

typedef ZohoUrlLauncher = Future<bool> Function(Uri uri, LaunchMode mode);
typedef ZohoMediaPermissionChecker = Future<ZohoMediaCheckResult> Function();

class ZohoMediaCheckResult {
  final bool granted;
  final String message;

  const ZohoMediaCheckResult({
    required this.granted,
    required this.message,
  });
}

/// XchangeHub-branded Zoho Meeting lobby & session launcher.
///
/// Fetches role-scoped access (`startUrl` for `teacherId`, `joinUrl` only for
/// `requesterId`) via authenticated Firebase Functions (`getZohoMeetingAccess`)
/// and launches Zoho Meeting in an in-app browser on mobile or a dedicated
/// browser tab on Flutter Web.
class ZohoMeetingRoomScreen extends StatefulWidget {
  final SkillExchangeModel exchange;
  final String currentUserId;
  final ZohoMeetingService? zohoService;
  final ZohoUrlLauncher? urlLauncher;
  final ZohoMediaPermissionChecker? mediaPermissionChecker;

  const ZohoMeetingRoomScreen({
    super.key,
    required this.exchange,
    required this.currentUserId,
    this.zohoService,
    this.urlLauncher,
    this.mediaPermissionChecker,
  });

  @override
  State<ZohoMeetingRoomScreen> createState() => _ZohoMeetingRoomScreenState();
}

class _ZohoMeetingRoomScreenState extends State<ZohoMeetingRoomScreen> {
  late final ZohoMeetingService _zohoService;

  bool _isLoading = true;
  bool _isLaunching = false;
  bool _isProvisioning = false;
  bool _sessionLaunched = false;
  String? _errorMessage;
  ZohoMeetingAccessResult? _access;
  ZohoMediaCheckResult? _mediaCheck;

  Timer? _sessionTimer;
  int _elapsedSeconds = 0;

  bool get _isTeacher => widget.exchange.teacherId == widget.currentUserId;
  bool get _isParticipant =>
      _isTeacher || widget.exchange.requesterId == widget.currentUserId;

  @override
  void initState() {
    super.initState();
    _zohoService = widget.zohoService ?? ZohoMeetingService();
    _loadMeetingAccess();
  }

  @override
  void dispose() {
    _sessionTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadMeetingAccess() async {
    if (!_isParticipant) {
      setState(() {
        _isLoading = false;
        _errorMessage =
            'You are not a participant of this skill exchange.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final access = await _zohoService.getZohoMeetingAccess(
        exchangeId: widget.exchange.id,
      );
      if (!mounted) return;
      setState(() {
        _access = access;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _provisionMeetingAsTeacher() async {
    if (!_isTeacher || _isProvisioning) return;

    setState(() {
      _isProvisioning = true;
      _errorMessage = null;
    });

    try {
      final access = await _zohoService.createZohoMeeting(
        exchangeId: widget.exchange.id,
        topic: 'XchangeHub: ${widget.exchange.skillRequested}',
        startTime: widget.exchange.scheduledTime,
        durationMinutes: widget.exchange.duration ?? 60,
      );
      if (!mounted) return;
      setState(() {
        _access = access;
        _isProvisioning = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isProvisioning = false;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<ZohoMediaCheckResult> _defaultMediaCheck() async {
    MediaStream? previewStream;
    try {
      previewStream = await navigator.mediaDevices.getUserMedia(<String, dynamic>{
        'audio': true,
        'video': true,
      });
      return const ZohoMediaCheckResult(
        granted: true,
        message: 'Camera and microphone are ready.',
      );
    } catch (e) {
      final msg = e.toString();
      if (msg.contains('Permission') ||
          msg.contains('NotAllowed') ||
          msg.contains('Denied')) {
        return const ZohoMediaCheckResult(
          granted: false,
          message:
              'Camera/mic permission was denied. Grant permissions in browser or device settings if needed.',
        );
      }
      return const ZohoMediaCheckResult(
        granted: false,
        message:
            'Could not verify local camera/mic automatically; Zoho Meeting will prompt if required.',
      );
    } finally {
      if (previewStream != null) {
        for (final track in previewStream.getTracks()) {
          await track.stop();
        }
        await previewStream.dispose();
      }
    }
  }

  Future<void> _verifyMediaDevices() async {
    final checker = widget.mediaPermissionChecker ?? _defaultMediaCheck;
    final res = await checker();
    if (!mounted) return;
    setState(() {
      _mediaCheck = res;
    });
  }

  Future<void> _launchZohoSession() async {
    final access = _access;
    if (access == null || _isLaunching) return;

    final targetUrl = access.preferredLaunchUrl;
    if (targetUrl.isEmpty) {
      setState(() {
        _errorMessage = 'No valid Zoho Meeting URL was returned.';
      });
      return;
    }

    setState(() {
      _isLaunching = true;
      _errorMessage = null;
    });

    // Soft preflight check for camera/mic permissions without blocking launch
    if (_mediaCheck == null) {
      await _verifyMediaDevices();
    }

    try {
      final uri = Uri.parse(targetUrl);
      final launcher = widget.urlLauncher ?? _defaultLaunchUrl;

      // Mobile uses in-app Custom Tabs / SFSafariViewController;
      // Flutter Web opens in a dedicated browser tab/window.
      final mode = kIsWeb
          ? LaunchMode.platformDefault
          : LaunchMode.inAppBrowserView;

      bool launched = await launcher(uri, mode);
      if (!launched && !kIsWeb) {
        launched = await launcher(uri, LaunchMode.externalApplication);
      }

      if (!mounted) return;
      if (!launched) {
        setState(() {
          _isLaunching = false;
          _errorMessage = 'Could not open Zoho Meeting window on this device.';
        });
        return;
      }

      _startSessionTimer();
      setState(() {
        _isLaunching = false;
        _sessionLaunched = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLaunching = false;
        _errorMessage = 'Unable to launch Zoho Meeting: $e';
      });
    }
  }

  static Future<bool> _defaultLaunchUrl(Uri uri, LaunchMode mode) async {
    if (kIsWeb) {
      return launchUrl(uri, webOnlyWindowName: '_blank');
    }
    if (!await canLaunchUrl(uri)) {
      return false;
    }
    return launchUrl(uri, mode: mode);
  }

  void _startSessionTimer() {
    if (_sessionTimer != null) return;
    _sessionTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _elapsedSeconds++;
      });
    });
  }

  String _formatElapsed(int totalSeconds) {
    final mins = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  Widget build(BuildContext context) {
    final exchange = widget.exchange;
    final scheduledText = exchange.scheduledTime != null
        ? DateFormat('EEE, MMM d, yyyy • h:mm a')
            .format(exchange.scheduledTime!.toLocal())
        : 'Flexible / Unscheduled';

    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: AppBar(
        title: const Text('Zoho Meeting Lobby'),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Return to Exchange',
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.assignment_outlined),
            tooltip: 'View Learning Plan',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => LearningPlanScreen(
                    exchangeId: exchange.id,
                    mentorId: exchange.teacherId,
                    learnerId: exchange.requesterId,
                    skillName: exchange.skillRequested,
                    currentUserId: widget.currentUserId,
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeroCard(exchange, scheduledText),
                  const SizedBox(height: 16),
                  _buildParticipantsCard(exchange),
                  const SizedBox(height: 16),
                  _buildSessionStateCard(),
                  const SizedBox(height: 16),
                  if (_mediaCheck != null) ...[
                    _buildMediaStatusBanner(_mediaCheck!),
                    const SizedBox(height: 16),
                  ],
                  _buildPlatformNoticeCard(),
                  const SizedBox(height: 20),
                  _buildActionControls(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeroCard(SkillExchangeModel exchange, String scheduledText) {
    final isHost = _access?.isHost ?? _isTeacher;
    final roleLabel = isHost ? 'Host • Mentor' : 'Participant • Learner';

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: AppTheme.primaryGradient,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primaryColor.withValues(alpha: 0.28),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isHost ? Icons.verified_user : Icons.person_outline,
                      color: Colors.white,
                      size: 15,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      roleLabel,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              if (_sessionLaunched)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppTheme.successColor,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.fiber_manual_record,
                          color: Colors.white, size: 10),
                      const SizedBox(width: 5),
                      Text(
                        _formatElapsed(_elapsedSeconds),
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            exchange.skillRequested,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Skill Exchange • Offering ${exchange.skillOffered}',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.88),
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              const Icon(Icons.schedule, color: Colors.white70, size: 16),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '$scheduledText • ${exchange.duration ?? 60} min',
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildParticipantsCard(SkillExchangeModel exchange) {
    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Session Participants',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 12),
            _buildParticipantRow(
              label: 'Mentor (Host)',
              name: exchange.teacherName,
              icon: Icons.school_outlined,
              accentColor: AppTheme.primaryColor,
              isCurrentUser: exchange.teacherId == widget.currentUserId,
            ),
            const Divider(height: 20),
            _buildParticipantRow(
              label: 'Learner (Participant)',
              name: exchange.requesterName,
              icon: Icons.person_outline,
              accentColor: AppTheme.secondaryColor,
              isCurrentUser: exchange.requesterId == widget.currentUserId,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildParticipantRow({
    required String label,
    required String name,
    required IconData icon,
    required Color accentColor,
    required bool isCurrentUser,
  }) {
    return Row(
      children: [
        CircleAvatar(
          radius: 18,
          backgroundColor: accentColor.withValues(alpha: 0.12),
          child: Icon(icon, color: accentColor, size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondaryColor,
                ),
              ),
              Text(
                isCurrentUser ? '$name (You)' : name,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimaryColor,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSessionStateCard() {
    if (_isLoading || _isProvisioning) {
      return Card(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const CircularProgressIndicator(color: AppTheme.primaryColor),
              const SizedBox(height: 14),
              Text(
                _isProvisioning
                    ? 'Provisioning Zoho Meeting room...'
                    : 'Verifying your role & Zoho Meeting access...',
                style: const TextStyle(fontWeight: FontWeight.w500),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    if (_errorMessage != null) {
      final lowerErr = _errorMessage!.toLowerCase();
      final needsProvision = _isTeacher &&
          widget.exchange.zohoMeetingKey == null &&
          (lowerErr.contains('no zoho meeting') ||
              lowerErr.contains('not provisioned') ||
              lowerErr.contains('not linked'));

      return Card(
        color: Colors.red.shade50,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.red.shade200),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.error_outline, color: Colors.red.shade700),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Meeting Access Unavailable',
                      style: TextStyle(
                        color: Colors.red.shade900,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                _errorMessage!,
                style: TextStyle(color: Colors.red.shade800, fontSize: 13),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _loadMeetingAccess,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Retry'),
                  ),
                  if (needsProvision)
                    ElevatedButton.icon(
                      onPressed: _provisionMeetingAsTeacher,
                      icon: const Icon(Icons.video_call, size: 18),
                      label: const Text('Provision Zoho Meeting'),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    final access = _access;
    if (access == null) return const SizedBox.shrink();

    return Card(
      color: Colors.green.shade50,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.green.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(Icons.check_circle, color: Colors.green.shade700),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    access.isHost
                        ? 'Host Start Access Verified'
                        : 'Participant Join Access Verified',
                    style: TextStyle(
                      color: Colors.green.shade900,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Meeting Key: ${access.meetingKey}',
                    style: TextStyle(
                      color: Colors.green.shade800,
                      fontSize: 12,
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

  Widget _buildMediaStatusBanner(ZohoMediaCheckResult res) {
    final bgColor = res.granted ? Colors.blue.shade50 : Colors.amber.shade50;
    final borderColor =
        res.granted ? Colors.blue.shade200 : Colors.amber.shade300;
    final fgColor = res.granted ? Colors.blue.shade900 : Colors.amber.shade900;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Icon(
            res.granted ? Icons.mic : Icons.warning_amber_rounded,
            color: fgColor,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              res.message,
              style: TextStyle(color: fgColor, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlatformNoticeCard() {
    final notice = kIsWeb
        ? 'On Flutter Web, clicking below opens your role-verified Zoho Meeting in a dedicated browser tab. Keep this XchangeHub tab open to track your session and Learning Plan.'
        : 'On mobile, Zoho Meeting opens in an authenticated in-app browser so audio, video, and Zoho session security work reliably inside XchangeHub.';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.security, color: AppTheme.primaryColor, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              notice,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppTheme.textSecondaryColor,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionControls() {
    final canLaunch = _access != null && !_isLoading && !_isLaunching;
    final isHost = _access?.isHost ?? _isTeacher;
    final primaryLabel = _sessionLaunched
        ? (isHost ? 'Re-open Host Session' : 'Re-open Zoho Meeting')
        : (isHost ? 'Start Zoho Meeting (Host)' : 'Join Zoho Meeting');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ElevatedButton.icon(
          onPressed: canLaunch ? _launchZohoSession : null,
          icon: _isLaunching
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Icon(isHost ? Icons.play_circle_fill : Icons.video_call),
          label: Text(primaryLabel),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primaryColor,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 15),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _verifyMediaDevices,
                icon: const Icon(Icons.videocam_outlined, size: 18),
                label: const Text('Check Mic & Cam'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.arrow_back, size: 18),
                label: const Text('Return to Exchange'),
              ),
            ),
          ],
        ),
        if (_sessionLaunched) ...[
          const SizedBox(height: 10),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(context, 'complete'),
            icon: const Icon(Icons.check_circle_outline),
            label: const Text('Complete Session & Review'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.successColor,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
