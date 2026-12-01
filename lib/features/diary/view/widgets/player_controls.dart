import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

class PlayerControls extends StatefulWidget {
  final VideoPlayerController controller;
  final VoidCallback onInteraction;
  const PlayerControls({
    super.key,
    required this.controller,
    required this.onInteraction,
  });

  @override
  State<PlayerControls> createState() => _PlayerControlsState();
}

class _PlayerControlsState extends State<PlayerControls> {
  double _sliderValue = 0;
  bool _seeking = false;
  bool _wasPlayingBeforeSeek = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTick);
  }

  @override
  void didUpdateWidget(covariant PlayerControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onTick);
      widget.controller.addListener(_onTick);
    }
  }

  void _onTick() {
    if (!mounted || _seeking) return;
    final pos = widget.controller.value.position;
    final dur = widget.controller.value.duration;
    if (dur.inMilliseconds > 0) {
      setState(() => _sliderValue = pos.inMilliseconds / dur.inMilliseconds);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTick);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final duration = widget.controller.value.duration;
    final position = widget.controller.value.position;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        color: Colors.transparent, // transparent overlay over video
        child: Row(
          children: [
            Text(_fmt(position), style: const TextStyle(color: Colors.white70)),
            Expanded(
              child: Slider(
                value: _sliderValue.clamp(0, 1),
                min: 0,
                max: 1,
                activeColor: Colors.white,
                inactiveColor: Colors.white38,
                onChangeStart: (_) {
                  setState(() => _seeking = true);
                  _wasPlayingBeforeSeek = widget.controller.value.isPlaying;
                  if (_wasPlayingBeforeSeek) {
                    widget.controller.pause();
                  }
                  widget.onInteraction();
                },
                onChanged: (v) => setState(() => _sliderValue = v),
                onChangeEnd: (v) async {
                  final target = Duration(
                    milliseconds: (duration.inMilliseconds * v).round(),
                  );
                  await widget.controller.seekTo(target);
                  if (_wasPlayingBeforeSeek) {
                    await widget.controller.play();
                  }
                  setState(() => _seeking = false);
                  widget.onInteraction();
                },
              ),
            ),
            Text(_fmt(duration), style: const TextStyle(color: Colors.white70)),
          ],
        ),
      ),
    );
  }

  String _fmt(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final h = d.inHours;
    final m = d.inMinutes % 60;
    final s = d.inSeconds % 60;
    return h > 0 ? '${two(h)}:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }
}
