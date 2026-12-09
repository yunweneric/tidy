## 🧹 Tidy v1.0.20

| Download | For |
| --- | --- |
| `Tidy-1.0.20.dmg` | A first install — drag Tidy to Applications |
| `Tidy-1.0.20-macos.zip` | What the in-app updater downloads |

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

### Six new pages, after Mole

Tidy now covers what [Mole](https://github.com/tw93/mole) does on the command
line, as pages:

- **Optimize** — macOS upkeep: rebuild caches and indexes, flush DNS, thin
  local snapshots, run the periodic scripts. Admin tasks go through macOS's own
  administrator dialog, and Run all asks once for all of them.
- **Purge** — build output in your projects (`node_modules`, `target`,
  `build`, `.dart_tool`, Pods…), grouped per project. Anything touched this
  week is left unticked, and folders git tracks are never listed.
- **Installers** — DMG, PKG, ISO and XIP files, and zips holding an app, in
  Downloads, Desktop, Homebrew, Mail and Telegram.
- **Slim** — removes the Intel code universal apps carry on Apple Silicon. It
  works on a copy, verifies it with code signing and Gatekeeper, and moves the
  original to the Trash.
- **NTFS Drives** — read *and* write Windows-formatted drives. Read-write mounts
  run ntfs-3g on FUSE-T, so there is no kernel extension and no "System
  Extension Blocked" prompt. Mount, unmount, eject, repair, clear Windows
  hibernation, and auto-mount on plug-in.
- **All Tools** — every scanner on its own (System Junk, Developer Junk,
  Unused Apps, Duplicates, Large & Old Files, Downloads, Purge, Installers),
  for when you want one check and not the whole module.

Settings gains **Cleaning** (protected paths no scan may ever offer, purge
folders, tasks Run all skips), **NTFS Drives**, and **Touch ID for sudo**, which
shows the exact `/etc/pam.d/sudo_local` it would write before it writes it.

### You can watch long actions happen

Removing things used to show a spinner that said the same thing for twenty
seconds. Now:

- **Cleaning a scan** shows a ring for the share done, the bytes actually freed
  so far, and the names of what just went.
- **Recycle Bin** — emptying it, deleting forever and putting back all show a
  progress card with a count, the item being worked on and the space freed or
  restored, and the list empties as it goes. Measuring the Trash shows a loader
  instead of a bare spinner.
- Refresh buttons spin and stop taking clicks while they work.

### A new look

- A new logo: a T made of two rounded bars. Release builds are violet, dev
  builds amber.
- The menu bar popovers are redesigned in the manner of Control Center: inset
  rounded modules, ring gauges for CPU, memory and disk, segmented tabs.
- Pages that open on an explanation now frame it as a note, the same way on
  every page.

### Fixes

- Touch ID for sudo and NTFS mounts no longer fail silently without Full Disk
  Access. They say it is a privacy block and offer to open the setting — a
  drive is only called hibernated when ntfs-3g actually says so.
- Tidy now needs **macOS 12 or later** (was 11).
