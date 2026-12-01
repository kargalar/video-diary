import 'dart:async';

import 'package:camerawesome/camerawesome_plugin.dart';
import 'package:camerawesome/pigeon.dart';
import 'package:flutter/material.dart';

class RecordingCameraPreview extends StatelessWidget {
  const RecordingCameraPreview({
    super.key,
    required this.isFrontCamera,
    required this.onCameraStateChanged,
    required this.onSegmentSaved,
    required this.onCaptureFailure,
  });

  final bool isFrontCamera;
  final ValueChanged<CameraState> onCameraStateChanged;
  final Future<void> Function(String?) onSegmentSaved;
  final Future<void> Function(Object) onCaptureFailure;

  @override
  Widget build(BuildContext context) {
    return CameraAwesomeBuilder.custom(
      previewFit: CameraPreviewFit.cover,
      saveConfig: SaveConfig.video(
        mirrorFrontCamera: true,
        videoOptions: VideoOptions(enableAudio: true),
      ),
      sensorConfig: SensorConfig.single(
        sensor: Sensor.position(
          isFrontCamera ? SensorPosition.front : SensorPosition.back,
        ),
        aspectRatio: CameraAspectRatios.ratio_16_9,
      ),
      onMediaCaptureEvent: _handleCapture,
      builder: (cameraState, _) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) onCameraStateChanged(cameraState);
        });
        return const SizedBox.shrink();
      },
    );
  }

  void _handleCapture(MediaCapture event) {
    if (!event.isVideo) return;
    switch (event.status) {
      case MediaCaptureStatus.capturing:
        return;
      case MediaCaptureStatus.failure:
        unawaited(
          onCaptureFailure(
            event.exception ?? StateError('Camera recording failed.'),
          ),
        );
      case MediaCaptureStatus.success:
        unawaited(onSegmentSaved(event.captureRequest.path));
    }
  }
}
