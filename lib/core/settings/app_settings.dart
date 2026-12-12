import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:tidy/features/ai_usage/data/models/ai_menu_bar_style.dart';
import 'package:tidy/features/ai_usage/data/models/ai_readout_scope.dart';
import 'package:tidy/features/ai_usage/data/models/ai_window_style.dart';
import 'package:tidy/features/menubar/domain/menu_bar_surface.dart';
import 'package:tidy/core/logging/logging.dart';
import 'package:tidy/core/design/brand.dart';
import 'package:tidy/features/clipboard/data/models/clipboard_prefs.dart';
import 'package:tidy/features/network/data/models/network_prefs.dart';
import 'package:tidy/features/network/data/models/network_units.dart';
import 'package:path/path.dart' as p;

/// User preferences, persisted as JSON next to the scan cache.
///
/// A plain file rather than `shared_preferences`: the project already reads and
/// writes its own Application Support directory, the payload is three fields,
/// and it keeps the dependency list honest.
class AppSettings extends ChangeNotifier {
  AppSettings._(this._file, this._values);

  final File? _file;
  final Map<String, dynamic> _values;

  static const String _themeKey = 'themeMode';
  static const String _reduceMotionKey = 'reduceMotion';
  static const String _onboardingKey = 'onboardingCompletedVersion';
  static const String _coverageNoteKey = 'smartCareCoverageSeen';
  static const String _clutterCoverageKey = 'clutterCoverageSeen';
  static const String _appDataAskedKey = 'appDataAccessRequested';

  // Clipboard. These four are also read directly by `ClipboardStore.swift` at
  // launch, so the native store honours the user's limits before any Flutter
  // engine has spoken. Renaming one here means renaming it there.
  static const String _clipboardEnabledKey = 'clipboardEnabled';
  static const String _clipboardMaxItemsKey = 'clipboardMaxItems';
  static const String _clipboardRetentionKey = 'clipboardRetentionDays';
  static const String _clipboardImagesKey = 'clipboardCaptureImages';
  static const String _clipboardSensitiveKey = 'clipboardStoreSensitive';
  static const String _clipboardClearOnQuitKey = 'clipboardClearOnQuit';
  static const String _clipboardExcludedKey = 'clipboardExcludedApps';

  // Menu bar. Read directly by `MenuBarPrefs.swift` at launch: the status items
  // are created in `MenuBarController.init`, before any Flutter engine has run,
  // and a bar that collapses to one icon and then sprouts three more a second
  // later is a bug the user can see. Renaming one here means renaming it there.
  //
  // The network item's switch is deliberately absent from this block — it is
  // `_networkMenuBarKey` below, because `NetworkPrefs` on both sides already
  // reads that string and a rename across the boundary fails silently.
  static const String _menuBarLayoutKey = 'menuBarLayout';
  static const String _menuBarVitalsKey = 'menuBarShowVitals';
  static const String _menuBarAiKey = 'menuBarShowAiUsage';
  static const String _menuBarClipboardKey = 'menuBarShowClipboard';
  static const String _aiMenuBarStyleKey = 'aiMenuBarStyle';
  static const String _aiWindowStyleKey = 'aiWindowStyle';
  static const String _aiReadoutScopeKey = 'aiMenuBarScope';

  // Network. Read directly by `NetworkStore.swift` at launch, so the menu bar
  // readout is already in the right style — or already absent — before any
  // Flutter engine has run. Renaming one here means renaming it there.
  static const String _networkMenuBarKey = 'networkMenuBarEnabled';
  static const String _networkStyleKey = 'networkMenuBarStyle';
  static const String _networkBitsKey = 'networkUseBits';

  // AI usage. Dart-only, like the update keys below — nothing native reads a
  // session log, so none of the cross-language key contract applies here.
  static const String _aiClaudeKey = 'aiUsageIncludeClaude';
  static const String _aiCodexKey = 'aiUsageIncludeCodex';
  static const String _aiRootsKey = 'aiUsageRoots';

  // Protection. Dart-only.
  static const String _protectionIgnoredKey = 'protectionIgnored';
  static const String _purgeRootsKey = 'purgeRoots';
  static const String _protectedPathsKey = 'protectedPaths';
  static const String _aiClaudeLimitsKey = 'aiUsageClaudeLimits';

  // Optimize. Dart-only.
  static const String _optimizeSkippedKey = 'optimizeSkipped';

  // NTFS drives. Dart-only: the native side mounts what it is told to and
  // keeps no preferences of its own.
  static const String _ntfsAutoMountKey = 'ntfsAutoMount';
  static const String _ntfsOpenAfterMountKey = 'ntfsOpenAfterMount';
  static const String _ntfsNotifyKey = 'ntfsNotify';
  static const String _ntfsWindowsNamesKey = 'ntfsWindowsNames';
  static const String _ntfsIgnoredKey = 'ntfsIgnoredDrives';

  // Updates. Dart-only, unlike the clipboard and network keys above: no Swift
  // file reads these, because nothing about updating has to be decided before
  // a Flutter engine exists.
  static const String _updateChecksKey = 'updateChecksEnabled';
  static const String _updateLastCheckKey = 'lastUpdateCheckAt';
  static const String _updateSkippedKey = 'skippedUpdateVersion';

  /// Bumping this shows onboarding again — for when a release adds a
  /// permission or a capability the existing copy does not cover.
  ///
  /// 2: the clipboard recorder. It keeps a record of what the user does, and
  /// existing users have never been asked about it — an opt-in buried in
  /// Settings would be an opt-in nobody made.
  static const int onboardingVersion = 2;

  /// Loads from disk, falling back to defaults if anything is missing or
  /// unreadable. Never throws — a corrupt settings file should not stop the app
  /// from opening.
  static Future<AppSettings> load() async {
    final file = await _settingsFile();
    Map<String, dynamic> values = {};

    if (file != null && file.existsSync()) {
      try {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map<String, dynamic>) values = decoded;
      } catch (e) {
        AppLog.settings.failed(
          'read the settings file',
          e,
          fields: {'path': file.path},
        );
      }
    }

    final settings = AppSettings._(file, values);
    settings._adoptMenuBarLayout();
    return settings;
  }

  /// Decides once, on the first launch that knows about menu bar layouts, which
  /// layout an existing install should land in.
  ///
  /// Anyone who had explicitly turned the network readout on gets the separate
  /// layout with it still on — reproducing exactly the bar they already have.
  /// Collapsing that to a single icon because the default changed underneath
  /// them would read as the update having broken something.
  ///
  /// The answer is written down rather than re-derived, because it stops being
  /// true the moment they switch the readout on from Settings → Network: a
  /// migration that only checked the readout would then move them to a layout
  /// they never chose, one launch later.
  void _adoptMenuBarLayout() {
    if (_values.containsKey(_menuBarLayoutKey)) return;
    final inherited =
        (_values[_networkMenuBarKey] as bool? ?? false)
            ? MenuBarLayout.separate
            : MenuBarLayout.consolidated;
    _values[_menuBarLayoutKey] = inherited.name;
    _persist();
  }

  static Future<File?> _settingsFile() async {
    final home = Platform.environment['HOME'];
    if (home == null) return null;

    final dir = Directory(
      p.join(
        home,
        'Library',
        'Application Support',
        Brand.supportDirectoryName,
      ),
    );
    try {
      if (!dir.existsSync()) await dir.create(recursive: true);
    } on FileSystemException catch (e) {
      AppLog.settings.failed(
        'create the settings directory',
        e,
        fields: {'path': dir.path},
      );
      return null;
    }
    return File(p.join(dir.path, 'settings.json'));
  }

  /// Dark unless the user has chosen otherwise.
  ///
  /// Dark rather than [ThemeMode.system], which is the more usual default and
  /// is still one tap away in Settings → Appearance. Tidy is a utility that
  /// spends its time showing gauges, tree views and size bars over an ambient
  /// backdrop, and the design system's dark palette is the one those were
  /// drawn against — the light theme is a faithful port of it rather than the
  /// original. Defaulting to the appearance the app looks best in beats
  /// defaulting to the appearance the user's Mail client looks best in.
  ///
  /// Note this reads on every rebuild rather than being resolved once, so
  /// there is no stored `system` to migrate: an install that has never opened
  /// Settings has no `themeMode` key at all, and picks up this default the
  /// next time it launches.
  ThemeMode get themeMode => switch (_values[_themeKey] as String?) {
    'light' => ThemeMode.light,
    'system' => ThemeMode.system,
    _ => ThemeMode.dark,
  };

  set themeMode(ThemeMode mode) {
    _values[_themeKey] = mode.name;
    _persist();
  }

  /// Strips the scan animations. Shipped from day one rather than retrofitted:
  /// motion is spread across every module, and adding the switch later means
  /// touching all of them.
  bool get reduceMotion => _values[_reduceMotionKey] as bool? ?? false;

  set reduceMotion(bool value) {
    _values[_reduceMotionKey] = value;
    _persist();
  }

  /// False on first run, and again after [onboardingVersion] is bumped.
  bool get hasCompletedOnboarding =>
      (_values[_onboardingKey] as int? ?? 0) >= onboardingVersion;

  void completeOnboarding() {
    _values[_onboardingKey] = onboardingVersion;
    _persist();
  }

  /// Used by the "show me the intro again" affordance in Settings.
  void resetOnboarding() {
    _values.remove(_onboardingKey);
    _persist();
  }

  /// Whether macOS has already put the "access data from other apps" dialog in
  /// front of this user.
  ///
  /// TCC will not tell us whether it has asked — only what the answer was, and
  /// only by asking. So the app remembers, and the permissions screens use it
  /// to decide between a silent status probe and an explicit "Ask macOS"
  /// button. Getting this wrong means the dialog appears unbidden, which is the
  /// exact problem the flag exists to prevent.
  bool get hasRequestedAppDataAccess =>
      _values[_appDataAskedKey] as bool? ?? false;

  void markAppDataAccessRequested() {
    if (hasRequestedAppDataAccess) return;
    _values[_appDataAskedKey] = true;
    _persist();
  }

  /// Whether Smart Care has already shown its coverage note.
  ///
  /// The note says which checks are built and which are not, which matters
  /// enormously the first time and is clutter every time after. It appears on
  /// the first visit and never again — the checkbox on it is there so someone
  /// who wants it gone before they have finished reading can say so outright.
  bool get hasSeenSmartCareCoverage =>
      _values[_coverageNoteKey] as bool? ?? false;

  void markSmartCareCoverageSeen() {
    if (hasSeenSmartCareCoverage) return;
    _values[_coverageNoteKey] = true;
    _persist();
  }

  /// The same, for My Clutter. A separate key rather than one shared flag:
  /// dismissing Smart Care's note says nothing about whether the user has read
  /// what a different sweep does and does not look at.
  bool get hasSeenClutterCoverage =>
      _values[_clutterCoverageKey] as bool? ?? false;

  void markClutterCoverageSeen() {
    if (hasSeenClutterCoverage) return;
    _values[_clutterCoverageKey] = true;
    _persist();
  }

  // ─── Clipboard ─────────────────────────────────────────────────────────

  /// Off until the user turns it on, and deliberately so.
  ///
  /// Recording the clipboard means writing everything copied — including the
  /// passwords the redaction heuristics miss — to an unencrypted file. That is
  /// a reasonable thing to ask for and an unreasonable thing to assume, so the
  /// Clipboard page opens on a plain statement of what it stores and a button
  /// to start.
  bool get clipboardEnabled => _values[_clipboardEnabledKey] as bool? ?? false;

  set clipboardEnabled(bool value) {
    _values[_clipboardEnabledKey] = value;
    _persist();
  }

  /// How many unpinned entries to keep. Pinned ones do not count against it.
  int get clipboardMaxItems => _values[_clipboardMaxItemsKey] as int? ?? 200;

  set clipboardMaxItems(int value) {
    _values[_clipboardMaxItemsKey] = value;
    _persist();
  }

  ClipboardRetention get clipboardRetention =>
      ClipboardRetention.fromDays(_values[_clipboardRetentionKey] as int? ?? 7);

  set clipboardRetention(ClipboardRetention value) {
    _values[_clipboardRetentionKey] = value.days;
    _persist();
  }

  bool get clipboardCaptureImages =>
      _values[_clipboardImagesKey] as bool? ?? true;

  set clipboardCaptureImages(bool value) {
    _values[_clipboardImagesKey] = value;
    _persist();
  }

  /// Whether anything that looks like a secret is kept at all. Off means such
  /// items are dropped at capture and never reach the disk; on means they are
  /// stored but blurred in the list.
  bool get clipboardStoreSensitive =>
      _values[_clipboardSensitiveKey] as bool? ?? false;

  set clipboardStoreSensitive(bool value) {
    _values[_clipboardSensitiveKey] = value;
    _persist();
  }

  bool get clipboardClearOnQuit =>
      _values[_clipboardClearOnQuitKey] as bool? ?? false;

  set clipboardClearOnQuit(bool value) {
    _values[_clipboardClearOnQuitKey] = value;
    _persist();
  }

  /// Apps whose copies are never recorded. The native side adds its own list of
  /// known password managers to whatever is here.
  List<String> get clipboardExcludedApps =>
      (_values[_clipboardExcludedKey] as List?)?.cast<String>() ?? const [];

  set clipboardExcludedApps(List<String> value) {
    _values[_clipboardExcludedKey] = value;
    _persist();
  }

  // ─── Network ───────────────────────────────────────────────────────────

  /// Whether the live readout appears in the menu bar.
  ///
  /// This is the *readout*, not the recording: sampling runs from launch either
  /// way, so turning this off costs no history — the Network page and the
  /// popover still show everything.
  ///
  /// Off by default, and the reason is arithmetic rather than taste. The two
  /// glyph icons ask macOS for about 76 points of menu bar; the readout is text
  /// and asks for 70 to 160 more depending on style and units. A menu bar has
  /// only what is left after the frontmost app's menus, and on a notched Mac
  /// only what is left to the *right* of the notch — when the app asks for more
  /// than that, macOS does not shrink it or drop the widest item. It hands out
  /// slots underneath the notch, where nothing is drawn, and the user loses the
  /// icons they already had along with the one they just enabled.
  ///
  /// So the app defaults to the two icons it needs and lets the user spend the
  /// remaining width deliberately, in Settings → Network.
  bool get networkMenuBarEnabled =>
      _values[_networkMenuBarKey] as bool? ?? false;

  set networkMenuBarEnabled(bool value) {
    _values[_networkMenuBarKey] = value;
    _persist();
  }

  NetworkMenuBarStyle get networkMenuBarStyle =>
      NetworkMenuBarStyle.fromName(_values[_networkStyleKey] as String?);

  set networkMenuBarStyle(NetworkMenuBarStyle value) {
    _values[_networkStyleKey] = value.name;
    _persist();
  }

  /// Rates only. Cumulative totals stay in bytes whichever way this is set —
  /// nobody measures a month's usage in gigabits, and an ISP's cap is quoted in
  /// gigabytes.
  NetworkUnits get networkUnits =>
      (_values[_networkBitsKey] as bool? ?? false)
          ? NetworkUnits.bits
          : NetworkUnits.bytes;

  set networkUnits(NetworkUnits value) {
    _values[_networkBitsKey] = value.isBits;
    _persist();
  }

  // ─── Menu bar ──────────────────────────────────────────────────────────

  /// How many status items Tidy puts on the bar.
  ///
  /// One by default. The trade is width and it is not cosmetic: a menu bar has
  /// only what is left after the frontmost app's menus, and on a notched Mac
  /// only what is left to the *right* of the notch. Past that macOS does not
  /// shrink anything or drop the widest item — it hands out slots underneath
  /// the notch, where nothing is drawn, and icons the user already had vanish.
  MenuBarLayout get menuBarLayout =>
      MenuBarLayout.fromName(_values[_menuBarLayoutKey] as String?);

  set menuBarLayout(MenuBarLayout value) {
    _values[_menuBarLayoutKey] = value.name;
    _persist();
  }

  /// Whether a surface gets an icon of its own in [MenuBarLayout.separate].
  ///
  /// Ignored in the consolidated layout, where there is one item by definition
  /// — Settings greys the switches there rather than letting them look live.
  bool showInMenuBar(MenuBarSurface surface) => switch (surface) {
    MenuBarSurface.dashboard => _values[_menuBarVitalsKey] as bool? ?? true,
    MenuBarSurface.aiUsage => _values[_menuBarAiKey] as bool? ?? false,
    MenuBarSurface.clipboard => _values[_menuBarClipboardKey] as bool? ?? true,
    // The network readout's own key, shared with `NetworkPrefs` on both sides.
    MenuBarSurface.network => networkMenuBarEnabled,
  };

  void setShowInMenuBar(MenuBarSurface surface, bool value) {
    switch (surface) {
      case MenuBarSurface.dashboard:
        _values[_menuBarVitalsKey] = value;
      case MenuBarSurface.aiUsage:
        _values[_menuBarAiKey] = value;
      case MenuBarSurface.clipboard:
        _values[_menuBarClipboardKey] = value;
      case MenuBarSurface.network:
        // Straight to the shared key rather than through the setter below, so
        // this makes one write and one notification rather than two.
        _values[_networkMenuBarKey] = value;
    }
    _persist();
  }

  AiMenuBarStyle get aiMenuBarStyle =>
      AiMenuBarStyle.fromName(_values[_aiMenuBarStyleKey] as String?);

  set aiMenuBarStyle(AiMenuBarStyle value) {
    _values[_aiMenuBarStyleKey] = value.name;
    _persist();
  }

  /// Whose usage the bar's AI readout is about. The panel behind it draws every
  /// provider it found either way.
  AiReadoutScope get aiReadoutScope =>
      AiReadoutScope.fromName(_values[_aiReadoutScopeKey] as String?);

  set aiReadoutScope(AiReadoutScope value) {
    _values[_aiReadoutScopeKey] = value.name;
    _persist();
  }

  /// How the popover draws each AI limit window.
  ///
  /// Not gated on the AI icon being on the bar, unlike [aiMenuBarStyle]: the
  /// usage rows are also a tab of the consolidated panel, so the choice still
  /// has something on the other end of it when there is no AI icon at all.
  AiWindowStyle get aiWindowStyle =>
      AiWindowStyle.fromName(_values[_aiWindowStyleKey] as String?);

  set aiWindowStyle(AiWindowStyle value) {
    _values[_aiWindowStyleKey] = value.name;
    _persist();
  }

  /// Findings the user has settled and does not want raised again.
  ///
  /// Exists because of Homebrew: a developer's Mac carries several unsigned
  /// launch agents that are unsigned because they were built locally, and a
  /// checker that mentions them every visit is one that stops being read.
  List<String> get protectionIgnored =>
      (_values[_protectionIgnoredKey] as List?)?.cast<String>() ?? const [];

  set protectionIgnored(List<String> value) {
    _values[_protectionIgnoredKey] = value;
    _persist();
  }

  /// Paths no scan may offer for removal (see `ProtectedPaths`). Each is a
  /// path with `~` for home, and may use `*` and `**`.
  List<String> get protectedPaths =>
      (_values[_protectedPathsKey] as List?)?.cast<String>() ?? const [];

  set protectedPaths(List<String> value) {
    _values[_protectedPathsKey] = value;
    _persist();
  }

  /// The folders Purge looks for projects in. Empty means its defaults
  /// (`~/Documents/code`, `~/Developer`, `~/Projects` and the like).
  List<String> get purgeRoots =>
      (_values[_purgeRootsKey] as List?)?.cast<String>() ?? const [];

  set purgeRoots(List<String> value) {
    _values[_purgeRootsKey] = value;
    _persist();
  }

  // ─── Optimize ──────────────────────────────────────────────────────────

  /// Maintenance tasks "Run all" leaves alone — Mole's `optimize --whitelist`.
  /// Each can still be run on its own from its card.
  List<String> get optimizeSkipped =>
      (_values[_optimizeSkippedKey] as List?)?.cast<String>() ?? const [];

  set optimizeSkipped(List<String> value) {
    _values[_optimizeSkippedKey] = value;
    _persist();
  }

  // ─── NTFS drives ───────────────────────────────────────────────────────

  /// Remount an NTFS drive read-write as soon as it is plugged in. Off by
  /// default: it asks for the administrator password each time.
  bool get ntfsAutoMount => _values[_ntfsAutoMountKey] as bool? ?? false;

  set ntfsAutoMount(bool value) {
    _values[_ntfsAutoMountKey] = value;
    _persist();
  }

  /// Open a drive in Finder once it is mounted read-write.
  bool get ntfsOpenAfterMount =>
      _values[_ntfsOpenAfterMountKey] as bool? ?? false;

  set ntfsOpenAfterMount(bool value) {
    _values[_ntfsOpenAfterMountKey] = value;
    _persist();
  }

  /// Post a macOS notification when a mount, unmount or eject finishes.
  bool get ntfsNotify => _values[_ntfsNotifyKey] as bool? ?? true;

  set ntfsNotify(bool value) {
    _values[_ntfsNotifyKey] = value;
    _persist();
  }

  /// Refuse file names Windows cannot open (`ntfs-3g -o windows_names`).
  bool get ntfsWindowsNames => _values[_ntfsWindowsNamesKey] as bool? ?? true;

  set ntfsWindowsNames(bool value) {
    _values[_ntfsWindowsNamesKey] = value;
    _persist();
  }

  /// Volume UUIDs auto-mount leaves alone. They are still listed and can be
  /// mounted by hand.
  List<String> get ntfsIgnoredDrives =>
      (_values[_ntfsIgnoredKey] as List?)?.cast<String>() ?? const [];

  set ntfsIgnoredDrives(List<String> value) {
    _values[_ntfsIgnoredKey] = value;
    _persist();
  }

  // ─── AI usage ──────────────────────────────────────────────────────────

  /// Whether the AI Usage page reads `~/.claude/projects`.
  ///
  /// On by default. Unlike the clipboard recorder, nothing is being *captured*
  /// here — these logs are written by Claude Code whether Tidy exists or not,
  /// and reading them starts and ends on this Mac.
  bool get aiUsageIncludeClaude => _values[_aiClaudeKey] as bool? ?? true;

  set aiUsageIncludeClaude(bool value) {
    _values[_aiClaudeKey] = value;
    _persist();
  }

  /// Whether the AI Usage page reads `~/.codex/sessions`.
  bool get aiUsageIncludeCodex => _values[_aiCodexKey] as bool? ?? true;

  set aiUsageIncludeCodex(bool value) {
    _values[_aiCodexKey] = value;
    _persist();
  }

  /// Whether to ask Anthropic how much of the Claude plan is left.
  ///
  /// Off by default, and the only setting on this page that is. Everything else
  /// AI Usage does starts and ends on this Mac; this one sends the account's
  /// own OAuth token to the service that issued it, because the session and
  /// weekly allowances are not written down anywhere locally — the logs record
  /// what was spent, never what the budget was. That is a different promise
  /// from the one the rest of the page makes, so it is asked for rather than
  /// assumed.
  bool get aiUsageClaudeLimits => _values[_aiClaudeLimitsKey] as bool? ?? false;

  set aiUsageClaudeLimits(bool value) {
    _values[_aiClaudeLimitsKey] = value;
    _persist();
  }

  /// Provider name → config root, for anyone whose CLI does not live in the
  /// usual place. Absent entries fall back to `AiProvider.defaultRoot`.
  Map<String, String> get aiUsageRoots {
    final raw = _values[_aiRootsKey];
    if (raw is! Map) return const {};
    return {
      for (final entry in raw.entries)
        if (entry.value is String) '${entry.key}': entry.value as String,
    };
  }

  set aiUsageRoots(Map<String, String> value) {
    _values[_aiRootsKey] = value;
    _persist();
  }

  // ─── Updates ───────────────────────────────────────────────────────────

  /// Whether Tidy asks GitHub about new versions on its own.
  ///
  /// On by default, which is the one place this app opts a user into network
  /// traffic. The justification is that it is the same traffic they would
  /// generate by visiting the releases page, it carries nothing about them,
  /// and an uninstaller that silently rots is worse for them than a request
  /// they can turn off in one switch. Settings → Updates says exactly this.
  bool get updateChecksEnabled => _values[_updateChecksKey] as bool? ?? true;

  set updateChecksEnabled(bool value) {
    _values[_updateChecksKey] = value;
    _persist();
  }

  /// When the last completed check finished, so a launch-time check does not
  /// fire again on every window open.
  DateTime? get lastUpdateCheckAt {
    final raw = _values[_updateLastCheckKey] as int?;
    return raw == null ? null : DateTime.fromMillisecondsSinceEpoch(raw);
  }

  set lastUpdateCheckAt(DateTime? value) {
    if (value == null) {
      _values.remove(_updateLastCheckKey);
    } else {
      _values[_updateLastCheckKey] = value.millisecondsSinceEpoch;
    }
    _persist();
  }

  /// A release tag the user has said they do not want.
  ///
  /// Stored as the tag exactly as GitHub published it, so the comparison is an
  /// equality on the same string rather than a second version parse that could
  /// disagree with the first. Skipping one version does not stop the next.
  String? get skippedUpdateVersion => _values[_updateSkippedKey] as String?;

  set skippedUpdateVersion(String? value) {
    if (value == null) {
      _values.remove(_updateSkippedKey);
    } else {
      _values[_updateSkippedKey] = value;
    }
    _persist();
  }

  void _persist() {
    notifyListeners();
    final file = _file;
    if (file == null) return;
    file.writeAsString(jsonEncode(_values)).catchError((Object e) {
      AppLog.settings.failed(
        'write the settings file',
        e,
        fields: {'path': file.path},
      );
      return file;
    });
  }
}
