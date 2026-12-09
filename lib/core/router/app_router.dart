import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:tidy/core/di/service_locator.dart';
import 'package:tidy/core/platform/app_data_access_service.dart';
import 'package:tidy/core/platform/full_disk_access_service.dart';
import 'package:tidy/core/settings/app_settings.dart';
import 'package:tidy/core/widgets/fade_through.dart';
import 'package:tidy/core/widgets/module_scaffold.dart';
import 'package:tidy/features/onboarding/presentation/onboarding_screen.dart';
import 'package:tidy/features/shell/domain/app_destination.dart';
import 'package:tidy/features/shell/presentation/shell_scaffold.dart';

/// Routes that live outside the shell.
abstract final class Routes {
  static const String onboarding = '/onboarding';
}

/// The app's router.
///
/// Every destination is a *branch* of a [StatefulShellRoute.indexedStack]
/// rather than a plain route. Plain routes would rebuild a module from scratch
/// each time you returned to it, which for this app means discarding an
/// in-flight scan — branches keep each module's navigator and state alive while
/// still giving real, addressable routes.
GoRouter buildRouter({
  required AppSettings settings,
  required PageBuilder pageFor,
}) {
  return GoRouter(
    initialLocation: AppDestination.initial.path,
    // Onboarding completion flips a value in settings; the router has to be
    // told, or the redirect below keeps sending the user back.
    refreshListenable: settings,
    redirect: (context, state) {
      final onboarding = state.matchedLocation == Routes.onboarding;

      if (!settings.hasCompletedOnboarding) {
        return onboarding ? null : Routes.onboarding;
      }
      // Finished, but still sitting on the intro: move along.
      return onboarding ? AppDestination.initial.path : null;
    },
    routes: [
      GoRoute(
        path: Routes.onboarding,
        pageBuilder:
            (context, state) => FadePage(
              key: state.pageKey,
              child: OnboardingScreen(
                settings: settings,
                fullDiskAccess: locator<FullDiskAccessService>(),
                appDataAccess: locator<AppDataAccessService>(),
                // Completing onboarding updates settings, which notifies the
                // router's refreshListenable and the redirect takes it from there.
                onFinished: () => context.go(AppDestination.initial.path),
              ),
            ),
      ),
      StatefulShellRoute.indexedStack(
        builder:
            (context, state, navigationShell) =>
                ShellScaffold(navigationShell: navigationShell),
        // Declared in enum order so `AppDestination.branchIndex` is the branch
        // index. `_branch` asserts that rather than trusting it.
        branches: [
          for (final destination in AppDestination.enabled)
            _branch(destination, pageFor),
        ],
      ),
    ],
  );
}

/// The page for each destination. Passed in by the entry point, so a build
/// that leaves a module out never references its page — and the compiler can
/// drop it.
typedef PageBuilder =
    Widget Function(AppDestination destination, GoRouterState state);

StatefulShellBranch _branch(AppDestination destination, PageBuilder pageFor) {
  return StatefulShellBranch(
    routes: [
      GoRoute(
        path: destination.path,
        pageBuilder:
            (context, state) => FadePage(
              key: state.pageKey,
              name: destination.name,
              child: PageIdentity(
                icon: destination.icon,
                tone: destination.tone,
                child: pageFor(destination, state),
              ),
            ),
      ),
    ],
  );
}
