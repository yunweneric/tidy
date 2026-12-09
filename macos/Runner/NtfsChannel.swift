import Cocoa
import DiskArbitration
import FlutterMacOS
import IOKit
import UserNotifications

/// NTFS drives, read and write.
///
/// macOS mounts NTFS read-only with its own driver. Writing needs a second
/// driver: here, `ntfs-3g` running on macFUSE — the open-source pair from
/// Homebrew. Tidy finds the drives, unmounts Apple's read-only mount and
/// remounts the volume through `ntfs-3g`, behind macOS's own administrator
/// password dialog ([Elevated]). Nothing is bundled: Tidy only drives what is
/// installed, and says what to install when it is not.
///
/// Discovery is DiskArbitration (no subprocess, no root); state comes from the
/// mount table. DiskArbitration's callbacks are what make the page live: a
/// drive plugged in, mounted or ejected anywhere — Finder included — is pushed
/// to Dart over the event channel.
enum NtfsChannel {
  static let channelName = "com.yunweneric.tidy/ntfs"
  static let eventsName = "com.yunweneric.tidy/ntfs/events"

  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      let args = call.arguments as? [String: Any] ?? [:]
      let device = args["device"] as? String ?? ""
      switch call.method {
      case "environment":
        channelBackground({ environment() }, deliver: result)
      case "list":
        channelBackground({ list() }, deliver: result)
      case "mountReadWrite":
        let windowsNames = args["windowsNames"] as? Bool ?? true
        channelBackground({ mountReadWrite(device: device, windowsNames: windowsNames) }, deliver: result)
      case "mountReadOnly":
        channelBackground({ mountReadOnly(device: device) }, deliver: result)
      case "unmount":
        channelBackground({ channelOutcome(unmount(device: device)) }, deliver: result)
      case "eject":
        channelBackground({ channelOutcome(eject(device: device)) }, deliver: result)
      case "repair":
        channelBackground({ repair(device: device) }, deliver: result)
      case "removeHibernation":
        let windowsNames = args["windowsNames"] as? Bool ?? true
        channelBackground({ removeHibernation(device: device, windowsNames: windowsNames) }, deliver: result)
      case "reveal":
        let path = args["path"] as? String ?? ""
        result(channelOutcome(reveal(path: path)))
      case "notify":
        notify(title: args["title"] as? String ?? "Tidy", body: args["body"] as? String ?? "")
        result(nil)
      case "openSystemExtensions":
        openSystemExtensions()
        result(nil)
      case "openMacFuseGuide":
        // A fixed address: the channel never opens a URL it was handed.
        if let url = URL(string: "https://github.com/macfuse/macfuse/wiki/Getting-Started") {
          NSWorkspace.shared.open(url)
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    let events = FlutterEventChannel(name: eventsName, binaryMessenger: messenger)
    events.setStreamHandler(DiskWatcher.shared)
  }

  // MARK: - Environment

  private static let searchPaths = ["/opt/homebrew/bin", "/usr/local/bin", "/opt/homebrew/sbin", "/usr/local/sbin"]

  private static func tool(_ name: String) -> String? {
    for dir in searchPaths {
      let path = "\(dir)/\(name)"
      if FileManager.default.isExecutableFile(atPath: path) { return path }
    }
    return nil
  }

  private static var macFuseInstalled: Bool {
    FileManager.default.fileExists(atPath: "/Library/Filesystems/macfuse.fs")
  }

  /// macFUSE 5 has two ways in: its kernel extension, and FSKit (macOS 15.4
  /// and later, no kernel extension). ntfs-3g needs root to open a disk, and
  /// macFUSE's FSKit module is switched on per user — for root it reports
  /// "not enabled" — so the kernel extension is what read-write NTFS relies
  /// on. On Apple Silicon that means allowing it once: Reduced Security in
  /// Recovery, then Allow in Privacy & Security. FSKit is still tried as a
  /// fallback, in the same password prompt, for setups where it is enabled.
  static var fsKitAvailable: Bool {
    let fsKit = OperatingSystemVersion(majorVersion: 15, minorVersion: 4, patchVersion: 0)
    guard ProcessInfo.processInfo.isOperatingSystemAtLeast(fsKit) else { return false }
    return FileManager.default.fileExists(
      atPath: "/Library/Filesystems/macfuse.fs/Contents/Resources/macfuse.app/Contents/Extensions/io.macfuse.app.fsmodule.macfuse-local.appex"
    )
  }

  /// The macFUSE kernel extension is running (it loads on the first mount).
  static var kextLoaded: Bool {
    (try? FileManager.default.contentsOfDirectory(atPath: "/dev"))?
      .contains { $0.hasPrefix("macfuse") } ?? false
  }

  static var appleSilicon: Bool {
    var info = utsname()
    uname(&info)
    let machine = withUnsafeBytes(of: &info.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    return machine.hasPrefix("arm64")
  }

  /// What is installed: the two pieces read-write needs, and the repair tool.
  static func environment() -> [String: Any] {
    var payload: [String: Any] = [
      "macFuse": macFuseInstalled,
      "homebrew": tool("brew") != nil,
      "macOS": ProcessInfo.processInfo.operatingSystemVersionString,
      "fsKit": fsKitAvailable,
      "kextLoaded": kextLoaded,
      "appleSilicon": appleSilicon,
    ]
    if let path = tool("ntfs-3g") { payload["ntfs3g"] = path }
    if let path = tool("ntfsfix") { payload["ntfsfix"] = path }
    if let version = macFuseVersion() { payload["macFuseVersion"] = version }
    return payload
  }

  private static func macFuseVersion() -> String? {
    let plist = "/Library/Filesystems/macfuse.fs/Contents/Info.plist"
    guard let dict = NSDictionary(contentsOfFile: plist) else { return nil }
    return dict["CFBundleShortVersionString"] as? String
  }

  // MARK: - Listing

  private static let basicDataGuid = "EBD0A0A2-B9E5-4433-87C0-68B6B72699C7"

  /// Devices whose read-write mount failed because Windows left them
  /// hibernated (Fast Startup). Remembered so the list can say why a drive is
  /// still read-only, until it disappears or is mounted read-write.
  private static var hibernated = Set<String>()
  private static let lock = NSLock()

  private static func markHibernated(_ device: String, _ value: Bool) {
    lock.lock()
    defer { lock.unlock() }
    if value { hibernated.insert(device) } else { hibernated.remove(device) }
  }

  private static func isMarkedHibernated(_ device: String) -> Bool {
    lock.lock()
    defer { lock.unlock() }
    return hibernated.contains(device)
  }

  /// Where Tidy mounted each partition through ntfs-3g. With macFUSE's FSKit
  /// backend the mount table names a virtual disk macFUSE creates, not the
  /// partition, so the mount point is the only link back to the drive.
  private static var fuseMounts: [String: String] = [:]

  private static func rememberFuseMount(_ device: String, at path: String?) {
    lock.lock()
    defer { lock.unlock() }
    fuseMounts[device] = path
  }

  /// The FUSE mount that belongs to [bsd], when the table does not say so
  /// directly: where Tidy put it, or `/Volumes/<name>` for one mounted before
  /// this launch.
  private static func fuseMount(for bsd: String, name: String?, in mounts: [String: Mount]) -> Mount? {
    lock.lock()
    let recorded = fuseMounts[bsd]
    lock.unlock()
    var candidates = [String]()
    if let recorded { candidates.append(recorded) }
    if let name, !name.isEmpty { candidates.append("/Volumes/\(name)") }
    candidates.append("/Volumes/NTFS \(bsd)")
    for path in candidates {
      if let mount = mounts.values.first(where: { $0.path == path && $0.type.lowercased().contains("fuse") }) {
        return mount
      }
    }
    return nil
  }

  /// A mounted file system, from the kernel's mount table.
  struct Mount {
    let path: String
    let type: String
    let readOnly: Bool
    let total: Int64
    let free: Int64
  }

  /// `/dev/disk4s1` → its mount, straight from `getmntinfo`.
  static func mountTable() -> [String: Mount] {
    var buffer: UnsafeMutablePointer<statfs>?
    let count = getmntinfo(&buffer, MNT_NOWAIT)
    guard count > 0, let buffer else { return [:] }
    var out: [String: Mount] = [:]
    for i in 0..<Int(count) {
      var entry = buffer[i]
      let from = withUnsafePointer(to: &entry.f_mntfromname) {
        $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXPATHLEN)) { String(cString: $0) }
      }
      let on = withUnsafePointer(to: &entry.f_mntonname) {
        $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXPATHLEN)) { String(cString: $0) }
      }
      let type = withUnsafePointer(to: &entry.f_fstypename) {
        $0.withMemoryRebound(to: CChar.self, capacity: Int(MFSTYPENAMELEN)) { String(cString: $0) }
      }
      let block = Int64(entry.f_bsize)
      out[from] = Mount(
        path: on,
        type: type,
        readOnly: (entry.f_flags & UInt32(MNT_RDONLY)) != 0,
        total: Int64(entry.f_blocks) * block,
        free: Int64(entry.f_bavail) * block
      )
    }
    return out
  }

  /// Every NTFS partition this Mac can see, mounted or not.
  static func list() -> [[String: Any]] {
    guard let session = DASessionCreate(kCFAllocatorDefault) else { return [] }
    let mounts = mountTable()
    var out: [[String: Any]] = []

    var iterator: io_iterator_t = 0
    // MACH_PORT_NULL is the default main port; `kIOMainPortDefault` needs
    // macOS 12 and the deployment target is 11.
    guard IOServiceGetMatchingServices(mach_port_t(MACH_PORT_NULL), IOServiceMatching("IOMedia"), &iterator) == KERN_SUCCESS else {
      return []
    }
    defer { IOObjectRelease(iterator) }

    var seen = Set<String>()
    var media = IOIteratorNext(iterator)
    while media != 0 {
      defer {
        IOObjectRelease(media)
        media = IOIteratorNext(iterator)
      }
      guard let disk = DADiskCreateFromIOMedia(kCFAllocatorDefault, session, media),
            let description = DADiskCopyDescription(disk) as? [String: Any],
            let bsd = description[kDADiskDescriptionMediaBSDNameKey as String] as? String,
            !seen.contains(bsd)
      else { continue }

      let mount = mounts["/dev/\(bsd)"]
        ?? fuseMount(for: bsd, name: description[kDADiskDescriptionVolumeNameKey as String] as? String, in: mounts)
      guard isNtfs(description, mount: mount) else { continue }
      seen.insert(bsd)
      out.append(row(bsd: bsd, disk: disk, description: description, mount: mount))
    }

    // Stable order: by whole disk, then partition.
    out.sort { ($0["device"] as? String ?? "").localizedStandardCompare($1["device"] as? String ?? "") == .orderedAscending }

    // Forget hibernation marks for drives that have gone away.
    let present = Set(out.compactMap { $0["device"] as? String })
    lock.lock()
    hibernated.formIntersection(present)
    lock.unlock()
    return out
  }

  private static func isNtfs(_ description: [String: Any], mount: Mount?) -> Bool {
    if (description[kDADiskDescriptionMediaWholeKey as String] as? Bool) == true,
       (description[kDADiskDescriptionMediaLeafKey as String] as? Bool) == false {
      return false
    }
    let kind = (description[kDADiskDescriptionVolumeKindKey as String] as? String ?? "").lowercased()
    let content = description[kDADiskDescriptionMediaContentKey as String] as? String ?? ""
    if kind.contains("ntfs") { return true }
    if content == "Windows_NTFS" { return true }
    if let mount {
      let type = mount.type.lowercased()
      if type.contains("ntfs") { return true }
      // ntfs-3g mounts show up as a FUSE file system on a Basic Data
      // partition; exFAT and FAT on the same partition type never do.
      if (type.contains("fuse")) && content.uppercased() == basicDataGuid { return true }
    }
    return false
  }

  private static func row(bsd: String, disk: DADisk, description d: [String: Any], mount: Mount?) -> [String: Any] {
    let name = (d[kDADiskDescriptionVolumeNameKey as String] as? String)
      .flatMap { $0.isEmpty ? nil : $0 }
    let size = (d[kDADiskDescriptionMediaSizeKey as String] as? NSNumber)?.int64Value ?? 0
    // The name points into the DADisk's storage: copy it while the disk is
    // still alive, not after the temporary is released.
    var whole = bsd
    if let wholeDisk = DADiskCopyWholeDisk(disk) {
      withExtendedLifetime(wholeDisk) {
        if let name = DADiskGetBSDName(wholeDisk) { whole = String(cString: name) }
      }
    }
    let uuid = (d[kDADiskDescriptionVolumeUUIDKey as String]).map { value -> String in
      let cf = value as CFTypeRef
      if CFGetTypeID(cf) == CFUUIDGetTypeID() {
        return (CFUUIDCreateString(kCFAllocatorDefault, (cf as! CFUUID)) as String?) ?? ""
      }
      return "\(value)"
    }

    let state: String
    if let mount {
      let type = mount.type.lowercased()
      let ours = type.contains("fuse") || type.contains("ntfs-3g") || type.contains("ntfstool")
      if ours && !mount.readOnly {
        state = "readWrite"
      } else if isMarkedHibernated(bsd) {
        state = "hibernated"
      } else if ours {
        state = "readOnly"
      } else {
        state = "appleReadOnly"
      }
    } else {
      state = isMarkedHibernated(bsd) ? "hibernatedUnmounted" : "unmounted"
    }

    var payload: [String: Any] = [
      "device": bsd,
      "wholeDisk": whole,
      "name": name ?? "Untitled",
      "hasName": name != nil,
      "size": mount?.total ?? size,
      "state": state,
      "internal": d[kDADiskDescriptionDeviceInternalKey as String] as? Bool ?? false,
      "ejectable": d[kDADiskDescriptionMediaEjectableKey as String] as? Bool ?? false,
      "removable": d[kDADiskDescriptionMediaRemovableKey as String] as? Bool ?? false,
      "protocol": d[kDADiskDescriptionDeviceProtocolKey as String] as? String ?? "",
      "model": (d[kDADiskDescriptionDeviceModelKey as String] as? String ?? "").trimmingCharacters(in: .whitespaces),
      "vendor": (d[kDADiskDescriptionDeviceVendorKey as String] as? String ?? "").trimmingCharacters(in: .whitespaces),
      "content": d[kDADiskDescriptionMediaContentKey as String] as? String ?? "",
      "kind": d[kDADiskDescriptionVolumeKindKey as String] as? String ?? "",
    ]
    if let uuid { payload["uuid"] = uuid }
    if let mount {
      payload["mountPoint"] = mount.path
      payload["mountType"] = mount.type
      payload["free"] = mount.free
    }
    return payload
  }

  // MARK: - Mounting

  private static func mountFailure(_ outcome: Elevated.Outcome, device: String) -> [String: Any] {
    if outcome.cancelled {
      return ["ok": false, "cancelled": true, "message": "Cancelled — the drive was left as it was."]
    }
    // ntfs-3g's own exit statuses (`ntfs-3g.probe(8)`). 14 is how ntfs-3g
    // reports *any* EPERM, not only hibernation: macOS refusing to let it open
    // the disk ("Operation not permitted") comes back as 14 too. So the
    // status alone is not proof — only ntfs-3g's own words are.
    let said = outcome.output.lowercased()
    switch outcome.status {
    case .some(let code) where (code == 14 || code == 15) && windowsLeftItOpen(said):
      markHibernated(device, true)
      return [
        "ok": false,
        "hibernated": true,
        "message": hibernatedMessage,
      ]
    case 14, 15, 19:
      // Not Windows: macOS's privacy protection kept ntfs-3g — running as
      // root, but on this app's behalf — from opening the disk.
      return privacyBlocked(outcome)
    case 12:
      return ["ok": false, "message": "That partition is not NTFS after all."]
    case 13:
      return ["ok": false, "message": "The drive’s NTFS structures are damaged. Try Repair, or check it with chkdsk on Windows."]
    case 16:
      return ["ok": false, "message": "The drive is in use by another program. Close it and try again."]
    case 21:
      return [
        "ok": false,
        "fuse": true,
        "message": appleSilicon
          ? "macFUSE’s system extension is not allowed on this Mac yet. On Apple silicon that "
            + "takes a one-time change: start up in Recovery, set Startup Security to Reduced "
            + "Security with kernel extensions allowed, then allow macFUSE in System Settings → "
            + "Privacy & Security and restart."
          : "macFUSE’s system extension is not allowed yet. Allow it in System Settings → "
            + "Privacy & Security, restart, then try again.",
      ]
    default:
      return ["ok": false, "message": "The drive could not be mounted read-write.\(detailSuffix(outcome.output))"]
    }
  }

  private static func privacyBlocked(_ outcome: Elevated.Outcome) -> [String: Any] {
    [
      "ok": false,
      "diskAccess": true,
      "message": "macOS would not let Tidy’s tools open the drive (“Operation not permitted”) — "
        + "the drive itself is fine. Turn on \(Elevated.appName) in System Settings → "
        + "Privacy & Security → Full Disk Access, quit and reopen it, then try again."
        + detailSuffix(outcome.output),
    ]
  }

  private static let hibernatedMessage =
    "Windows did not shut this drive down completely (it is hibernated, "
    + "or Fast Startup is on), so it can only be opened read-only. Shut Windows "
    + "down fully — hold Shift while choosing Shut Down — and plug it back in."

  /// ntfs-3g's own words for a volume Windows left hibernated or with
  /// Fast Startup's cached metadata.
  private static func windowsLeftItOpen(_ lowercasedOutput: String) -> Bool {
    lowercasedOutput.contains("hibernat") || lowercasedOutput.contains("unclean file system")
      || lowercasedOutput.contains("fast restart") || lowercasedOutput.contains("metadata kept")
  }

  /// What ntfs-3g said, appended to a message, trimmed to something readable.
  private static func detailSuffix(_ output: String) -> String {
    let text = output.trimmingCharacters(in: .whitespacesAndNewlines)
    if text.isEmpty { return "" }
    return "\n\nntfs-3g said: \(text.count > 400 ? String(text.prefix(400)) + "…" : text)"
  }

  /// Where a volume should be mounted: `/Volumes/<name>`, made unique if a
  /// different volume already sits there.
  private static func mountPoint(for name: String, device: String) -> String {
    var clean = name.replacingOccurrences(of: "/", with: "-")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    if clean.isEmpty || clean == "Untitled" { clean = "NTFS \(device)" }
    let mounted = Set(mountTable().values.map { $0.path })
    var candidate = "/Volumes/\(clean)"
    var n = 1
    while mounted.contains(candidate) {
      candidate = "/Volumes/\(clean) \(n)"
      n += 1
    }
    return candidate
  }

  private static func currentRow(_ device: String) -> [String: Any]? {
    list().first { $0["device"] as? String == device }
  }

  /// Unmounts whatever has the drive now and mounts it through `ntfs-3g`,
  /// read-write — one password prompt for the lot. If the new mount fails,
  /// the drive is handed back to macOS's own driver, so a failed attempt
  /// never leaves it unmounted.
  static func mountReadWrite(device: String, windowsNames: Bool, extra: [String] = []) -> [String: Any] {
    guard isDeviceName(device) else { return ["ok": false, "message": "That is not a disk."] }
    guard macFuseInstalled else { return ["ok": false, "setup": true, "message": "macFUSE is not installed."] }
    guard let ntfs3g = tool("ntfs-3g") else { return ["ok": false, "setup": true, "message": "ntfs-3g is not installed."] }
    guard let current = currentRow(device) else { return ["ok": false, "message": "That drive is no longer connected."] }
    if current["state"] as? String == "readWrite" {
      return ["ok": true, "message": "Already mounted read-write.", "mountPoint": current["mountPoint"] ?? ""]
    }

    let name = current["name"] as? String ?? device
    let point = mountPoint(for: (current["hasName"] as? Bool ?? false) ? name : "", device: device)
    let q = Elevated.shQuote
    var options = [
      "local", "allow_other", "auto_xattr", "auto_cache", "noappledouble",
      "volname=\(name)", "uid=\(getuid())", "gid=\(getgid())",
    ]
    if windowsNames { options.append("windows_names") }
    options.append(contentsOf: extra)
    let optionArgs = options.map { "-o \(q($0))" }.joined(separator: " ")
    let dev = "/dev/\(device)"

    // Unconditionally: a drive plugged in a moment ago may be mounted by
    // macOS's driver between the check above and this script running.
    var commands: [String] = [
      "/usr/sbin/diskutil unmount \(q(dev)) >/dev/null 2>&1 || true",
    ]
    if let existing = current["mountPoint"] as? String {
      commands.append("/sbin/umount \(q(existing)) >/dev/null 2>&1 || /usr/sbin/diskutil unmount \(q(existing)) >/dev/null 2>&1 || true")
    }
    commands.append("/bin/mkdir -p \(q(point))")
    // ntfs-3g returns once it has handed the volume to macFUSE; the mount can
    // land a moment later (FSKit) or not at all. Wait for it, and count
    // "never" as a FUSE failure (21) rather than report a mount that is not
    // there.
    commands.append(
      "settle() { i=0; while ! /sbin/mount | /usr/bin/grep -qF \(q(" on \(point) (")); do i=$((i+1)); "
        + "if [ $i -gt 40 ]; then return 1; fi; /bin/sleep 0.5; done; }"
    )
    commands.append("s=0; \(q(ntfs3g)) \(q(dev)) \(q(point)) \(optionArgs) || s=$?")
    commands.append("if [ $s -eq 0 ] && ! settle; then s=21; fi")
    // 12–16 are about the volume itself (not NTFS, damaged, hibernated, in
    // use); anything else is macFUSE not running, so try its FSKit backend.
    if Self.fsKitAvailable {
      commands.append(
        "if [ $s -ne 0 ] && { [ $s -lt 12 ] || [ $s -gt 16 ]; }; then s=0; "
          + "\(q(ntfs3g)) \(q(dev)) \(q(point)) \(optionArgs) -o backend=fskit || s=$?; "
          + "if [ $s -eq 0 ] && ! settle; then s=21; fi; fi"
      )
    }
    // On failure: remove the empty folder, give the drive back to macOS's
    // driver, and exit with ntfs-3g's own status so the reason survives.
    commands.append(
      "if [ $s -ne 0 ]; then /bin/rmdir \(q(point)) 2>/dev/null; "
        + "/usr/sbin/diskutil mount \(q(dev)) >/dev/null 2>&1; exit $s; fi"
    )

    let outcome = Elevated.run(commands)
    guard outcome.ok else { return mountFailure(outcome, device: device) }
    rememberFuseMount(device, at: point)
    // ntfs-3g quietly falls back to read-only ("Could not mount read-write,
    // trying read-only") rather than fail, so success is not proof of a
    // writable drive. Ask the mount table.
    if mountTable().values.first(where: { $0.path == point })?.readOnly == true {
      let said = outcome.output.lowercased()
      if windowsLeftItOpen(said) {
        markHibernated(device, true)
        return ["ok": false, "hibernated": true, "mountPoint": point,
                "message": hibernatedMessage + " For now it is open read-only."]
      }
      return ["ok": false, "mountPoint": point,
              "message": "ntfs-3g could only open the drive read-only.\(detailSuffix(outcome.output))"]
    }
    markHibernated(device, false)
    return ["ok": true, "message": "\(name) is mounted read-write.", "mountPoint": point]
  }

  /// Read-only, for a drive Windows left hibernated. macOS's own driver
  /// first — no password needed — and `ntfs-3g -o ro` if it will not.
  static func mountReadOnly(device: String) -> [String: Any] {
    guard isDeviceName(device) else { return ["ok": false, "message": "That is not a disk."] }
    if Shell.run("/usr/sbin/diskutil", ["mount", "readOnly", "/dev/\(device)"]) == 0 {
      let point = currentRow(device)?["mountPoint"] as? String ?? ""
      return ["ok": true, "message": "Mounted read-only.", "mountPoint": point]
    }
    guard let ntfs3g = tool("ntfs-3g"), macFuseInstalled else {
      return ["ok": false, "message": "macOS could not mount the drive."]
    }
    let current = currentRow(device)
    let name = current?["name"] as? String ?? device
    let point = mountPoint(for: (current?["hasName"] as? Bool ?? false) ? name : "", device: device)
    let q = Elevated.shQuote
    let outcome = Elevated.run([
      "/bin/mkdir -p \(q(point))",
      "\(q(ntfs3g)) \(q("/dev/\(device)")) \(q(point)) -o ro -o local -o allow_other -o \(q("volname=\(name)")) "
        + "|| { s=$?; /bin/rmdir \(q(point)) 2>/dev/null; exit $s; }",
    ])
    guard outcome.ok else {
      if outcome.cancelled { return ["ok": false, "cancelled": true, "message": "Cancelled."] }
      if Elevated.blockedByPrivacy(outcome) { return privacyBlocked(outcome) }
      return ["ok": false, "message": "The drive could not be mounted. \(outcome.output)"]
    }
    return ["ok": true, "message": "Mounted read-only.", "mountPoint": point]
  }

  /// Wipes Windows' hibernation file and mounts read-write. Anything unsaved
  /// in the hibernated Windows session is lost — the UI says so first.
  static func removeHibernation(device: String, windowsNames: Bool) -> [String: Any] {
    let result = mountReadWrite(device: device, windowsNames: windowsNames, extra: ["remove_hiberfile"])
    if result["ok"] as? Bool == true {
      var payload = result
      payload["message"] = "Hibernation data removed; the drive is mounted read-write."
      return payload
    }
    return result
  }

  /// Unmounts, falling back to root for a mount root owns.
  static func unmount(device: String) -> String? {
    guard isDeviceName(device) else { return "That is not a disk." }
    // By mount point: an FSKit-backed ntfs-3g mount is not on the partition's
    // own device node.
    let row = currentRow(device)
    let target = row?["mountPoint"] as? String ?? "/dev/\(device)"
    // `diskutil` will not unmount an FSKit-backed FUSE volume; `umount` will.
    let fuse = (row?["mountType"] as? String ?? "").lowercased().contains("fuse")
    let ok = fuse
      ? Shell.run("/sbin/umount", [target]) == 0
      : Shell.run("/usr/sbin/diskutil", ["unmount", target]) == 0
    if ok {
      rememberFuseMount(device, at: nil)
      return nil
    }
    let outcome = Elevated.run([
      fuse ? "/sbin/umount \(Elevated.shQuote(target))" : "/usr/sbin/diskutil unmount \(Elevated.shQuote(target))",
    ])
    if outcome.ok {
      rememberFuseMount(device, at: nil)
      return nil
    }
    if outcome.cancelled { return "Cancelled — the drive is still mounted." }
    return "The drive is in use. Close any files open on it and try again."
  }

  /// Ejects the whole disk the partition is on — every volume on it.
  static func eject(device: String) -> String? {
    guard isDeviceName(device) else { return "That is not a disk." }
    let row = currentRow(device)
    let whole = row?["wholeDisk"] as? String ?? device
    // A FUSE mount is not on the disk's device nodes, so unmountDisk would
    // miss it: take it down by path first.
    if let point = row?["mountPoint"] as? String,
       (row?["mountType"] as? String ?? "").lowercased().contains("fuse") {
      _ = Shell.run("/sbin/umount", [point])
    }
    if Shell.run("/usr/sbin/diskutil", ["eject", "/dev/\(whole)"]) == 0 {
      rememberFuseMount(device, at: nil)
      return nil
    }
    let q = Elevated.shQuote
    let unmountFuse = (row?["mountPoint"] as? String).map { "/sbin/umount -f \(q($0)) >/dev/null 2>&1 || true" }
    let outcome = Elevated.run([
      unmountFuse ?? "true",
      "/usr/sbin/diskutil unmountDisk \(q("/dev/\(whole)")) >/dev/null",
      "/usr/sbin/diskutil eject \(q("/dev/\(whole)")) >/dev/null",
    ])
    if outcome.ok { return nil }
    if outcome.cancelled { return "Cancelled — the drive is still connected." }
    return "The drive is in use. Close any files open on it and try again."
  }

  /// `ntfsfix`: clears the dirty flag and resets the journal, the same
  /// first-aid Windows' `chkdsk` starts with. Unmounts first and leaves the
  /// drive unmounted — mounting is a separate choice.
  static func repair(device: String) -> [String: Any] {
    guard isDeviceName(device) else { return ["ok": false, "message": "That is not a disk."] }
    guard let ntfsfix = tool("ntfsfix") else {
      return ["ok": false, "setup": true, "message": "ntfsfix is not installed (it comes with ntfs-3g)."]
    }
    let q = Elevated.shQuote
    let dev = q("/dev/\(device)")
    let target = q(currentRow(device)?["mountPoint"] as? String ?? "/dev/\(device)")
    let outcome = Elevated.run([
      "/sbin/umount \(target) >/dev/null 2>&1 || /usr/sbin/diskutil unmount \(target) >/dev/null 2>&1 || true",
      "\(q(ntfsfix)) -d \(dev)",
    ])
    if outcome.ok {
      markHibernated(device, false)
      rememberFuseMount(device, at: nil)
      let summary = outcome.output.split(separator: "\n").last.map(String.init) ?? ""
      return ["ok": true, "message": "Repair finished. \(summary)".trimmingCharacters(in: .whitespaces), "log": outcome.output]
    }
    if outcome.cancelled { return ["ok": false, "cancelled": true, "message": "Cancelled — nothing was changed."] }
    if Elevated.blockedByPrivacy(outcome) { return privacyBlocked(outcome) }
    return ["ok": false, "message": "ntfsfix could not repair the drive. \(outcome.output)", "log": outcome.output]
  }

  /// `disk4s1`-shaped, so nothing else can be smuggled into a command.
  private static func isDeviceName(_ value: String) -> Bool {
    value.range(of: "^disk[0-9]+(s[0-9]+)*$", options: .regularExpression) != nil
  }

  // MARK: - Finder, notifications, settings

  static func reveal(path: String) -> String? {
    guard !path.isEmpty, FileManager.default.fileExists(atPath: path) else {
      return "The drive is not mounted."
    }
    NSWorkspace.shared.open(URL(fileURLWithPath: path))
    return nil
  }

  static func notify(title: String, body: String) {
    let center = UNUserNotificationCenter.current()
    center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
      guard granted else { return }
      let content = UNMutableNotificationContent()
      content.title = title
      content.body = body
      center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }
  }

  /// Where macOS lists system and file-system extensions to allow.
  static func openSystemExtensions() {
    let urls = [
      "x-apple.systempreferences:com.apple.preference.security?General",
      "x-apple.systempreferences:com.apple.LoginItems-Settings.extension",
    ]
    for raw in urls {
      if let url = URL(string: raw), NSWorkspace.shared.open(url) { return }
    }
  }
}

/// Pushes DiskArbitration's disk events to Dart.
///
/// Every callback is coalesced into one `changed` event a moment later: a
/// drive being plugged in fires an appear for the whole disk, one per
/// partition, and a description change when it mounts — the page wants one
/// refresh, not five. `appeared` carries the partitions that arrived, which is
/// what auto-mount keys off.
final class DiskWatcher: NSObject, FlutterStreamHandler {
  static let shared = DiskWatcher()

  private var session: DASession?
  private var sink: FlutterEventSink?
  private var pendingAppeared = Set<String>()
  private var scheduled = false
  /// DiskArbitration replays every existing disk as "appeared" when a
  /// callback is registered. Those are not arrivals.
  private var primed = false

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    sink = events
    start()
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    stop()
    return nil
  }

  private func start() {
    guard session == nil, let session = DASessionCreate(kCFAllocatorDefault) else { return }
    self.session = session
    primed = false
    let context = Unmanaged.passUnretained(self).toOpaque()

    DARegisterDiskAppearedCallback(session, nil, { disk, context in
      guard let context else { return }
      let watcher = Unmanaged<DiskWatcher>.fromOpaque(context).takeUnretainedValue()
      let name = DADiskGetBSDName(disk).map { String(cString: $0) }
      watcher.record(appeared: name)
    }, context)
    DARegisterDiskDisappearedCallback(session, nil, { _, context in
      guard let context else { return }
      Unmanaged<DiskWatcher>.fromOpaque(context).takeUnretainedValue().record(appeared: nil)
    }, context)
    DARegisterDiskDescriptionChangedCallback(session, nil, nil, { _, _, context in
      guard let context else { return }
      Unmanaged<DiskWatcher>.fromOpaque(context).takeUnretainedValue().record(appeared: nil)
    }, context)

    DASessionScheduleWithRunLoop(session, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
    // The replay of existing disks arrives synchronously-ish on the next run
    // loop turns; anything after this is a real arrival.
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
      self?.primed = true
      self?.pendingAppeared.removeAll()
    }
  }

  private func stop() {
    guard let session else { return }
    DASessionUnscheduleFromRunLoop(session, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
    self.session = nil
  }

  private func record(appeared name: String?) {
    if primed, let name { pendingAppeared.insert(name) }
    guard primed, !scheduled else { return }
    scheduled = true
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
      guard let self else { return }
      self.scheduled = false
      let appeared = Array(self.pendingAppeared)
      self.pendingAppeared.removeAll()
      self.sink?(["event": "changed", "appeared": appeared])
    }
  }
}
