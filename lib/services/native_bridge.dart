import 'package:flutter/services.dart';

abstract class NativeBridge {
  Future<bool> isExtractorEnabled();
  Future<void> openAccessibilitySettings();
  Future<void> openAppInfoSettings();
  Future<String> launchOldAppAutoExtract({int days = 6});
  Future<String> readExtractedFrames();
  Future<void> clearExtractedFrames();
  Future<Object?> saveBackupFile({required String fileName, required String content});
  Future<String?> pickBackupFile();
  Future<void> deleteTempFile(String path);
  Future<void> shareText(String text, {String title = 'مشاركة'});
  Future<void> setSecureScreen(bool secure);
}

class MethodChannelNativeBridge implements NativeBridge {
  static const MethodChannel _channel = MethodChannel('daftar_el_cash/backup');

  const MethodChannelNativeBridge();

  @override
  Future<bool> isExtractorEnabled() async {
    try {
      final bool? res = await _channel.invokeMethod<bool>('isExtractorEnabled');
      return res ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<void> openAccessibilitySettings() async {
    await _channel.invokeMethod<void>('openAccessibilitySettings');
  }

  @override
  Future<void> openAppInfoSettings() async {
    await _channel.invokeMethod<void>('openAppInfoSettings');
  }

  @override
  Future<String> launchOldAppAutoExtract({int days = 6}) async {
    final String? status = await _channel.invokeMethod<String>(
      'launchOldAppAutoExtract',
      <String, Object?>{'days': days},
    );
    return status ?? 'NOT_FOUND';
  }

  @override
  Future<String> readExtractedFrames() async {
    try {
      final String? raw = await _channel.invokeMethod<String>('readExtractedFrames');
      return raw ?? '[]';
    } on PlatformException {
      return '[]';
    } on MissingPluginException {
      return '[]';
    }
  }

  @override
  Future<void> clearExtractedFrames() async {
    try {
      await _channel.invokeMethod<void>('clearExtractedFrames');
    } on PlatformException {
      // Ignore on unsupported platforms
    } on MissingPluginException {
      // Ignore in tests
    }
  }

  @override
  Future<Object?> saveBackupFile({
    required String fileName,
    required String content,
  }) async {
    return _channel.invokeMethod<Object?>(
      'saveBackupFile',
      <String, Object?>{'fileName': fileName, 'content': content},
    );
  }

  @override
  Future<String?> pickBackupFile() async {
    return _channel.invokeMethod<String>('pickBackupFile');
  }

  @override
  Future<void> deleteTempFile(String path) async {
    try {
      await _channel.invokeMethod<void>(
        'deleteTempFile',
        <String, Object?>{'path': path},
      );
    } on Exception {
      // Best-effort cache cleanup
    }
  }

  @override
  Future<void> shareText(String text, {String title = 'مشاركة'}) async {
    await _channel.invokeMethod<void>(
      'shareText',
      <String, Object?>{'text': text, 'title': title},
    );
  }

  @override
  Future<void> setSecureScreen(bool secure) async {
    try {
      await _channel.invokeMethod<void>(
        'setSecureScreen',
        <String, Object?>{'secure': secure},
      );
    } on Exception {
      // Ignore on unsupported platforms
    }
  }
}
