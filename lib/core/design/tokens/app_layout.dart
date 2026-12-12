import 'package:flutter/widgets.dart';

/// How much room the window has, in three steps.
///
/// The window opens at 1040×680 and can be dragged anywhere from 900×600 up.
/// One fixed set of gutters and rail widths can't suit both ends of that range:
/// sized for a big window, the small one is mostly padding; sized for the
/// small one, a big window looks sparse. So the chrome reads its measurements
/// from here instead of from [AppSpacing] constants.
enum WindowClass {
  /// Under 1180pt wide: the default window and anything smaller.
  compact,

  /// 1180–1439pt.
  regular,

  /// 1440pt and up.
  wide,
}

/// Size-dependent layout measurements for the main window.
///
/// Read with `context.layout`. It is derived from [MediaQuery.sizeOf], so
/// anything that reads it rebuilds when the window is resized and at no other
/// time.
@immutable
class AppLayout {
  const AppLayout._(this.windowClass, {required this.short});

  factory AppLayout.of(Size size) {
    final windowClass = switch (size.width) {
      < 1180 => WindowClass.compact,
      < 1440 => WindowClass.regular,
      _ => WindowClass.wide,
    };
    return AppLayout._(windowClass, short: size.height < 720);
  }

  final WindowClass windowClass;

  /// Under 720pt tall. The rail has the most rows stacked vertically, so this
  /// is mostly the rail's concern.
  final bool short;

  bool get isCompact => windowClass == WindowClass.compact;

  /// Left and right page gutter.
  double get gutter => switch (windowClass) {
    WindowClass.compact => 20,
    WindowClass.regular => 24,
    WindowClass.wide => 32,
  };

  /// Space between the title strip and a page header's title.
  double get headerTop => isCompact ? 8 : 14;

  /// Space under a page header, before its content.
  double get headerBottom => isCompact ? 14 : 18;

  /// The left rail's width.
  double get sidebarWidth => switch (windowClass) {
    WindowClass.compact => 196,
    WindowClass.regular => 208,
    WindowClass.wide => 220,
  };

  /// Height of one rail row.
  double get navRowHeight => short ? 26 : 28;

  /// Padding inside a hero card (the dashboard score, a scan hero).
  double get heroPadding => isCompact ? 16 : 18;

  /// Diameter of a hero gauge ring.
  double get heroGauge => isCompact ? 104 : 120;

  /// Diameter of the ring on a scan screen.
  double get scanRing => isCompact || short ? 148 : 176;
}
