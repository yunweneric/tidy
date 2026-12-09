import 'package:flutter/services.dart';
import 'package:tidy/core/logging/logging.dart';

/// Touch ID for `sudo`: `macos/Runner/TouchIdChannel.swift`.
abstract final class TouchIdBridge {
  static const _channel = MethodChannel('com.yunweneric.tidy/touchid');

  static Future<TouchIdStatus?> status() async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('status');
      return raw == null ? null : TouchIdStatus.fromMap(raw);
    } catch (e) {
      AppLog.settings.failed('read the Touch ID for sudo status', e);
      return null;
    }
  }

  static Future<TouchIdChange> set({required bool enabled}) async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('set', {
        'enabled': enabled,
      });
      if (raw?['ok'] == true) return const TouchIdChange.ok();
      final change = TouchIdChange(
        ok: false,
        message: raw?['message'] as String? ?? 'That did not work.',
        cancelled: raw?['cancelled'] as bool? ?? false,
        needsDiskAccess: raw?['diskAccess'] as bool? ?? false,
      );
      if (!change.cancelled) {
        AppLog.settings.failed('change Touch ID for sudo', change.message);
      }
      return change;
    } catch (e) {
      AppLog.settings.failed('change Touch ID for sudo', e);
      return TouchIdChange(ok: false, message: 'That did not work. $e');
    }
  }
}

/// What came of turning Touch ID for sudo on or off.
class TouchIdChange {
  const TouchIdChange({
    required this.ok,
    required this.message,
    this.cancelled = false,
    this.needsDiskAccess = false,
  });

  const TouchIdChange.ok()
    : ok = true,
      message = '',
      cancelled = false,
      needsDiskAccess = false;

  final bool ok;
  final String message;

  /// The password dialog was dismissed.
  final bool cancelled;

  /// macOS's privacy protection blocked the write: the app needs Full Disk
  /// Access, which a password does not stand in for.
  final bool needsDiskAccess;
}

class TouchIdStatus {
  const TouchIdStatus({
    required this.supported,
    required this.hasTouchId,
    required this.enabled,
    required this.path,
    required this.current,
    required this.exists,
    this.whenEnabled,
    this.whenDisabled,
  });

  factory TouchIdStatus.fromMap(Map<String, dynamic> m) => TouchIdStatus(
    supported: m['supported'] as bool? ?? false,
    hasTouchId: m['hasTouchId'] as bool? ?? false,
    enabled: m['enabled'] as bool? ?? false,
    path: m['path'] as String? ?? '/etc/pam.d/sudo_local',
    current: m['current'] as String? ?? '',
    exists: m['exists'] as bool? ?? false,
    whenEnabled: m['whenEnabled'] as String?,
    whenDisabled: m['whenDisabled'] as String?,
  );

  /// macOS 14 or later: `sudo_local` exists as a mechanism.
  final bool supported;

  /// This Mac (or an attached keyboard) has a Touch ID sensor.
  final bool hasTouchId;
  final bool enabled;
  final String path;

  /// The file as it is now; empty when it does not exist yet.
  final String current;
  final bool exists;

  /// The file as it would be after enabling / disabling — the dry run.
  final String? whenEnabled;
  final String? whenDisabled;
}
