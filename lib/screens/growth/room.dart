import 'package:flutter/services.dart';
import 'dart:async';
import 'event_chat.dart';
import '../../services/studio.dart';
import 'package:flutter/foundation.dart';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import '../../services/growth.dart';

void study(BuildContext c, String kind, String id) {
  if (kIsWeb) {
    openStudio(c, kind, id);
    return;
  }
  final hub = c.read<Growth>();
  Navigator.push(
    c,
    MaterialPageRoute(builder: (_) => StudyRoom(hub, kind, id)),
  );
}

VideoEncoderConfiguration streamEncoder(int height, bool wide) {
  final short = height == 480 ? 450 : height;
  final long = short * 16 ~/ 9;
  return VideoEncoderConfiguration(
    dimensions: VideoDimensions(
      width: wide ? long : short,
      height: wide ? short : long,
    ),
    frameRate: 30,
    orientationMode: wide
        ? OrientationMode.orientationModeFixedLandscape
        : OrientationMode.orientationModeFixedPortrait,
  );
}

class StudyRoom extends StatefulWidget {
  const StudyRoom(
    this.h,
    this.kind,
    this.id, {
    super.key,
    this.host = false,
    this.height = 1080,
    this.initialWide = false,
  });
  final int height;
  final bool initialWide;
  final Growth h;
  final String kind, id;
  final bool host;
  @override
  State<StudyRoom> createState() => _StudyRoomState();
}

class _StudyRoomState extends State<StudyRoom> with WidgetsBindingObserver {
  bool get simulated => widget.h.demo && !stage;
  final remote = <int>{};
  RtcEngine? engine;
  CameraController? camera;
  String? channel, error;
  Timer? renew, ticker;
  bool forcedMute = false;
  bool muted = false, video = true, connected = false, stopped = false;
  int elapsed = 0, remaining = 0;
  bool get stage => widget.kind == 'stage';
  String actual = '';
  bool get unlimited =>
      stage || widget.h.premium || ['mentor', 'event'].contains(widget.kind);
  bool get audience => (stage || widget.kind == 'event') && !widget.host;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && connected)
      end('Room closed when the app went into the background.');
  }

  Future<void> start() async {
    try {
      final h = widget.h;
      if (!stage && (!h.loaded || h.error != null)) await h.load();
      if (stopped) return;
      if (!stage && h.error != null) throw HubError(h.error!);
      remaining = h.remaining;
      if (h.demo && !stage) {
        if (!unlimited && remaining <= 0)
          throw HubError('Daily study time used. Resets at midnight IST.');
        if (!audience) {
          final devices = await availableCameras();
          if (devices.isEmpty)
            throw HubError('Camera unavailable on this device.');
          if (stopped) return;
          final local = camera = CameraController(
            devices.firstWhere(
              (v) => v.lensDirection == CameraLensDirection.front,
              orElse: () => devices.first,
            ),
            unlimited ? ResolutionPreset.high : ResolutionPreset.medium,
            enableAudio: false,
          );
          await local.initialize();
        }
        if (!stopped) begin();
        return;
      }
      if (!audience) {
        final permissions = await [
          Permission.microphone,
          Permission.camera,
        ].request();
        if (permissions.values.any((p) => !p.isGranted))
          throw HubError('Allow camera and microphone access to join.');
      }
      if (stopped) return;
      final grant = await issue();
      if (stopped) return;
      final rtc = engine = createAgoraRtcEngine();
      channel = grant['channel'];
      await rtc.initialize(
        RtcEngineContext(
          appId: grant['appId'],
          channelProfile: grant['live']
              ? ChannelProfileType.channelProfileLiveBroadcasting
              : ChannelProfileType.channelProfileCommunication,
        ),
      );
      rtc.registerEventHandler(
        RtcEngineEventHandler(
          onJoinChannelSuccess: (connection, elapsed) {
            if (!stopped) begin();
          },
          onUserJoined: (_, uid, elapsed) {
            if (!stopped) setState(() => remote.add(uid));
          },
          onUserOffline: (_, uid, reason) {
            if (!stopped) setState(() => remote.remove(uid));
          },
          onLocalVideoStats: (_, source, stats) {
            final w = stats.encodedFrameWidth ?? 0,
                h = stats.encodedFrameHeight ?? 0;
            if (!stopped && mounted && w > 0 && h > 0 && actual != '$w × $h')
              setState(() => actual = '$w × $h');
          },
          onError: (code, detail) =>
              end('Video connection failed. Please rejoin.'),
        ),
      );
      await rtc.enableVideo();
      if (audience) {
        await rtc.enableLocalAudio(false);
        await rtc.enableLocalVideo(false);
      } else {
        final target = stage ? widget.height : 1080;
        await configureCamera(rtc, target);
      }
      if (!audience) await rtc.startPreview();
      if (stopped) return;
      await rtc.joinChannel(
        token: grant['token'],
        channelId: channel!,
        uid: grant['rtcUid'],
        options: ChannelMediaOptions(
          clientRoleType: audience
              ? ClientRoleType.clientRoleAudience
              : ClientRoleType.clientRoleBroadcaster,
          publishCameraTrack: !audience,
          publishMicrophoneTrack: !audience && !forcedMute,
        ),
      );
    } catch (e) {
      end(
        e is HubError
            ? e.message
            : 'Unable to start video. Check camera permissions and your connection.',
      );
    }
  }

  late bool wide = widget.initialWide;
  bool full = false, changing = false;
  int encoded = 720;
  void fullscreen(bool value) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => full = value);
    unawaited(
      SystemChrome.setEnabledSystemUIMode(
        value ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
      ),
    );
  }

  Future<void> flipRatio() async {
    if (changing || stopped || engine == null) return;
    setState(() => changing = true);
    try {
      await engine!.setVideoEncoderConfiguration(streamEncoder(encoded, !wide));
      if (mounted) setState(() => wide = !wide);
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not change the frame. Try a lower resolution.',
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => changing = false);
    }
  }

  bool front = true;
  int maximum = 1080;
  Future<void> configureCamera(RtcEngine rtc, int target) async {
    maximum = target;
    List<int>? sizes;
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        sizes = await const MethodChannel(
          'xchangehub/events',
        ).invokeListMethod<int>('cameraSizes', front);
      } on PlatformException {
        sizes = null;
      } on MissingPluginException {
        sizes = null;
      }
    }
    for (final h in [2160, 1440, 1080, 720, 480].where(
      (n) =>
          n <= target &&
          (n <= 480 || sizes == null || sizes.isEmpty || sizes.contains(n)),
    )) {
      final w = h == 480 ? 640 : h * 16 ~/ 9;
      try {
        if (h >= 720)
          await rtc.setCameraCapturerConfiguration(
            CameraCapturerConfiguration(
              cameraDirection: front
                  ? CameraDirection.cameraFront
                  : CameraDirection.cameraRear,
              format: VideoFormat(width: w, height: h, fps: 30),
            ),
          );
        await rtc.setVideoEncoderConfiguration(
          stage
              ? streamEncoder(h, wide)
              : VideoEncoderConfiguration(
                  dimensions: VideoDimensions(width: w, height: h),
                  frameRate: 30,
                ),
        );
        encoded = h;
        break;
      } catch (_) {
        if (h == 480) rethrow;
      }
    }
  }

  Future<void> changeCamera() async {
    final rtc = engine;
    if (rtc == null || stopped) return;
    try {
      await rtc.switchCamera();
      front = !front;
      await configureCamera(rtc, maximum);
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Camera switch unavailable.')),
        );
    }
  }

  Future<Data> issue() async {
    final Data d = stage
        ? await widget.h.request('groupEvent', {'op': 'grant', 'id': widget.id})
        : await widget.h.request('video', {
            'id': widget.id,
            'kind': widget.kind,
          });
    if (stage && (d['live'] != true || d['host'] != widget.host))
      throw HubError('Event access changed. Reopen the event.');
    if (stage && engine == null) {
      forcedMute = d['muted'] == true;
      muted = forcedMute;
    }
    if (stopped) return d;
    remaining = d['remaining'] ?? 0;
    final int ttl = d['ttl'];
    renew = Timer(Duration(seconds: ttl > 10 ? ttl - 8 : ttl), () async {
      if (stopped) return;
      try {
        if (d['remaining'] != null && d['remaining'] <= ttl)
          throw HubError('Daily study time used. Resets at midnight IST.');
        final next = await issue();
        if (!stopped) await engine?.renewToken(next['token']);
      } catch (e) {
        end(e is HubError ? e.message : 'Call interrupted. Please rejoin.');
      }
    });
    return d;
  }

  void begin() {
    if (connected || stopped) return;
    setState(() => connected = true);
    ticker ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (stopped) return;
      setState(() {
        elapsed++;
        if (!unlimited) remaining--;
      });
      if (!unlimited && widget.h.demo) {
        widget.h.data['remaining'] = remaining.clamp(0, 900);
        widget.h.save();
      }
      if (!unlimited && remaining <= 0)
        end('Daily study time used. Resets at midnight IST.');
    });
  }

  void end(String reason) {
    if (stopped) return;
    stop();
    if (mounted) setState(() => error = reason);
  }

  void stop() {
    if (stopped) return;
    if (full) {
      full = false;
      unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    }
    stopped = true;
    renew?.cancel();
    ticker?.cancel();
    camera?.dispose();
    final rtc = engine;
    if (rtc != null) {
      unawaited(closeRtc(rtc));
    }
  }

  Future<void> closeRtc(RtcEngine rtc) async {
    try {
      await rtc.leaveChannel();
    } finally {
      await rtc.release();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    stop();
    if (!simulated && !stage) widget.h.load();
    super.dispose();
  }

  Widget local() {
    if (!video)
      return const Center(
        child: Icon(Icons.videocam_off, color: Colors.white, size: 40),
      );
    if (camera != null) return Center(child: CameraPreview(camera!));
    final view = AgoraVideoView(
      controller: VideoViewController(
        rtcEngine: engine!,
        canvas: const VideoCanvas(uid: 0),
      ),
    );
    return stage
        ? Center(
            child: AspectRatio(
              aspectRatio: wide ? 16 / 9 : 9 / 16,
              child: view,
            ),
          )
        : view;
  }

  @override
  Widget build(BuildContext c) => PopScope(
    canPop: !full,
    onPopInvokedWithResult: (popped, _) {
      if (!popped && full) fullscreen(false);
    },
    child: Scaffold(
      backgroundColor: const Color(0xff161832),
      appBar: full
          ? null
          : AppBar(
              actions: [
                if (stage && connected && !stopped)
                  if (audience)
                    IconButton(
                      tooltip: 'Fullscreen',
                      onPressed: () => fullscreen(true),
                      icon: const Icon(Icons.fullscreen),
                    )
                  else
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                      ),
                      onPressed: changing ? null : flipRatio,
                      icon: const Icon(Icons.aspect_ratio),
                      label: Text(wide ? '16:9' : '9:16'),
                    ),
              ],
              backgroundColor: const Color(0xff161832),
              foregroundColor: Colors.white,
              title: Text(
                stage ? 'Live event' : 'Study room',
                style: const TextStyle(color: Colors.white),
              ),
            ),
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Column(
              children: [
                if (!full && (!stage || MediaQuery.sizeOf(c).height > 500))
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      simulated
                          ? 'TEST · ${audience ? "Audience preview" : "Local camera only"} · No call'
                          : audience
                          ? 'Viewer · Camera and microphone off'
                          : '${stage ? "Presenter" : "Study session"} · ${actual.isEmpty ? "Connecting" : actual}',
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (c, b) {
                      final horizontal =
                          stage &&
                          (b.maxWidth >= 820 ||
                              b.maxWidth > b.maxHeight * 1.45);
                      return Flex(
                        direction: horizontal ? Axis.horizontal : Axis.vertical,
                        children: [
                          Expanded(
                            flex: horizontal ? 7 : 5,
                            child: ColoredBox(
                              color: stage ? Colors.black : Colors.transparent,
                              child: error != null
                                  ? Center(
                                      child: Padding(
                                        padding: const EdgeInsets.all(24),
                                        child: Text(
                                          error!,
                                          style: const TextStyle(
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    )
                                  : !connected
                                  ? const Center(
                                      child: CircularProgressIndicator(),
                                    )
                                  : audience && remote.isEmpty
                                  ? const Center(
                                      child: Text(
                                        'Waiting for the host',
                                        style: TextStyle(color: Colors.white),
                                      ),
                                    )
                                  : stage &&
                                        (audience
                                            ? remote.length == 1
                                            : remote.isEmpty)
                                  ? audience
                                        ? AgoraVideoView(
                                            controller:
                                                VideoViewController.remote(
                                                  rtcEngine: engine!,
                                                  canvas: VideoCanvas(
                                                    uid: remote.first,
                                                    renderMode: RenderModeType
                                                        .renderModeFit,
                                                  ),
                                                  connection: RtcConnection(
                                                    channelId: channel,
                                                  ),
                                                ),
                                          )
                                        : local()
                                  : GridView.count(
                                      crossAxisCount: stage
                                          ? (horizontal ? 2 : 1)
                                          : remote.isEmpty
                                          ? 1
                                          : 2,
                                      childAspectRatio: stage ? 16 / 9 : 0.8,
                                      children: [
                                        if (!audience) local(),
                                        for (final uid in remote)
                                          AgoraVideoView(
                                            controller:
                                                VideoViewController.remote(
                                                  rtcEngine: engine!,
                                                  canvas: VideoCanvas(
                                                    uid: uid,
                                                    renderMode: stage
                                                        ? RenderModeType
                                                              .renderModeFit
                                                        : RenderModeType
                                                              .renderModeHidden,
                                                  ),
                                                  connection: RtcConnection(
                                                    channelId: channel,
                                                  ),
                                                ),
                                          ),
                                      ],
                                    ),
                            ),
                          ),
                          if (stage && connected && !stopped)
                            Expanded(
                              flex: full
                                  ? 0
                                  : horizontal
                                  ? 3
                                  : 4,
                              child: Offstage(
                                offstage: full,
                                child: SizedBox(
                                  width: full ? b.maxWidth : null,
                                  height: full ? b.maxHeight : null,
                                  child: EventChat(
                                    widget.h,
                                    widget.id,
                                    onAccess: (d) {
                                      if (stopped || !mounted) return;
                                      if (d['host'] != widget.host) {
                                        end(
                                          'Role changed. Reopen the event to join with your new role.',
                                        );
                                        return;
                                      }
                                      final lock = d['muted'] == true;
                                      if (lock != forcedMute) {
                                        if (lock)
                                          engine?.muteLocalAudioStream(true);
                                        setState(() {
                                          forcedMute = lock;
                                          muted = true;
                                        });
                                        if (!lock)
                                          end(
                                            'Microphone access restored. Rejoin to use it.',
                                          );
                                      }
                                    },
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
                if (!stage && error == null)
                  Text(
                    unlimited
                        ? '${clockTime(elapsed)} · Unlimited'
                        : '${clockTime(remaining)} remaining today',
                    style: const TextStyle(color: Colors.white, fontSize: 17),
                  ),
                if (!full)
                  Padding(
                    padding: EdgeInsets.all(stage ? 6 : 16),
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        if (connected && !audience && !stopped) ...[
                          if (!simulated)
                            IconButton(
                              tooltip: 'Switch camera',
                              onPressed: changing ? null : changeCamera,
                              icon: const Icon(
                                Icons.cameraswitch,
                                color: Colors.white,
                              ),
                            ),
                          if (!simulated)
                            IconButton.filled(
                              tooltip: muted ? "Unmute" : "Mute",
                              style: IconButton.styleFrom(
                                backgroundColor: const Color(0xffc6baff),
                                foregroundColor: const Color(0xff191936),
                              ),
                              onPressed: forcedMute
                                  ? null
                                  : () {
                                      setState(() => muted = !muted);
                                      engine?.muteLocalAudioStream(muted);
                                    },
                              icon: Icon(muted ? Icons.mic_off : Icons.mic),
                            ),
                          IconButton.filled(
                            tooltip: video ? "Turn off video" : "Turn on video",
                            style: IconButton.styleFrom(
                              backgroundColor: const Color(0xffa3eed7),
                              foregroundColor: const Color(0xff191936),
                            ),
                            onPressed: () {
                              setState(() => video = !video);
                              engine?.muteLocalVideoStream(!video);
                              if (camera != null) {
                                video
                                    ? camera!.resumePreview()
                                    : camera!.pausePreview();
                              }
                            },
                            icon: Icon(
                              video ? Icons.videocam : Icons.videocam_off,
                            ),
                          ),
                        ],
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.red.shade700,
                          ),
                          onPressed: () => Navigator.pop(c),
                          icon: const Icon(Icons.call_end),
                          label: const Text('Leave'),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            if (full)
              Positioned(
                top: 8,
                right: 8,
                child: IconButton.filled(
                  tooltip: 'Exit fullscreen',
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black54,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => fullscreen(false),
                  icon: const Icon(Icons.fullscreen_exit),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
