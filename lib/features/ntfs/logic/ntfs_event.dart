import 'package:equatable/equatable.dart';
import 'package:tidy/features/ntfs/domain/ntfs_volume.dart';

sealed class NtfsEvent extends Equatable {
  const NtfsEvent();

  @override
  List<Object?> get props => const [];
}

/// Reads what is installed and what is connected, and starts listening for
/// disks. Sent once, at app start.
class NtfsStarted extends NtfsEvent {
  const NtfsStarted();
}

/// Re-reads the environment and the drive list — the Refresh and Re-check
/// buttons.
class NtfsRefreshed extends NtfsEvent {
  const NtfsRefreshed();
}

/// DiskArbitration reported activity. [appeared] are partitions plugged in
/// just now — the ones auto-mount considers.
class NtfsDisksChanged extends NtfsEvent {
  const NtfsDisksChanged({this.appeared = const []});

  final List<String> appeared;

  @override
  List<Object?> get props => [appeared];
}

class NtfsMountRequested extends NtfsEvent {
  const NtfsMountRequested(
    this.volume, {
    this.readOnly = false,
    this.automatic = false,
  });

  final NtfsVolume volume;
  final bool readOnly;

  /// Started by auto-mount rather than a click.
  final bool automatic;

  @override
  List<Object?> get props => [volume.device, readOnly, automatic];
}

class NtfsUnmountRequested extends NtfsEvent {
  const NtfsUnmountRequested(this.volume);

  final NtfsVolume volume;

  @override
  List<Object?> get props => [volume.device];
}

class NtfsEjectRequested extends NtfsEvent {
  const NtfsEjectRequested(this.volume);

  final NtfsVolume volume;

  @override
  List<Object?> get props => [volume.device];
}

class NtfsRepairRequested extends NtfsEvent {
  const NtfsRepairRequested(this.volume);

  final NtfsVolume volume;

  @override
  List<Object?> get props => [volume.device];
}

/// Deletes Windows' hibernation data and mounts read-write. Confirmed in the
/// UI first: the hibernated Windows session is lost.
class NtfsRemoveHibernationRequested extends NtfsEvent {
  const NtfsRemoveHibernationRequested(this.volume);

  final NtfsVolume volume;

  @override
  List<Object?> get props => [volume.device];
}

class NtfsRevealRequested extends NtfsEvent {
  const NtfsRevealRequested(this.volume);

  final NtfsVolume volume;

  @override
  List<Object?> get props => [volume.device];
}

/// The page has shown the notice.
class NtfsNoticeDismissed extends NtfsEvent {
  const NtfsNoticeDismissed();
}
