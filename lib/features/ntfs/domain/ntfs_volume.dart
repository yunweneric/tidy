import 'package:equatable/equatable.dart';

/// Where an NTFS volume stands, read from the mount table.
enum NtfsMountState {
  /// Mounted through ntfs-3g: Finder can write to it.
  readWrite,

  /// Mounted by macOS's own driver, which only reads NTFS.
  appleReadOnly,

  /// Mounted through ntfs-3g read-only (by choice).
  readOnly,

  /// Mounted read-only because Windows left it hibernated or Fast Startup is
  /// on — writing would corrupt what Windows resumes into.
  hibernated,

  /// Not mounted, and the last read-write attempt found it hibernated.
  hibernatedUnmounted,

  /// Connected, not mounted.
  unmounted;

  static NtfsMountState fromName(String? name) =>
      NtfsMountState.values.firstWhere(
        (s) => s.name == name,
        orElse: () => NtfsMountState.unmounted,
      );

  bool get isMounted =>
      this != NtfsMountState.unmounted &&
      this != NtfsMountState.hibernatedUnmounted;

  bool get isHibernated =>
      this == NtfsMountState.hibernated ||
      this == NtfsMountState.hibernatedUnmounted;

  /// A read-write mount is something the user can ask for right now.
  bool get canMountReadWrite => this != NtfsMountState.readWrite;

  String get label => switch (this) {
    NtfsMountState.readWrite => 'Read & Write',
    NtfsMountState.appleReadOnly => 'Read-only (macOS driver)',
    NtfsMountState.readOnly => 'Read-only',
    NtfsMountState.hibernated => 'Read-only (Windows hibernated)',
    NtfsMountState.hibernatedUnmounted => 'Hibernated by Windows',
    NtfsMountState.unmounted => 'Not mounted',
  };
}

/// One NTFS partition.
class NtfsVolume extends Equatable {
  const NtfsVolume({
    required this.device,
    required this.wholeDisk,
    required this.name,
    required this.size,
    required this.state,
    this.hasName = true,
    this.uuid,
    this.mountPoint,
    this.mountType,
    this.free,
    this.internal = false,
    this.ejectable = false,
    this.removable = false,
    this.protocol = '',
    this.model = '',
    this.vendor = '',
    this.content = '',
    this.kind = '',
  });

  factory NtfsVolume.fromMap(Map<String, dynamic> m) => NtfsVolume(
    device: m['device'] as String? ?? '',
    wholeDisk: m['wholeDisk'] as String? ?? '',
    name: m['name'] as String? ?? 'Untitled',
    hasName: m['hasName'] as bool? ?? true,
    size: (m['size'] as num?)?.toInt() ?? 0,
    state: NtfsMountState.fromName(m['state'] as String?),
    uuid: m['uuid'] as String?,
    mountPoint: m['mountPoint'] as String?,
    mountType: m['mountType'] as String?,
    free: (m['free'] as num?)?.toInt(),
    internal: m['internal'] as bool? ?? false,
    ejectable: m['ejectable'] as bool? ?? false,
    removable: m['removable'] as bool? ?? false,
    protocol: m['protocol'] as String? ?? '',
    model: m['model'] as String? ?? '',
    vendor: m['vendor'] as String? ?? '',
    content: m['content'] as String? ?? '',
    kind: m['kind'] as String? ?? '',
  );

  /// BSD name of the partition, `disk4s1`.
  final String device;

  /// BSD name of the disk it is on, `disk4`. What Eject acts on.
  final String wholeDisk;

  final String name;

  /// False when the volume has no label and [name] is a placeholder.
  final bool hasName;

  /// Capacity in bytes.
  final int size;
  final NtfsMountState state;

  /// The volume's UUID: what the ignore list keys on, since BSD names change
  /// from one plug-in to the next.
  final String? uuid;
  final String? mountPoint;
  final String? mountType;

  /// Bytes available, when mounted.
  final int? free;

  final bool internal;
  final bool ejectable;
  final bool removable;

  /// The bus: USB, Thunderbolt, SATA, Disk Image…
  final String protocol;
  final String model;
  final String vendor;

  /// The partition type, `Windows_NTFS` or the Basic Data GUID.
  final String content;

  /// What DiskArbitration probed the file system as.
  final String kind;

  /// Used bytes, when mounted.
  int? get used => free == null ? null : (size - free!).clamp(0, size);

  /// Stable identity for settings: UUID when there is one.
  String get key => uuid ?? device;

  bool get canEject => ejectable || removable || !internal;

  String get busLabel {
    if (protocol.isEmpty) return internal ? 'Internal' : 'External';
    return protocol;
  }

  String get deviceDescription =>
      [vendor, model].where((s) => s.isNotEmpty).join(' ');

  @override
  List<Object?> get props => [
    device,
    wholeDisk,
    name,
    size,
    state,
    uuid,
    mountPoint,
    mountType,
    free,
    internal,
    ejectable,
    protocol,
  ];
}

/// What is installed for read-write NTFS.
class NtfsEnvironment extends Equatable {
  const NtfsEnvironment({
    required this.macFuse,
    this.ntfs3g,
    this.ntfsfix,
    this.macFuseVersion,
    this.homebrew = false,
    this.fuseT = false,
  });

  factory NtfsEnvironment.fromMap(Map<String, dynamic> m) => NtfsEnvironment(
    macFuse: m['macFuse'] as bool? ?? false,
    ntfs3g: m['ntfs3g'] as String?,
    ntfsfix: m['ntfsfix'] as String?,
    macFuseVersion: m['macFuseVersion'] as String?,
    homebrew: m['homebrew'] as bool? ?? false,
    fuseT: m['fuseT'] as bool? ?? false,
  );

  static const unknown = NtfsEnvironment(macFuse: false);

  final bool macFuse;

  /// Path to ntfs-3g, when installed.
  final String? ntfs3g;
  final String? ntfsfix;
  final String? macFuseVersion;
  final bool homebrew;

  /// FUSE-T is installed: FUSE without a kernel extension, so read-write
  /// needs nothing allowed in Recovery or Privacy & Security.
  final bool fuseT;

  /// Both halves of read-write support are present: ntfs-3g, and a FUSE
  /// layer for it — FUSE-T or macFUSE.
  bool get ready => (fuseT || macFuse) && ntfs3g != null;

  @override
  List<Object?> get props => [
    macFuse,
    ntfs3g,
    ntfsfix,
    macFuseVersion,
    homebrew,
    fuseT,
  ];
}

/// What a mount, unmount, eject or repair did.
class NtfsActionResult {
  const NtfsActionResult({
    required this.ok,
    required this.message,
    this.cancelled = false,
    this.hibernated = false,
    this.needsSetup = false,
    this.fuseBlocked = false,
    this.needsDiskAccess = false,
    this.mountPoint,
    this.log,
  });

  factory NtfsActionResult.fromMap(Map<String, dynamic> m) => NtfsActionResult(
    ok: m['ok'] as bool? ?? false,
    message: m['message'] as String? ?? '',
    cancelled: m['cancelled'] as bool? ?? false,
    hibernated: m['hibernated'] as bool? ?? false,
    needsSetup: m['setup'] as bool? ?? false,
    fuseBlocked: m['fuse'] as bool? ?? false,
    needsDiskAccess: m['diskAccess'] as bool? ?? false,
    mountPoint:
        (m['mountPoint'] as String?)?.isEmpty ?? true
            ? null
            : m['mountPoint'] as String,
    log: m['log'] as String?,
  );

  final bool ok;
  final String message;
  final bool cancelled;
  final bool hibernated;
  final bool needsSetup;

  /// macFUSE is installed but its system extension is not allowed yet.
  final bool fuseBlocked;

  /// macOS's privacy protection blocked the root tools; the app needs Full
  /// Disk Access.
  final bool needsDiskAccess;
  final String? mountPoint;

  /// ntfsfix's output, for Repair.
  final String? log;
}
