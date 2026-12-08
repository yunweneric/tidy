import 'dart:ffi' show Abi;

import 'package:flutter/services.dart';
import 'package:tidy/core/logging/app_log.dart';

/// One app that carries Intel code it does not need on this Mac.
class SlimCandidate {
  const SlimCandidate({
    required this.path,
    required this.name,
    required this.version,
    required this.intelBytes,
    required this.running,
  });

  final String path;
  final String name;
  final String version;

  /// What removing the Intel code gives back.
  final int intelBytes;

  /// Slimming needs the app closed.
  final bool running;
}

/// Dart's side of `macos/Runner/SlimChannel.swift`.
abstract final class SlimBridge {
  static const _channel = MethodChannel('com.yunweneric.tidy/slim');

  /// Only Apple Silicon Macs have Intel code they do not use. Read from the
  /// running binary's own ABI, so it is known before the first frame.
  static bool get supported => Abi.current() == Abi.macosArm64;

  static Future<List<SlimCandidate>> list() async {
    try {
      final raw = await _channel.invokeListMethod<dynamic>('list') ?? const [];
      return [
        for (final item in raw)
          if (item is Map)
            SlimCandidate(
              path: item['path'] as String? ?? '',
              name: item['name'] as String? ?? '',
              version: item['version'] as String? ?? '',
              intelBytes: (item['intelBytes'] as num?)?.toInt() ?? 0,
              running: item['running'] as bool? ?? false,
            ),
      ];
    } catch (e) {
      AppLog.apps.failed('list apps to slim', e);
      rethrow;
    }
  }

  /// Null when the app was slimmed, otherwise why it was left as it was.
  static Future<String?> slim(String path) async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>('slim', {
        'path': path,
      });
      if (result?['ok'] == true) return null;
      return result?['message'] as String? ?? 'The app was left as it was.';
    } catch (e) {
      AppLog.apps.failed('slim an app', e, fields: {'path': path});
      return e is PlatformException ? (e.message ?? e.code) : '$e';
    }
  }
}
