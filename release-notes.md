## 🧹 Tidy v1.0.21

| Download | For |
| --- | --- |
| `Tidy-1.0.21.dmg` | A first install — drag Tidy to Applications |
| `Tidy-1.0.21-macos.zip` | What the in-app updater downloads |

> **Unsigned build.** Tidy is not signed with a Developer ID and not
> notarized, so the first launch is blocked: open **System Settings →
> Privacy & Security** and choose **Open Anyway** (right-click → Open no
> longer bypasses Gatekeeper on macOS 15+). Updates are verified against
> the SHA-256 digest published below rather than a code signature.

Tidy runs outside the App Sandbox so it can inspect `/Applications`
and `~/Library`. Grant it **Full Disk Access** in System Settings and
relaunch — macOS caches that decision per process, so the grant only
takes effect after a restart of the app.

Verify your download against `SHA256SUMS.txt`:
`shasum -a 256 -c SHA256SUMS.txt --ignore-missing`

---

### Tidy now starts in the background

Opening Tidy no longer opens its window. It starts in the menu bar and stays
there until you ask for the window — from the Dock icon, **Open Tidy** in an
icon's right-click menu, or a link in a popover. The clipboard recorder, the
network sampler and every menu bar icon are running before any window exists.

### AI usage: exact reset times, and the week on the bar

- **Exact reset times.** Limit rows read `Resets 3:40 PM (in 2h 39m)` — or
  `Tomorrow 3:40 PM`, `Mon 9:00 AM` — instead of only a countdown. The AI icon's
  tooltip lists the session and weekly reset time for each provider.
- **Weekly percentage on the menu bar.** The percentage style now shows the
  session and the week together, `47% · 12% wk`.
- **Codex weekly window.** Codex publishes a weekly allowance beside its session;
  Tidy now reads it and draws a Weekly row in the popover. The first launch
  rescans your AI logs once to pick it up.
