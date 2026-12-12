import Foundation
import FlutterMacOS
import LocalAuthentication

/// Touch ID for `sudo` — Mole's `touchid`.
///
/// macOS 14 and later read `/etc/pam.d/sudo_local`, a file that survives
/// system updates and is included by `/etc/pam.d/sudo`. Enabling adds one
/// line to it — `auth sufficient pam_tid.so` — and disabling removes it.
/// Nothing else in the file is touched. `/etc/pam.d/sudo` itself is never
/// edited: an update would undo that, and a typo there locks `sudo` out.
///
/// The new file is computed here, shown to the user as a preview, and only
/// then written, as root, through [Elevated].
enum TouchIdChannel {
  static let channelName = "com.yunweneric.tidy/touchid"

  private static let localPath = "/etc/pam.d/sudo_local"
  private static let templatePath = "/etc/pam.d/sudo_local.template"
  private static let line = "auth       sufficient     pam_tid.so"

  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "status":
        channelBackground({ status() }, deliver: result)
      case "set":
        let enable = (call.arguments as? [String: Any])?["enabled"] as? Bool ?? false
        channelBackground({ set(enabled: enable) }, deliver: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  /// Whether it is on, whether it can be, and the file before and after each
  /// change — the preview Mole's `--dry-run` prints.
  static func status() -> [String: Any] {
    let supported = FileManager.default.fileExists(atPath: templatePath)
    let current = currentContents()
    var payload: [String: Any] = [
      "supported": supported,
      "hasTouchId": hasTouchId(),
      "enabled": isEnabled(current),
      "path": localPath,
      "current": current ?? "",
      "exists": current != nil,
    ]
    if supported {
      payload["whenEnabled"] = contents(enabled: true, from: current)
      payload["whenDisabled"] = contents(enabled: false, from: current)
    }
    return payload
  }

  static func set(enabled: Bool) -> [String: Any] {
    guard FileManager.default.fileExists(atPath: templatePath) else {
      return ["ok": false, "message": "Touch ID for sudo needs macOS 14 Sonoma or later."]
    }
    let next = contents(enabled: enabled, from: currentContents())
    let encoded = Data(next.utf8).base64EncodedString()
    let q = Elevated.shQuote
    let outcome = Elevated.run([
      "/bin/echo \(q(encoded)) | /usr/bin/base64 -D > \(q(localPath)).tidy",
      "/usr/sbin/chown root:wheel \(q(localPath)).tidy",
      "/bin/chmod 444 \(q(localPath)).tidy",
      "/bin/mv -f \(q(localPath)).tidy \(q(localPath))",
    ])
    if outcome.cancelled { return ["ok": false, "cancelled": true, "message": "Cancelled — nothing was changed."] }
    if Elevated.blockedByPrivacy(outcome) {
      return [
        "ok": false,
        "diskAccess": true,
        "message": "macOS blocked the change: writing to /etc/pam.d needs Full Disk Access, "
          + "even with your password. Turn on \(Elevated.appName) in System Settings → "
          + "Privacy & Security → Full Disk Access, quit and reopen it, then try again.",
      ]
    }
    if !outcome.ok { return ["ok": false, "message": "macOS refused the change. \(outcome.output)"] }
    // Trust the file, not the script: report what is actually there now.
    guard isEnabled(currentContents()) == enabled else {
      return ["ok": false, "message": "The change did not stick — \(localPath) is unchanged."]
    }
    return ["ok": true]
  }

  // MARK: - File

  private static func currentContents() -> String? {
    try? String(contentsOfFile: localPath, encoding: .utf8)
  }

  private static func isTouchIdLine(_ raw: Substring) -> Bool {
    let words = raw.split(whereSeparator: { $0 == " " || $0 == "\t" })
    return words.count >= 3 && words[0] == "auth" && words[1] == "sufficient"
      && words[2] == "pam_tid.so"
  }

  private static func isCommentedTouchIdLine(_ raw: Substring) -> Bool {
    let trimmed = raw.drop(while: { $0 == " " || $0 == "\t" })
    guard trimmed.hasPrefix("#") else { return false }
    return isTouchIdLine(trimmed.dropFirst().drop(while: { $0 == " " || $0 == "\t" }))
  }

  private static func isEnabled(_ text: String?) -> Bool {
    guard let text else { return false }
    return text.split(separator: "\n", omittingEmptySubsequences: false).contains {
      isTouchIdLine($0.drop(while: { $0 == " " || $0 == "\t" }))
    }
  }

  /// The file with the Touch ID line on or off. Starts from the template when
  /// there is no file yet, so its explanatory comments come along.
  static func contents(enabled: Bool, from current: String?) -> String {
    let base = current
      ?? (try? String(contentsOfFile: templatePath, encoding: .utf8))
      ?? "# sudo_local: local config file which survives system update and is included for sudo\n"
    var lines = base.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    if lines.last == "" { lines.removeLast() }

    if enabled {
      if isEnabled(base) { return base }
      // Uncomment the template's own line if it is there; otherwise append.
      if let index = lines.firstIndex(where: { isCommentedTouchIdLine(Substring($0)) }) {
        lines[index] = line
      } else {
        lines.append(line)
      }
    } else {
      lines.removeAll { isTouchIdLine(Substring($0).drop(while: { $0 == " " || $0 == "\t" })) }
    }
    return lines.joined(separator: "\n") + "\n"
  }

  private static func hasTouchId() -> Bool {
    let context = LAContext()
    var error: NSError?
    if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) {
      return true
    }
    // Enrolled-or-not aside, the sensor exists unless macOS says there is no
    // biometry at all.
    if let error, error.code == LAError.biometryNotAvailable.rawValue {
      return false
    }
    return context.biometryType != .none
  }
}
