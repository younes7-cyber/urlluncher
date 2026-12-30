import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'video_tap_gestures.dart';

/// Native low-latency video player backed by `media_kit` + `media_kit_video`
/// with hardware decoding, buffering configuration, play/pause, seek bar,
/// volume/brightness controls, fullscreen toggle, and automatic
/// fallback when playback fails.
class VideoPlayerWidget extends StatefulWidget {
  final String streamUrl;
  final Map<String, String>? httpHeaders;

  /// Called once when native playback cannot start or cannot continue.
  final VoidCallback onPlaybackFailed;

  const VideoPlayerWidget({
    super.key,
    required this.streamUrl,
    required this.onPlaybackFailed,
    this.httpHeaders,
  });

  @override
  State<VideoPlayerWidget> createState() => _VideoPlayerWidgetState();
}

class _VideoPlayerWidgetState extends State<VideoPlayerWidget> {
  static const Duration _startupLimit = Duration(seconds: 20);

  late final Player _player;
  late final VideoController _controller;

  StreamSubscription<String>? _errorSub;
  StreamSubscription<bool>? _bufferingSub;
  StreamSubscription<Duration>? _positionSub;
  Timer? _startupTimer;
  Timer? _errorTimer;

  bool _hasStarted = false;
  bool _hasFailed = false;
  bool _isBuffering = true;

  @override
  void initState() {
    super.initState();

    _player = Player(
      configuration: const PlayerConfiguration(
        // 32 MB buffer for smooth, low-stutter HLS/MP4 streaming.
        bufferSize: 32 * 1024 * 1024,
        title: 'urlluncher',
      ),
    );

    _controller = VideoController(
      _player,
      configuration: const VideoControllerConfiguration(
        enableHardwareAcceleration: true,
      ),
    );

    // media_kit reports playback errors here, not as exceptions from open().
    // Some are harmless, so only act if playback does not progress.
    _errorSub = _player.stream.error.listen((error) {
      if (!mounted || error.trim().isEmpty) return;
      debugPrint('urlluncher media_kit error: $error (${widget.streamUrl})');
      if (_errorTimer?.isActive ?? false) return;
      final before = _player.state.position;
      _errorTimer = Timer(Duration(seconds: _hasStarted ? 8 : 4), () {
        final state = _player.state;
        final stalled = state.playing &&
            !state.completed &&
            state.position == before;
        if (!_hasStarted || stalled) _fail();
      });
    });

    _positionSub = _player.stream.position.listen((position) {
      if (position > Duration.zero) {
        _hasStarted = true;
        _startupTimer?.cancel();
      }
    });

    _bufferingSub = _player.stream.buffering.listen((buffering) {
      if (!mounted) return;
      setState(() => _isBuffering = buffering);
    });

    _openStream(widget.streamUrl);
  }

  void _fail() {
    if (!mounted || _hasFailed) return;
    _hasFailed = true;
    debugPrint('urlluncher: native playback gave up on ${widget.streamUrl}');
    _startupTimer?.cancel();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onPlaybackFailed();
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  void didUpdateWidget(covariant VideoPlayerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.streamUrl != widget.streamUrl) {
      _openStream(widget.streamUrl);
    }
  }

  Future<void> _openStream(String url) async {
    _hasStarted = false;
    _hasFailed = false;
    _errorTimer?.cancel();
    _startupTimer?.cancel();
    // An HTML page or a blocked stream may stall without any error.
    _startupTimer = Timer(_startupLimit, () {
      if (!_hasStarted) _fail();
    });
    try {
      await _player.open(
        Media(url, httpHeaders: widget.httpHeaders),
        play: true,
      );
    } catch (_) {
      _fail();
    }
  }

  @override
  void dispose() {
    _startupTimer?.cancel();
    _errorTimer?.cancel();
    _errorSub?.cancel();
    _bufferingSub?.cancel();
    _positionSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return MaterialVideoControlsTheme(
      normal: MaterialVideoControlsThemeData(
        seekBarColor: Colors.white30,
        seekBarBufferColor: Colors.white54,
        seekBarPositionColor: colorScheme.primary,
        seekBarThumbColor: colorScheme.primary,
        volumeGesture: true,
        brightnessGesture: true,
        displaySeekBar: true,
        // No center buttons: a tap on the video already plays or pauses.
        primaryButtonBar: const <Widget>[],
        bufferingIndicatorBuilder: (_) => const Center(
          child: CircularProgressIndicator(
            color: Colors.white,
            strokeWidth: 2.5,
          ),
        ),
        bottomButtonBar: const <Widget>[
          MaterialPlayOrPauseButton(),
          MaterialPositionIndicator(),
          Spacer(),
          MaterialFullscreenButton(),
        ],
      ),
      fullscreen: MaterialVideoControlsThemeData(
        seekBarColor: Colors.white30,
        seekBarBufferColor: Colors.white54,
        seekBarPositionColor: colorScheme.primary,
        seekBarThumbColor: colorScheme.primary,
        volumeGesture: true,
        brightnessGesture: true,
        displaySeekBar: true,
        // No center buttons: a tap on the video already plays or pauses.
        primaryButtonBar: const <Widget>[],
        bottomButtonBar: const <Widget>[
          MaterialPlayOrPauseButton(),
          MaterialPositionIndicator(),
          Spacer(),
          MaterialFullscreenButton(),
        ],
      ),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Video(
            controller: _controller,
            controls: (state) => VideoTapGestures(
              player: _player,
              child: MaterialVideoControls(state),
            ),
            fill: const Color(0xFF000000),
          ),
          if (_isBuffering)
            const IgnorePointer(
              child: Center(
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2.5,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
