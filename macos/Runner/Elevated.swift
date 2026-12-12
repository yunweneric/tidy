import Foundation

/// Running shell commands as root, behind the system's own password dialog.
///
/// Tidy has no privileged helper. Everything that needs root — removing a
/// machine-wide launch item, mounting an NTFS drive read-write, flushing the
/// DNS cache, turning on Touch ID for `sudo` — goes through `osascript`'s
/// `do shell script … with administrator privileges`. The prompt is drawn by
/// macOS, not by us, and macOS keeps the authorization for a few minutes, so a
/// run of elevated actions asks once.
///
/// One call runs one script, so a multi-step change (unmount, then mount) is
/// one prompt rather than two.
enum Elevated {
  /// What came back from an elevated script.
  struct Outcome {
    /// The script ran and printed [sentinel] at the end.
    let ok: Bool

    /// The user dismissed the password dialog. Not a failure — nothing ran.
    let cancelled: Bool

    /// Everything the script wrote, stdout and stderr together, without the
    /// sentinel. What to show when [ok] is false and [cancelled] is not.
    let output: String

    /// The script's own exit status when it failed, if the shell reported one.
    let status: Int32?
  }

  /// Printed last by every script, so success is a fact read from the output
  /// rather than inferred from `osascript`'s exit status — which is non-zero
  /// both for a failing command and for a cancelled prompt.
  private static let sentinel = "tidy-elevated-ok"

  /// Runs [commands] as one `/bin/sh` script with root privileges.
  ///
  /// Commands are joined with `&&` semantics: the first one to fail stops the
  /// script, and its status comes back in [Outcome.status]. Pass commands that
  /// may legitimately fail with `|| true` appended.
  static func run(_ commands: [String]) -> Outcome {
    let body = "set -e; " + commands.joined(separator: "; ")
      + "; echo \(sentinel)"
    // `2>&1` inside the elevated shell: `do shell script` only returns stdout,
    // and the interesting half of a failing mount is on stderr.
    let shell = "/bin/sh -c \(shQuote(body)) 2>&1"
    let script = "do shell script \(appleScriptLiteral(shell)) with administrator privileges"

    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    task.arguments = ["-e", script]
    let out = Pipe()
    let err = Pipe()
    task.standardOutput = out
    task.standardError = err

    do {
      try task.run()
    } catch {
      return Outcome(ok: false, cancelled: false, output: "osascript could not be started.", status: nil)
    }
    let stdout = String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    let stderr = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    task.waitUntilExit()

    if stdout.contains(sentinel) {
      let clean = stdout.replacingOccurrences(of: sentinel, with: "")
        .trimmingCharacters(in: .whitespacesAndNewlines)
      return Outcome(ok: true, cancelled: false, output: clean, status: 0)
    }

    // "User canceled. (-128)" — the dialog was dismissed.
    if stderr.contains("(-128)") {
      return Outcome(ok: false, cancelled: true, output: "", status: nil)
    }

    // osascript reports a failing script as
    // `execution error: <output> (<status>)`. Pull both apart.
    var message = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
    var status: Int32?
    if let range = message.range(of: "execution error: ") {
      message = String(message[range.upperBound...])
    }
    if let open = message.range(of: " (", options: .backwards),
       message.hasSuffix(")") {
      let code = message[open.upperBound..<message.index(before: message.endIndex)]
      status = Int32(code)
      message = String(message[..<open.lowerBound])
    }
    return Outcome(
      ok: false,
      cancelled: false,
      output: message.trimmingCharacters(in: .whitespacesAndNewlines),
      status: status
    )
  }

  /// macOS's privacy protection (TCC) stopped the script, not Unix
  /// permissions: root still answers to the privacy settings of the app that
  /// started it, so without Full Disk Access a root `sh` cannot create a file
  /// in /etc/pam.d or open an external disk. TCC denials surface as EPERM,
  /// "Operation not permitted"; a plain permission problem is EACCES,
  /// "Permission denied".
  static func blockedByPrivacy(_ outcome: Outcome) -> Bool {
    !outcome.ok && !outcome.cancelled && outcome.output.contains("Operation not permitted")
  }

  /// The app's own name, for messages that tell the user what to allow.
  static var appName: String {
    Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Tidy"
  }

  /// The message to show for an outcome that was not [Outcome.ok], or nil
  /// when it was. [action] names what was being attempted ("mount the drive").
  static func failureMessage(_ outcome: Outcome, action: String) -> String? {
    if outcome.ok { return nil }
    if outcome.cancelled { return "Cancelled — nothing was changed." }
    let detail = outcome.output.isEmpty ? "" : " \(outcome.output)"
    return "Could not \(action).\(detail)"
  }

  /// Single-quotes a value for `/bin/sh`, so a path with a space or a quote in
  /// it cannot turn into extra arguments.
  static func shQuote(_ value: String) -> String {
    "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
  }

  /// Wraps a shell command as an AppleScript string literal.
  static func appleScriptLiteral(_ value: String) -> String {
    let escaped = value
      .replacingOccurrences(of: "\\", with: "\\\\")
      .replacingOccurrences(of: "\"", with: "\\\"")
    return "\"\(escaped)\""
  }
}
