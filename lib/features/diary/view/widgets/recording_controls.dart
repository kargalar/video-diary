import 'package:flutter/material.dart';

import '../../viewmodel/record_state.dart';
import '../recording_timer.dart';

class RecordingControls extends StatelessWidget {
  const RecordingControls({
    super.key,
    required this.state,
    required this.busy,
    required this.segmentStartedAt,
    required this.onRecord,
    required this.onSwitchCamera,
  });

  final RecordState state;
  final bool busy;
  final DateTime? segmentStartedAt;
  final VoidCallback onRecord;
  final VoidCallback onSwitchCamera;

  @override
  Widget build(BuildContext context) {
    final showTimer = switch (state.status) {
      RecordStatus.recording ||
      RecordStatus.finalizing ||
      RecordStatus.saving => true,
      _ => false,
    };
    final lockRecordButton = switch (state.status) {
      RecordStatus.initializing ||
      RecordStatus.finalizing ||
      RecordStatus.saving ||
      RecordStatus.waitingForResume => true,
      _ => false,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          const Expanded(child: SizedBox()),
          _RecordButton(
            recording: state.isRecording,
            onTap: busy || lockRecordButton ? null : onRecord,
          ),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(left: 50),
                child: RotatedBox(
                  quarterTurns: 1,
                  child: showTimer
                      ? RecordingTimer(
                          recordedDuration: Duration(
                            milliseconds: state.recordedDurationMs,
                          ),
                          activeSegmentStartedAt: segmentStartedAt,
                        )
                      : Material(
                          color: Colors.black45,
                          shape: const CircleBorder(),
                          child: IconButton(
                            tooltip: 'Switch camera',
                            icon: const Icon(
                              Icons.cameraswitch,
                              color: Colors.white,
                            ),
                            iconSize: 28,
                            onPressed: busy || lockRecordButton
                                ? null
                                : onSwitchCamera,
                          ),
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecordButton extends StatelessWidget {
  const _RecordButton({required this.recording, this.onTap});

  final bool recording;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const animation = Duration(milliseconds: 200);
    return GestureDetector(
      key: const ValueKey('record_button'),
      onTap: onTap,
      child: AnimatedContainer(
        duration: animation,
        width: 72,
        height: 72,
        decoration: BoxDecoration(
          border: Border.all(color: Colors.white, width: 4),
          borderRadius: BorderRadius.circular(recording ? 16 : 36),
        ),
        padding: const EdgeInsets.all(6),
        child: AnimatedContainer(
          duration: animation,
          decoration: BoxDecoration(
            color: Colors.red,
            borderRadius: BorderRadius.circular(recording ? 8 : 30),
          ),
        ),
      ),
    );
  }
}
