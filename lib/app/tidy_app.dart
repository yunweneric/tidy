import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tidy/core/design/design.dart';
import 'package:tidy/core/di/service_locator.dart';
import 'package:tidy/core/logging/logging.dart';
import 'package:tidy/core/router/app_router.dart';
import 'package:tidy/core/settings/app_settings.dart';
import 'package:tidy/core/store/metric_sampler.dart';
import 'package:tidy/core/store/tidy_store.dart';
import 'package:tidy/features/menubar/platform/popover_bridge.dart';
import 'package:tidy/features/ntfs/logic/ntfs_bloc.dart';
import 'package:tidy/features/ntfs/logic/ntfs_event.dart';
import 'package:tidy/features/performance/data/services/performance_bridge.dart';
import 'package:tidy/features/splash/presentation/splash_gate.dart';

/// The app window. Its pages come from [pageFor] (`fullPageFor` in
/// `core/router/full_pages.dart`), handed in by `main.dart`.
class TidyApp extends StatefulWidget {
  const TidyApp({super.key, required this.settings, required this.pageFor});

  final AppSettings settings;

  /// The page for each destination this build has.
  final PageBuilder pageFor;

  @override
  State<TidyApp> createState() => _TidyAppState();
}

class _TidyAppState extends State<TidyApp> {
  // Built once and held: rebuilding the router on every settings change would
  // throw away the shell's branch state along with it.
  late final _router = buildRouter(
    settings: widget.settings,
    pageFor: widget.pageFor,
  );

  @override
  void initState() {
    super.initState();
    // The menu bar popover cannot reach this router across the isolate
    // boundary, so "Open Clipboard" arrives as a route over the channel.
    PopoverRoutes.listen(_router.go);

    // Vitals are read through a closure rather than imported by the sampler:
    // `PerformanceBridge` belongs to a feature, and `docs/feature.md` §2 does
    // not let `core/` reach into one. This is the composition root, so it is
    // the one place allowed to know about both halves.
    locator<MetricSampler>().start(readVitals: PerformanceBridge.systemVitals);

    // NTFS drives are watched from launch, not from when the page opens:
    // auto-mount must work with the window closed.
    locator<NtfsBloc>().add(const NtfsStarted());
  }

  @override
  void dispose() {
    AppLog.app.debug('shutting down');
    locator<MetricSampler>().stop();
    // Closing the boxes is the flush, and `dispose` cannot await. Nothing is
    // lost worth waiting for: Hive has already written every sample, and the
    // OS tears the process down either way.
    unawaited(locator<TidyStore>().close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.settings,
      builder: (context, _) {
        return MaterialApp.router(
          title: Brand.displayName,
          debugShowCheckedModeBanner: false,
          themeMode: widget.settings.themeMode,
          theme: TidyTheme.light(
            reduceMotion: widget.settings.reduceMotion,
            dense: true,
          ),
          darkTheme: TidyTheme.dark(
            reduceMotion: widget.settings.reduceMotion,
            dense: true,
          ),
          routerConfig: _router,
          // Over the router rather than inside it: the splash is not a route,
          // and making it one would put it in the back stack.
          builder:
              (context, child) =>
                  SplashGate(child: child ?? const SizedBox.shrink()),
        );
      },
    );
  }
}
