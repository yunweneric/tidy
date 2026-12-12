import 'package:flutter/widgets.dart';
import 'package:tidy/core/design/design.dart';
import 'package:tidy/features/shell/domain/app_destination.dart';

/// The tabs down the left of the Settings page.
///
/// Settings is the one page whose contents are unrelated to each other —
/// appearance, a recorder that writes a file of everything you copy, a system
/// permission, and a paragraph about the app. Stacked in one column they read
/// as a single long list to scroll past; split into named tabs, each one is a
/// question you either have or do not have.
///
/// Declaration order is display order.
enum SettingsSection {
  general(
    label: 'General',
    icon: AppIcons.settings,
    blurb: 'What ${Brand.name} does when your Mac starts, and when it opens.',
  ),
  appearance(
    label: 'Appearance',
    icon: AppIcons.light,
    blurb: 'Light or dark, and how much of the app moves while it works.',
  ),
  menuBar(
    label: 'Menu Bar',
    icon: null,
    blurb:
        'Which of ${Brand.name}’s icons sit in the menu bar, and what they '
        'say.',
  ),
  clipboard(
    label: 'Clipboard',
    icon: AppIcons.clipboard,
    blurb: 'What the clipboard history records, and how long it keeps it.',
  ),
  network(
    label: 'Network',
    icon: AppIcons.network,
    blurb: 'How rates are measured, and what the usage history keeps.',
  ),
  aiUsage(
    label: 'AI Usage',
    icon: AppIcons.aiUsage,
    blurb: 'Which AI coding tools ${Brand.name} reads usage from.',
  ),
  cleaning(
    label: 'Cleaning',
    icon: AppIcons.locked,
    blurb:
        'What no scan may ever remove, where Purge looks for projects, and '
        'what Optimize leaves out.',
  ),
  drives(
    label: 'NTFS Drives',
    icon: AppIcons.ntfs,
    blurb:
        'What happens when a Windows-formatted drive is plugged in, and how '
        'it is mounted.',
  ),
  touchId(
    label: 'Touch ID for sudo',
    icon: AppIcons.fingerprint,
    blurb:
        'Approve sudo in Terminal with your fingerprint instead of a password.',
  ),
  history(
    label: 'Data & History',
    icon: AppIcons.analytics,
    blurb:
        'What ${Brand.name} remembers about what it has done, and how to '
        'export or erase it.',
  ),
  permissions(
    label: 'Permissions',
    icon: AppIcons.locked,
    blurb: 'What macOS lets ${Brand.name} see, and how to widen it.',
  ),
  updates(
    label: 'Updates',
    icon: AppIcons.refresh,
    blurb:
        'The version you are running, and whether ${Brand.name} looks for '
        'newer ones.',
  ),
  about(
    label: 'About',
    icon: AppIcons.info,
    blurb: 'What ${Brand.name} is, and what it does with your data.',
  );

  const SettingsSection({
    required this.label,
    required this.icon,
    required this.blurb,
  });

  final String label;

  /// Null for the tab that wears the app's own mark.
  final IconData? icon;

  /// One line under the section's heading in the detail pane.
  final String blurb;

  static const SettingsSection initial = SettingsSection.general;

  /// The tabs this build shows: a module's own tab goes when the module does.
  bool get available => switch (this) {
    SettingsSection.clipboard => AppDestination.clipboard.isEnabled,
    SettingsSection.network => AppDestination.network.isEnabled,
    SettingsSection.aiUsage => AppDestination.aiUsage.isEnabled,
    SettingsSection.drives => AppDestination.ntfs.isEnabled,
    _ => true,
  };

  /// Resolves the `?section=` query parameter used to deep-link a tab.
  /// Unknown or absent names fall back to [initial] rather than erroring — a
  /// stale link should open Settings, not fail to open anything.
  static SettingsSection fromName(String? name) {
    if (name == null) return initial;
    for (final section in SettingsSection.values) {
      if (section.name == name && section.available) return section;
    }
    return initial;
  }
}
