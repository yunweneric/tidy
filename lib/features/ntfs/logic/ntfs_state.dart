import 'package:equatable/equatable.dart';
import 'package:tidy/features/ntfs/domain/ntfs_volume.dart';

enum NtfsStatus { initial, loading, ready, failed }

/// An outcome for the page to toast.
class NtfsNotice extends Equatable {
  const NtfsNotice({
    required this.message,
    required this.ok,
    this.title,
    this.cancelled = false,
    this.fuseBlocked = false,
    this.needsDiskAccess = false,
    this.serial = 0,
  });

  final String message;
  final bool ok;
  final String? title;

  /// The password prompt was dismissed — neither a success nor a failure.
  final bool cancelled;

  /// macFUSE's extension needs allowing; the toast offers a shortcut.
  final bool fuseBlocked;

  /// Full Disk Access is missing; the toast offers a shortcut.
  final bool needsDiskAccess;

  /// Distinguishes two identical messages in a row, so both are shown.
  final int serial;

  @override
  List<Object?> get props => [
    message,
    ok,
    title,
    cancelled,
    fuseBlocked,
    needsDiskAccess,
    serial,
  ];
}

class NtfsState extends Equatable {
  const NtfsState({
    this.status = NtfsStatus.initial,
    this.environment = NtfsEnvironment.unknown,
    this.volumes = const [],
    this.busy = const {},
    this.notice,
    this.error,
    this.fuseBlocked = false,
  });

  final NtfsStatus status;
  final NtfsEnvironment environment;
  final List<NtfsVolume> volumes;

  /// Devices with an action in flight, and what it is ("Mounting…").
  final Map<String, String> busy;
  final NtfsNotice? notice;
  final String? error;

  /// The last read-write mount failed because macFUSE's system extension is
  /// not allowed. Kept (not just toasted) so the page can explain the fix
  /// until a mount works.
  final bool fuseBlocked;

  String? busyLabel(String device) => busy[device];

  NtfsState copyWith({
    NtfsStatus? status,
    NtfsEnvironment? environment,
    List<NtfsVolume>? volumes,
    Map<String, String>? busy,
    NtfsNotice? notice,
    bool clearNotice = false,
    String? error,
    bool? fuseBlocked,
  }) => NtfsState(
    status: status ?? this.status,
    environment: environment ?? this.environment,
    volumes: volumes ?? this.volumes,
    busy: busy ?? this.busy,
    notice: clearNotice ? null : notice ?? this.notice,
    error: error ?? this.error,
    fuseBlocked: fuseBlocked ?? this.fuseBlocked,
  );

  @override
  List<Object?> get props => [
    status,
    environment,
    volumes,
    busy,
    notice,
    error,
    fuseBlocked,
  ];
}
