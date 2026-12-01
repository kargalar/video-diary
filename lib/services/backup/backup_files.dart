part of '../export_import_service.dart';

String _safeAssetStem(String id) {
  final sanitized = id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  final prefix = sanitized.isEmpty
      ? 'asset'
      : sanitized.substring(0, min(64, sanitized.length));
  final digest = sha256.convert(utf8.encode(id)).toString().substring(0, 12);
  return '${prefix}_$digest';
}

String _safeExtension(String path, String fallback) {
  final name = path.replaceAll('\\', '/').split('/').last;
  final dot = name.lastIndexOf('.');
  if (dot <= 0 || dot == name.length - 1) return fallback;
  final extension = name.substring(dot).toLowerCase();
  return RegExp(r'^\.[a-z0-9]{1,8}$').hasMatch(extension)
      ? extension
      : fallback;
}

String _normalizeRelative(String relative) {
  final normalized = relative.replaceAll('\\', '/');
  if (normalized.isEmpty ||
      normalized.startsWith('/') ||
      normalized.startsWith('~/')) {
    throw FormatException('Invalid absolute or empty backup path: $relative');
  }
  if (normalized.length >= 2 && normalized[1] == ':') {
    throw FormatException('Invalid drive path in backup: $relative');
  }
  final parts = normalized.split('/');
  for (final part in parts) {
    if (part == '.' ||
        part == '..' ||
        part.contains(':') ||
        part.contains(String.fromCharCode(0)) ||
        (Platform.isWindows && (part.endsWith('.') || part.endsWith(' ')))) {
      throw FormatException('Invalid traversal path in backup: $relative');
    }
  }
  return parts.where((part) => part.isNotEmpty).join('/');
}

String _resolveInside(String base, String relative) =>
    p.joinAll([base, ..._normalizeRelative(relative).split('/')]);

String _newOperationId() {
  final timestamp = DateTime.now().microsecondsSinceEpoch;
  return '$timestamp-${timestamp.hashCode.abs()}';
}

Future<String> _sha256File(File file) async {
  final output = AccumulatorSink<Digest>();
  final input = sha256.startChunkedConversion(output);
  await for (final chunk in file.openRead()) {
    input.add(chunk);
  }
  input.close();
  return output.events.single.toString();
}

Future<void> _deleteFile(File file) async {
  try {
    if (await file.exists()) await file.delete();
  } on FileSystemException catch (error) {
    debugPrint('Could not delete temporary backup file: $error');
  }
}
