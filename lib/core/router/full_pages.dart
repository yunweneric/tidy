import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:tidy/features/activity/presentation/activity_page.dart';
import 'package:tidy/features/ai_usage/presentation/ai_usage_page.dart';
import 'package:tidy/features/apps/presentation/screens/applications_page.dart';
import 'package:tidy/features/clipboard/presentation/clipboard_page.dart';
import 'package:tidy/features/clutter/presentation/clutter_page.dart';
import 'package:tidy/features/dashboard/presentation/dashboard_page.dart';
import 'package:tidy/features/installers/presentation/installers_page.dart';
import 'package:tidy/features/ntfs/presentation/ntfs_page.dart';
import 'package:tidy/features/network/presentation/network_page.dart';
import 'package:tidy/features/performance/presentation/optimize_page.dart';
import 'package:tidy/features/performance/presentation/performance_page.dart';
import 'package:tidy/features/protection/presentation/protection_page.dart';
import 'package:tidy/features/purge/presentation/purge_page.dart';
import 'package:tidy/features/recycle_bin/presentation/recycle_bin_page.dart';
import 'package:tidy/features/settings/presentation/settings_page.dart';
import 'package:tidy/features/shell/presentation/widgets/coming_soon_page.dart';
import 'package:tidy/features/smart_care/presentation/smart_care_page.dart';
import 'package:tidy/features/space_lens/presentation/space_lens_page.dart';
import 'package:tidy/features/settings/domain/settings_section.dart';
import 'package:tidy/features/shell/domain/app_destination.dart';
import 'package:tidy/features/slim/presentation/slim_page.dart';

/// Every page Tidy has.
///
/// [state] is threaded through for the one destination that takes a parameter:
/// Settings can be opened straight onto a section with `?section=updates`, so
/// the rail's update chip can land the user where the button is instead of on
/// the General tab.
Widget fullPageFor(
  AppDestination destination,
  GoRouterState state,
) => switch (destination) {
  AppDestination.dashboard => const DashboardPage(),
  AppDestination.aiUsage => const AiUsagePage(),
  AppDestination.applications => const ApplicationsPage(),
  AppDestination.settings => SettingsPage(
    initialSection: SettingsSection.fromName(
      state.uri.queryParameters['section'],
    ),
  ),
  AppDestination.smartCare => const SmartCarePage(),
  AppDestination.protection => const ProtectionPage(),
  AppDestination.performance => const PerformancePage(),
  AppDestination.recycleBin => const RecycleBinPage(),
  AppDestination.clipboard => const ClipboardPage(),
  AppDestination.network => const NetworkPage(),
  AppDestination.clutter => const ClutterPage(),
  AppDestination.spaceLens => const SpaceLensPage(),
  AppDestination.allTools => const ComingSoonPage(
    destination: AppDestination.allTools,
    planned: [
      'Every scanner listed on its own, for when the modules get in the way',
    ],
  ),
  AppDestination.activity => const ActivityPage(),
  AppDestination.purge => const PurgePage(),
  AppDestination.installers => const InstallersPage(),
  AppDestination.optimize => const OptimizePage(),
  AppDestination.ntfs => const NtfsPage(),
  AppDestination.slim => const SlimPage(),
  AppDestination.assistant => const ComingSoonPage(
    destination: AppDestination.assistant,
    planned: [
      'A single health reading from free space, battery, updates and findings',
      'Specific suggestions rather than a score with no next step',
    ],
  ),
};
