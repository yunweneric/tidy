import 'package:flutter/services.dart';
import 'package:tidy/core/logging/logging.dart';
import 'package:tidy/features/ntfs/domain/ntfs_volume.dart';

/// The native half of NTFS Drives: `macos/Runner/NtfsChannel.swift`.
///
/// Main window only — the menu bar popover's engine does not register the
/// channel, so nothing here is called from there.
abstract final class NtfsBridge {
  static const _channel = MethodChannel('com.yunweneric.tidy/ntfs');
  static const _events = EventChannel('com.yunweneric.tidy/ntfs/events');

  static Future<NtfsEnvironment> environment() async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'environment',
      );
      return raw == null
          ? NtfsEnvironment.unknown
          : NtfsEnvironment.fromMap(raw);
    } catch (e) {
      AppLog.ntfs.failed('read the NTFS environment', e);
      return NtfsEnvironment.unknown;
    }
  }

  static Future<List<NtfsVolume>> list() async {
    final raw = await _channel.invokeListMethod<dynamic>('list');
    return [
      for (final entry in raw ?? const [])
        NtfsVolume.fromMap((entry as Map).cast<String, dynamic>()),
    ];
  }

  static Future<NtfsActionResult> mountReadWrite(
    String device, {
    required bool windowsNames,
  }) => _action('mountReadWrite', {
    'device': device,
    'windowsNames': windowsNames,
  });

  static Future<NtfsActionResult> mountReadOnly(String device) =>
      _action('mountReadOnly', {'device': device});

  static Future<NtfsActionResult> unmount(String device) =>
      _action('unmount', {'device': device});

  static Future<NtfsActionResult> eject(String device) =>
      _action('eject', {'device': device});

  static Future<NtfsActionResult> repair(String device) =>
      _action('repair', {'device': device});

  static Future<NtfsActionResult> removeHibernation(
    String device, {
    required bool windowsNames,
  }) => _action('removeHibernation', {
    'device': device,
    'windowsNames': windowsNames,
  });

  static Future<NtfsActionResult> reveal(String path) =>
      _action('reveal', {'path': path});

  static Future<void> notify(String title, String body) async {
    try {
      await _channel.invokeMethod<void>('notify', {
        'title': title,
        'body': body,
      });
    } catch (e) {
      AppLog.ntfs.failed('post a notification', e);
    }
  }

  static Future<void> openSystemExtensions() async {
    try {
      await _channel.invokeMethod<void>('openSystemExtensions');
    } catch (e) {
      AppLog.ntfs.failed('open System Settings', e);
    }
  }

  /// macFUSE's own setup guide (how to allow its system extension).
  static Future<void> openMacFuseGuide() async {
    try {
      await _channel.invokeMethod<void>('openMacFuseGuide');
    } catch (e) {
      AppLog.ntfs.failed('open the macFUSE guide', e);
    }
  }

  /// Disk events: one map per burst, `{event: changed, appeared: [bsd…]}`.
  ///
  /// Any disk appearing, going or changing — not only NTFS ones — so Space
  /// Lens can follow drives too. One shared stream: a second
  /// `receiveBroadcastStream` on the same channel would replace the first
  /// listener's handler, and cancelling it would silence both.
  static Stream<NtfsDiskEvent> events() => _shared;

  static final Stream<NtfsDiskEvent> _shared =
      _events
          .receiveBroadcastStream()
          .map((raw) {
            final m = (raw as Map).cast<String, dynamic>();
            return NtfsDiskEvent(
              appeared: [
                for (final d in (m['appeared'] as List? ?? const []))
                  d as String,
              ],
            );
          })
          .handleError((Object e) => AppLog.ntfs.failed('watch disks', e))
          .asBroadcastStream();

  static Future<NtfsActionResult> _action(
    String method,
    Map<String, Object?> args,
  ) async {
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(method, args);
      return raw == null
          ? const NtfsActionResult(ok: false, message: 'No answer from macOS.')
          : NtfsActionResult.fromMap(raw);
    } catch (e) {
      AppLog.ntfs.failed(method, e, fields: args);
      return NtfsActionResult(ok: false, message: 'That did not work. $e');
    }
  }
}

/// A burst of disk activity. [appeared] lists partitions that were plugged
/// in since the last event (not the ones present at start-up).
class NtfsDiskEvent {
  const NtfsDiskEvent({this.appeared = const []});

  final List<String> appeared;
}
