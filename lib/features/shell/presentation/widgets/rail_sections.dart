import 'package:tidy/features/shell/domain/app_destination.dart';

/// One headed run of rows in the sidebar.
class RailSection {
  const RailSection(this.title, this.members);

  /// Null for the untitled block at the top of the rail.
  final String? title;

  final List<AppDestination> members;
}

/// The sidebar's reading order, grouped by what the user is trying to do.
///
/// Presentation only: [AppDestination]'s declaration order is the router's
/// branch order and must not move, but nothing says the rail has to list
/// destinations in that order. Fifteen rows in one run is a list to read; five
/// short headed groups is a list to glance at.
///
/// A destination this table doesn't name — a new one, say — still shows up:
/// [railSections] files it under Tools, so adding a module never silently
/// drops it from the sidebar.
const List<RailSection> _layout = [
  RailSection(null, [AppDestination.dashboard, AppDestination.smartCare]),
  RailSection('Clean up', [
    AppDestination.clutter,
    AppDestination.spaceLens,
    AppDestination.purge,
    AppDestination.installers,
    AppDestination.recycleBin,
  ]),
  RailSection('System', [
    AppDestination.performance,
    AppDestination.optimize,
    AppDestination.protection,
  ]),
  RailSection('Apps', [AppDestination.applications, AppDestination.slim]),
  RailSection('Tools', [
    AppDestination.clipboard,
    AppDestination.network,
    AppDestination.aiUsage,
    AppDestination.activity,
  ]),
];

/// The rail's sections for this Mac: [_layout] filtered to enabled
/// destinations, plus any enabled destination it misses, and the unbuilt ones
/// last. The footer group (Settings) is pinned separately and never listed.
List<RailSection> railSections() {
  final enabled = AppDestination.enabled;
  final placed = {for (final s in _layout) ...s.members};

  final stray = [
    for (final d in enabled)
      if (!placed.contains(d) &&
          d.group != NavGroup.footer &&
          d.group != NavGroup.soon)
        d,
  ];

  final sections = <RailSection>[
    for (final s in _layout)
      RailSection(s.title, [
        for (final d in s.members)
          if (enabled.contains(d) && d.group != NavGroup.soon) d,
        if (s.title == 'Tools') ...stray,
      ]),
    RailSection('On the way', AppDestination.of(NavGroup.soon)),
  ];

  return [
    for (final s in sections)
      if (s.members.isNotEmpty) s,
  ];
}
