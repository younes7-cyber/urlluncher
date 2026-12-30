import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

/// 1 tap: play/pause. 2 taps on the left: -10 s. 2 taps on the right: +10 s.
///
/// Uses a [Listener] so that the swipe gestures (volume, brightness) of the
/// controls underneath keep working.
class VideoTapGestures extends StatefulWidget {
  final Player player;
  final Widget child;

  const VideoTapGestures({
    super.key,
    required this.player,
    required this.child,
  });

  @override
  State<VideoTapGestures> createState() => _VideoTapGesturesState();
}

class _VideoTapGesturesState extends State<VideoTapGestures> {
  static const Duration _step = Duration(seconds: 10);
  static const Duration _doubleTapDelay = Duration(milliseconds: 280);

  /// Bottom area reserved for the seek bar and buttons.
  static const double _controlsHeight = 96;

  int? _pointer;
  Offset _downPosition = Offset.zero;
  Duration _downTime = Duration.zero;

  Timer? _singleTapTimer;
  bool? _firstTapLeft;

  Timer? _feedbackTimer;
  bool? _feedbackLeft;

  void _onPointerDown(PointerDownEvent event) {
    // A second finger cancels the tap.
    if (_pointer != null) {
      _pointer = null;
      return;
    }
    final height = context.size?.height ?? 0;
    final reserved = _controlsHeight + MediaQuery.of(context).padding.bottom;
    if (event.localPosition.dy > height - reserved) return;

    _pointer = event.pointer;
    _downPosition = event.localPosition;
    _downTime = event.timeStamp;
  }

  void _onPointerUp(PointerUpEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;

    // Ignore swipes and long presses.
    final moved = (event.localPosition - _downPosition).distance;
    if (moved > kTouchSlop) return;
    if (event.timeStamp - _downTime > kLongPressTimeout) return;

    final width = context.size?.width ?? 0;
    final left = event.localPosition.dx < width / 2;

    if (_singleTapTimer?.isActive ?? false) {
      _singleTapTimer!.cancel();
      if (_firstTapLeft == left) {
        _seek(left);
        return;
      }
    }

    _firstTapLeft = left;
    _singleTapTimer = Timer(_doubleTapDelay, widget.player.playOrPause);
  }

  void _seek(bool left) {
    final state = widget.player.state;
    var target = state.position + (left ? -_step : _step);
    if (target < Duration.zero) target = Duration.zero;
    if (state.duration > Duration.zero && target > state.duration) {
      target = state.duration;
    }
    widget.player.seek(target);

    _feedbackTimer?.cancel();
    setState(() => _feedbackLeft = left);
    _feedbackTimer = Timer(const Duration(milliseconds: 600), () {
      if (mounted) setState(() => _feedbackLeft = null);
    });
  }

  @override
  void dispose() {
    _singleTapTimer?.cancel();
    _feedbackTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = _feedbackLeft;
    return Listener(
      onPointerDown: _onPointerDown,
      onPointerUp: _onPointerUp,
      onPointerCancel: (_) => _pointer = null,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          widget.child,
          if (left != null)
            IgnorePointer(
              child: Align(
                alignment: Alignment(left ? -0.6 : 0.6, 0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      left ? Icons.replay_10_rounded : Icons.forward_10_rounded,
                      color: Colors.white,
                      size: 48,
                    ),
                    Text(
                      left ? '-10 s' : '+10 s',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
