import 'package:flutter/foundation.dart';
import 'package:tidy/core/scanning/domain/scan_module.dart';

/// Every single-purpose scanner the app has built, in one list.
///
/// The composites (Smart Care, My Clutter) are left out on purpose: they are
/// what the modules *are*, and All Tools is the view without them. A scanner
/// is added here when it is registered, so the All Tools page cannot list
/// something that does not run, or miss something that does.
@immutable
class ScanToolbox {
  const ScanToolbox(this.tools);

  final List<ScanModule> tools;
}
