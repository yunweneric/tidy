import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:marionette_flutter/marionette_flutter.dart';
import 'package:tidy/core/config/flavor.dart';
import 'package:tidy/core/di/service_locator.dart';
import 'package:tidy/core/logging/logging.dart';
import 'package:tidy/app/tidy_app.dart';
import 'package:tidy/core/router/full_pages.dart';
import 'package:tidy/features/shell/domain/app_destination.dart';
import 'package:tidy/features/slim/data/slim_bridge.dart';
import 'package:tidy/core/settings/app_settings.dart';
import 'package:tidy/features/menubar/presentation/menu_bar_panel.dart';

Future<void> main() async {
  if (kDebugMode) {
    MarionetteBinding.ensureInitialized();
  } else {
    WidgetsFlutterBinding.ensureInitialized();
  }
  // First, so that a failure while wiring up the engine below is logged rather
  // than lost: `TidyStore.open` and `AppSettings.load` both survive their own
  // failures quietly, and the warning they log is the only sign it happened.
  setUpLogging();
  // A `--flavor` nobody recognises falls back to prod, which would point a
  // debug build at the real Application Support folder. Caught here, in the
  // only build where it is still cheap to fix.
  assert(isKnownFlavor, 'Unknown --flavor "$rawFlavor"; expected dev or prod.');
  AppLog.app.info(
    'starting',
    fields: {
      'engine': 'main',
      'flavor': currentFlavor.name,
      'level': Logger.level.name,
    },
  );

  // Slim only means something on Apple Silicon.
  if (!SlimBridge.supported) {
    AppDestination.enabled = [
      for (final d in AppDestination.values)
        if (d != AppDestination.slim) d,
    ];
  }

  await setUpLocator(includeUi: true);
  runApp(TidyApp(settings: locator<AppSettings>(), pageFor: fullPageFor));
}

/// Entrypoint for the menu bar popover, run in a second Flutter engine by
/// `macos/Runner/MenuBarController.swift`.
///
/// That engine is its own Dart isolate: it cannot see the main window's
/// providers or its router, so it registers its own services and keeps in step
/// through the on-disk scan cache.
@pragma('vm:entry-point')
Future<void> menuBarMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Its own call, not the window's: this is a separate isolate with its own
  // statics, so nothing `main` set up above exists here. The engine name is
  // what keeps the two apps' lines apart in one console.
  setUpLogging(engine: 'popover');
  AppLog.menuBar.info(
    'starting',
    fields: {
      'engine': 'popover',
      'flavor': currentFlavor.name,
      'level': Logger.level.name,
    },
  );

  await setUpLocator(includeUi: false);
  runApp(const MenuBarPanelApp());
}
