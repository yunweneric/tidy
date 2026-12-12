import 'package:tidy/core/design/app_icons.dart';
import 'package:tidy/core/design/tokens/app_color_tokens.dart';
import 'package:flutter/material.dart';

/// Where a sidebar entry sits.
///
/// The split that matters is [soon] against the rest: everything in the other
/// three groups opens onto something that works, and everything in [soon]
/// opens onto a [ComingSoonPage]. Keeping that visible in the rail means a
/// user finds out what is built by reading the sidebar rather than by clicking
/// six things that turn out to be a roadmap.
enum NavGroup {
  /// The modules that do the work.
  primary,

  /// Supporting views. Built, but somewhere you go to look rather than to act.
  secondary,

  /// Not built yet. Every member routes to a [ComingSoonPage], and the rail
  /// heads the group with a SOON badge so that is clear before the click.
  soon,

  /// Pinned to the bottom, always reachable.
  footer,
}

/// Every top-level view in the app.
///
/// Previously the sidebar navigated by `AppFilter`, which meant the nav model
/// and the applications table's filter were the same enum — fine with one
/// screen, impossible with ten.
enum AppDestination {
  /// First on purpose, and the only value ever inserted rather than appended.
  ///
  /// The warnings below about branch indices being positional are about not
  /// *accidentally* reordering the sidebar. Here the reorder is the point: this
  /// is the screen the app opens on and the first row in the rail. It is safe
  /// because nothing persists a branch index — `branchIndex` is derived from
  /// this list, `AppSettings` stores no route, and the menu-bar popover deep
  /// links by `path` string.
  dashboard(
    path: '/dashboard',
    label: 'Dashboard',
    icon: AppIcons.dashboard,
    group: NavGroup.primary,
    blurb: 'How your Mac is doing, and what Tidy has done about it.',
  ),
  smartCare(
    path: '/smart-care',
    label: 'Smart Care',
    icon: AppIcons.smartCare,
    group: NavGroup.primary,
    blurb: 'One pass over everything, then a single review.',
    tone: ModuleTone.smartCare,
  ),
  // There is no separate Cleanup destination: Smart Care runs the junk sweep
  // and the rest in one pass, so a second page would have been a narrower view
  // of the same scan — and, because each page owned its own bloc, a second
  // sweep of ~/Library to produce a second, smaller answer to "how much can I
  // get back".
  /// Moved out of [NavGroup.soon] when it stopped opening onto a roadmap.
  ///
  /// The blurb changed with it. The old one promised a check "for known
  /// adware", and nothing on this Mac holds a list of that — what the module
  /// actually does is report signatures and provenance, so that is what it now
  /// says it does.
  protection(
    path: '/protection',
    label: 'Protection',
    icon: AppIcons.protection,
    group: NavGroup.primary,
    blurb:
        'What starts itself, what your browser extensions can reach, and where '
        'your apps came from.',
    tone: ModuleTone.protection,
  ),
  performance(
    path: '/performance',
    label: 'Performance',
    icon: AppIcons.performance,
    group: NavGroup.primary,
    blurb: 'What starts with your Mac, and what is using it right now.',
    tone: ModuleTone.performance,
  ),
  applications(
    path: '/applications',
    label: 'Applications',
    icon: AppIcons.applications,
    group: NavGroup.primary,
    blurb: 'Uninstall apps completely, and clean up after old ones.',
    tone: ModuleTone.applications,
  ),
  clutter(
    path: '/clutter',
    label: 'My Clutter',
    icon: AppIcons.clutter,
    group: NavGroup.primary,
    blurb: 'Find duplicates, near-identical photos and forgotten files.',
    tone: ModuleTone.clutter,
  ),

  /// Moved out of [NavGroup.soon] when it stopped opening onto a roadmap.
  ///
  /// With the working modules rather than under MORE, unlike Network and AI
  /// Usage: those are somewhere you go to watch something, and this is
  /// somewhere you go to find something and then do something about it.
  spaceLens(
    path: '/space-lens',
    label: 'Space Lens',
    icon: AppIcons.spaceLens,
    group: NavGroup.primary,
    blurb: 'See what is actually filling your disk.',
    tone: ModuleTone.spaceLens,
  ),

  /// Moved out of [NavGroup.soon] when it stopped opening onto a roadmap.
  ///
  /// With the working modules: each row opens a scanner you can run.
  allTools(
    path: '/all-tools',
    label: 'All Tools',
    icon: AppIcons.allTools,
    group: NavGroup.primary,
    blurb: 'Every scanner on its own, without the modules.',
  ),

  /// Moved out of [NavGroup.soon] when it stopped opening onto a roadmap.
  ///
  /// Under MORE rather than with the working modules, for the reason Network
  /// and AI Usage are: it is somewhere you go to look at what happened, not
  /// somewhere you go to make something happen.
  activity(
    path: '/activity',
    label: 'Activity',
    icon: AppIcons.activity,
    group: NavGroup.secondary,
    blurb: 'Every cleanup Tidy has run, and every file it removed.',
  ),

  /// Under SOON rather than pinned to the footer beside Settings, which is
  /// where it used to sit. The footer is for what is always one click away,
  /// and a row that opens onto a roadmap is not that.
  assistant(
    path: '/assistant',
    label: 'Assistant',
    icon: AppIcons.assistant,
    group: NavGroup.soon,
    blurb: 'How your Mac is doing, and what would help most.',
  ),
  settings(
    path: '/settings',
    label: 'Settings',
    icon: AppIcons.settings,
    group: NavGroup.footer,
    blurb: 'Appearance, scanning and permissions.',
  ),

  /// Appended rather than slotted in next to Space Lens: branches are declared
  /// in enum order, so inserting in the middle renumbers every branch after it.
  /// The sidebar groups by [NavGroup] regardless, so this still lists under
  /// MORE with the other supporting views.
  recycleBin(
    path: '/recycle-bin',
    label: 'Recycle Bin',
    icon: AppIcons.recycleBin,
    group: NavGroup.secondary,
    blurb: 'See what is in the Trash, put things back, or clear it for good.',
  ),

  /// Appended for the same reason [recycleBin] was, and listed under the
  /// working modules because it is one — it is somewhere you go to get
  /// something back, not a supporting view.
  clipboard(
    path: '/clipboard',
    label: 'Clipboard',
    icon: AppIcons.clipboard,
    group: NavGroup.primary,
    blurb: 'Everything you have copied, and a way back to any of it.',
  ),

  /// Appended, like the two above it, because branch indices are positional.
  ///
  /// Listed under MORE rather than with the working modules, and toned anyway:
  /// it is somewhere you go to *watch* rather than to act, and it still earns
  /// a colour — the window says which view you are looking at before the title
  /// has been read.
  network(
    path: '/network',
    label: 'Network',
    icon: AppIcons.network,
    group: NavGroup.secondary,
    blurb: 'What your Mac is sending and receiving, now and over time.',
    tone: ModuleTone.network,
  ),

  /// Appended, like everything since Recycle Bin, because branch indices are
  /// positional. Under MORE with Network: somewhere you go to watch something
  /// rather than to change something.
  aiUsage(
    path: '/ai-usage',
    label: 'AI Usage',
    icon: AppIcons.aiUsage,
    group: NavGroup.secondary,
    blurb:
        'What your AI coding tools have got through, and what it would cost.',
    tone: ModuleTone.aiUsage,
  ),

  /// Appended, like everything since Recycle Bin, because branch indices are
  /// positional. With the working modules: Mole's `purge`, as a page.
  purge(
    path: '/purge',
    label: 'Purge',
    icon: AppIcons.developerJunk,
    group: NavGroup.primary,
    blurb: 'Clear build output from projects you are not working on.',
    tone: ModuleTone.cleanup,
  ),

  /// Appended for the same reason as [purge].
  installers(
    path: '/installers',
    label: 'Installers',
    icon: AppIcons.downloads,
    group: NavGroup.primary,
    blurb: 'Remove disk images and packages once their app is installed.',
    tone: ModuleTone.clutter,
  ),

  /// Appended for the same reason as [purge]. Mole's `optimize`: the macOS
  /// upkeep tasks that used to be a tab of Performance.
  optimize(
    path: '/optimize',
    label: 'Optimize',
    icon: AppIcons.maintenance,
    group: NavGroup.primary,
    blurb: 'Run the macOS upkeep that keeps caches and indexes healthy.',
    tone: ModuleTone.performance,
  ),

  /// Appended for the same reason as [purge]. Mole's `slim`. Apple Silicon
  /// only — the entry points leave it out of [enabled] on an Intel Mac.
  slim(
    path: '/slim',
    label: 'Slim',
    icon: AppIcons.slim,
    group: NavGroup.primary,
    blurb: 'Remove the Intel code your apps carry but this Mac never runs.',
    tone: ModuleTone.applications,
  ),

  /// Appended for the same reason as [purge]. NTFSTool's feature set: Windows
  /// drives mounted read-write through ntfs-3g.
  ntfs(
    path: '/ntfs',
    label: 'NTFS Drives',
    icon: AppIcons.ntfs,
    group: NavGroup.primary,
    blurb: 'Read and write Windows-formatted drives.',
    tone: ModuleTone.spaceLens,
  );

  const AppDestination({
    required this.path,
    required this.label,
    required this.icon,
    required this.group,
    required this.blurb,
    this.tone = ModuleTone.brand,
  });

  /// The route this destination lives at. Each one is a branch of the shell
  /// route, so its state survives navigating elsewhere and back.
  final String path;

  final String label;
  final IconData icon;
  final NavGroup group;

  /// The one-line subtitle shown under the page title. Non-technical on
  /// purpose — the modules are for people who do not know what a plist is.
  final String blurb;

  /// The colour of light this destination gives the window. Defaults to the
  /// brand violet, which is what the supporting views (Recycle Bin, Settings)
  /// and the unbuilt ones keep — a hue per module means something only while
  /// there are six of them, not eleven.
  final ModuleTone tone;

  /// The destinations this Mac gets, in branch order: all of them, less any
  /// the hardware cannot use (Slim off Apple Silicon), set by `main.dart`
  /// before the router is built. Everything below reads this rather than [values], so the router,
  /// the sidebar and the branch indices agree on the same list.
  static List<AppDestination> enabled = values;

  bool get isEnabled => enabled.contains(this);

  static List<AppDestination> of(NavGroup group) =>
      enabled.where((d) => d.group == group).toList();

  /// Branch index in the shell route. Branches are declared in enum order, so
  /// this is the index — but going through a named getter means the router and
  /// the sidebar cannot disagree about it.
  int get branchIndex => enabled.indexOf(this);

  static AppDestination fromBranchIndex(int index) =>
      enabled[index.clamp(0, enabled.length - 1)];

  /// Where the app opens.
  static const AppDestination initial = AppDestination.dashboard;
}
