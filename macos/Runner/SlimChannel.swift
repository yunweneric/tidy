import Cocoa
import FlutterMacOS

/// Slim: removes the Intel code universal apps carry on an Apple Silicon Mac
/// — Mole's `slim`, as a page.
///
/// Every app here is changed on a copy, and the copy only replaces the app
/// once it has kept its Apple Silicon code and passes both the code-signing
/// check and Gatekeeper. Any failure throws the copy away and leaves the app
/// exactly as it was. The original goes to the Trash, so even a slimmed app
/// can be put back.
///
/// Only Mach-O files that carry their own signature are thinned: each slice of
/// a universal binary is signed on its own, so dropping the Intel slice leaves
/// the Apple Silicon signature untouched. A file the bundle's seal hashes as
/// plain data would break the seal — the verify step catches that, and the app
/// is left alone.
enum SlimChannel {
  static let channelName = "com.yunweneric.tidy/slim"

  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "supported":
        result(isAppleSilicon)
      case "list":
        channelBackground({ list() }, deliver: result)
      case "slim":
        let path = (call.arguments as? [String: Any])?["path"] as? String ?? ""
        channelBackground({ channelOutcome(slim(appPath: path)) }, deliver: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  // MARK: - Listing

  static var isAppleSilicon: Bool {
    var value: Int32 = 0
    var size = MemoryLayout<Int32>.size
    // hw.optional.arm64 is 1 on Apple Silicon, including under Rosetta.
    return sysctlbyname("hw.optional.arm64", &value, &size, nil, 0) == 0 && value == 1
  }

  /// Apps that can be slimmed, with the bytes their Intel code takes.
  static func list() -> [[String: Any]] {
    guard isAppleSilicon else { return [] }
    let fm = FileManager.default
    let roots = ["/Applications", NSHomeDirectory() + "/Applications"]
    var out: [[String: Any]] = []
    let running = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleURL?.path })

    for root in roots {
      guard let names = try? fm.contentsOfDirectory(atPath: root) else { continue }
      for name in names where name.hasSuffix(".app") {
        let path = (root as NSString).appendingPathComponent(name)
        if let row = candidate(path: path, running: running) { out.append(row) }
      }
    }
    return out.sorted { ($0["intelBytes"] as? Int64 ?? 0) > ($1["intelBytes"] as? Int64 ?? 0) }
  }

  /// One row, or nil when the app is not ours to change.
  private static func candidate(path: String, running: Set<String>) -> [String: Any]? {
    let fm = FileManager.default
    guard let bundle = Bundle(path: path), let exe = bundle.executableURL else { return nil }
    let id = bundle.bundleIdentifier ?? ""

    // Apple's own apps, App Store apps (re-signing would break their receipt),
    // apps another user owns, and apps someone told to open using Rosetta.
    if id.hasPrefix("com.apple.") { return nil }
    if fm.fileExists(atPath: path + "/Contents/_MASReceipt") { return nil }
    if let owner = (try? fm.attributesOfItem(atPath: path))?[.ownerAccountID] as? NSNumber,
       owner.uint32Value != getuid() { return nil }
    if prefersRosetta(bundleId: id) { return nil }

    guard isFat(exe.path) else { return nil }

    // Developer ID only: an ad-hoc or unsigned app has no seal worth keeping,
    // and an App Store app is caught above.
    let signature = CodeSignature.inspect(path: path)
    guard signature["signed"] as? Bool == true,
          signature["adhoc"] as? Bool != true,
          let authority = signature["authority"] as? String,
          authority.hasPrefix("Developer ID Application")
    else { return nil }

    var intel: Int64 = 0
    forEachMachO(in: path) { file in intel += intelBytes(file) }
    guard intel > 0 else { return nil }

    return [
      "path": path,
      "name": (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
        ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
        ?? (path as NSString).lastPathComponent.replacingOccurrences(of: ".app", with: ""),
      "bundleId": id,
      "version": bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
      "intelBytes": intel,
      "running": running.contains(path),
    ]
  }

  /// "Open using Rosetta" in Get Info. LaunchServices keeps it per bundle id
  /// under "Architectures for arm64", with "x86_64" for the apps it applies to.
  private static func prefersRosetta(bundleId: String) -> Bool {
    let plist = NSHomeDirectory()
      + "/Library/Preferences/com.apple.LaunchServices/com.apple.LaunchServices.plist"
    guard !bundleId.isEmpty,
          let prefs = NSDictionary(contentsOfFile: plist),
          let archs = prefs["Architectures for arm64"] as? [String: [Any]],
          let entry = archs[bundleId]
    else { return false }
    return entry.contains { ($0 as? String) == "x86_64" }
  }

  // MARK: - Mach-O

  private static let fatMagic: UInt32 = 0xCAFEBABE
  private static let fatMagic64: UInt32 = 0xCAFEBABF
  private static let cpuX86_64: UInt32 = 0x0100_0007

  /// The fat header's architectures: (cputype, size). Empty for anything that
  /// is not a universal Mach-O. Java class files share the magic number, so a
  /// header claiming more than a handful of architectures is not one of ours.
  private static func fatArchs(_ path: String) -> [(cpu: UInt32, size: UInt64)] {
    guard let handle = FileHandle(forReadingAtPath: path) else { return [] }
    defer { try? handle.close() }
    guard let header = try? handle.read(upToCount: 8), header.count == 8 else { return [] }
    let magic = header.withUnsafeBytes { UInt32(bigEndian: $0.load(as: UInt32.self)) }
    guard magic == fatMagic || magic == fatMagic64 else { return [] }
    let count = header.withUnsafeBytes { UInt32(bigEndian: $0.load(fromByteOffset: 4, as: UInt32.self)) }
    guard count > 0, count < 8 else { return [] }
    let entry = magic == fatMagic64 ? 32 : 20
    guard let table = try? handle.read(upToCount: Int(count) * entry),
          table.count == Int(count) * entry else { return [] }
    return (0..<Int(count)).map { i in
      table.withUnsafeBytes { raw -> (UInt32, UInt64) in
        let base = i * entry
        let cpu = UInt32(bigEndian: raw.load(fromByteOffset: base, as: UInt32.self))
        let size: UInt64 = magic == fatMagic64
          ? UInt64(bigEndian: raw.load(fromByteOffset: base + 16, as: UInt64.self))
          : UInt64(UInt32(bigEndian: raw.load(fromByteOffset: base + 12, as: UInt32.self)))
        return (cpu, size)
      }
    }
  }

  private static func isFat(_ path: String) -> Bool {
    let archs = fatArchs(path)
    return archs.contains { $0.cpu == cpuX86_64 } && archs.contains { $0.cpu != cpuX86_64 }
  }

  private static func intelBytes(_ path: String) -> Int64 {
    guard isFat(path) else { return 0 }
    return Int64(fatArchs(path).filter { $0.cpu == cpuX86_64 }.reduce(0) { $0 + $1.size })
  }

  /// Every regular file under [bundle] that is a universal Mach-O with its
  /// own signature. Links are not followed: frameworks are full of them, and
  /// following one would thin the same binary twice.
  private static func forEachMachO(in bundle: String, _ body: (String) -> Void) {
    let fm = FileManager.default
    guard let walker = fm.enumerator(
      at: URL(fileURLWithPath: bundle),
      includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
      options: []
    ) else { return }
    for case let url as URL in walker {
      let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
      guard values?.isRegularFile == true, values?.isSymbolicLink != true else { continue }
      guard isFat(url.path) else { continue }
      guard CodeSignature.inspect(path: url.path)["signed"] as? Bool == true else { continue }
      body(url.path)
    }
  }

  // MARK: - Slimming

  /// Slims one app. Nil when it worked, otherwise why the app was left alone.
  static func slim(appPath: String) -> String? {
    let fm = FileManager.default
    let original = URL(fileURLWithPath: appPath)
    guard isAppleSilicon else { return "This Mac is not an Apple Silicon Mac." }
    guard candidate(path: appPath, running: []) != nil else {
      return "This app can no longer be slimmed."
    }
    if NSWorkspace.shared.runningApplications.contains(where: { $0.bundleURL?.path == appPath }) {
      return "Quit the app first."
    }

    // A scratch folder on the same volume, so the swap is a rename.
    let scratch: URL
    do {
      scratch = try fm.url(
        for: .itemReplacementDirectory, in: .userDomainMask,
        appropriateFor: original, create: true)
    } catch {
      return "Could not make room to work on a copy: \(error.localizedDescription)"
    }
    defer { try? fm.removeItem(at: scratch) }
    let copy = scratch.appendingPathComponent(original.lastPathComponent)

    do {
      try fm.copyItem(at: original, to: copy)
    } catch {
      return "Could not copy the app: \(error.localizedDescription)"
    }

    var thinned = 0
    var failure: String?
    forEachMachO(in: copy.path) { file in
      guard failure == nil else { return }
      let out = file + ".slim"
      let lipo = run("/usr/bin/lipo", [file, "-remove", "x86_64", "-output", out])
      guard lipo.status == 0 else {
        failure = "lipo could not thin \((file as NSString).lastPathComponent): \(lipo.output)"
        return
      }
      do {
        // Keep the file's mode (executable bits) on the thinned copy.
        let attrs = try fm.attributesOfItem(atPath: file)
        try fm.removeItem(atPath: file)
        try fm.moveItem(atPath: out, toPath: file)
        if let perms = attrs[.posixPermissions] {
          try fm.setAttributes([.posixPermissions: perms], ofItemAtPath: file)
        }
        thinned += 1
      } catch {
        failure = "Could not replace \((file as NSString).lastPathComponent): \(error.localizedDescription)"
      }
    }
    if let failure { return failure }
    guard thinned > 0 else { return "There was no Intel code to remove." }

    // The checks that decide whether the copy is allowed to replace the app.
    let arch = fatArchs(Bundle(url: copy)?.executableURL?.path ?? "")
    if arch.contains(where: { $0.cpu == cpuX86_64 }) {
      return "The Intel code was not removed."
    }
    let verify = run("/usr/bin/codesign", ["--verify", "--deep", "--strict", copy.path])
    guard verify.status == 0 else {
      return "The slimmed copy failed the code-signing check, so the app was left as it was."
    }
    let gatekeeper = run("/usr/sbin/spctl", ["--assess", "--type", "execute", copy.path])
    guard gatekeeper.status == 0 else {
      return "Gatekeeper would not accept the slimmed copy, so the app was left as it was."
    }

    // Swap: the original to the Trash, the copy into its place. If the move
    // in fails, the original comes straight back out of the Trash.
    var trashed: NSURL?
    do {
      try fm.trashItem(at: original, resultingItemURL: &trashed)
    } catch {
      return "Could not move the original to the Trash: \(error.localizedDescription)"
    }
    do {
      try fm.moveItem(at: copy, to: original)
    } catch {
      if let trashed = trashed as URL? { try? fm.moveItem(at: trashed, to: original) }
      return "Could not put the slimmed app in place: \(error.localizedDescription)"
    }
    return nil
  }

  private static func run(_ tool: String, _ args: [String]) -> (status: Int32, output: String) {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: tool)
    process.arguments = args
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = pipe
    do {
      try process.run()
    } catch {
      return (-1, error.localizedDescription)
    }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return (process.terminationStatus, String(data: data, encoding: .utf8) ?? "")
  }
}
