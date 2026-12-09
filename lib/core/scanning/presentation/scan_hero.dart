import 'package:flutter/material.dart';
import 'package:tidy/core/design/design.dart';
import 'package:tidy/core/utils/byte_format.dart';
import 'package:tidy/core/widgets/ambient_background.dart';
import 'package:tidy/core/widgets/animated_bytes.dart';
import 'package:tidy/core/widgets/brand_mark.dart';
import 'package:tidy/core/widgets/gauge_ring.dart';
import 'package:tidy/core/widgets/gradient_button.dart';

/// The centrepiece of every module: ring, running total, one clear action.
///
/// Idle and scanning share a layout so starting a scan animates rather than
/// swapping screens — the ring is already there, it just starts moving.
class ScanHero extends StatelessWidget {
  const ScanHero({
    super.key,
    required this.headline,
    required this.actionLabel,
    required this.onAction,
    this.icon,
    this.message,
    this.bytes,
    this.fraction,
    this.statusLine,
    this.scanning = false,
    this.secondaryAction,
  });

  final String headline;

  /// One reassuring, non-technical line.
  final String? message;

  final IconData? icon;

  /// Shown inside the ring once there is something to report.
  final int? bytes;

  /// 0–1, or null for an indeterminate sweep.
  final double? fraction;

  /// The path currently being examined. Truncated from the left, because the
  /// informative end of a long path is the tail.
  final String? statusLine;

  final bool scanning;

  final String actionLabel;
  final VoidCallback? onAction;
  final Widget? secondaryAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // The hero is the module's centrepiece, so it takes the module's colour
    // rather than the brand's — a violet ring on a green page belongs to a
    // different app.
    final lift = ModuleTint.of(context)?.lift ?? colors.accent;
    // A short window can't fit the full-size ring and still show the button
    // without scrolling, so everything vertical steps down a size.
    final layout = context.layout;
    final short = layout.short || layout.isCompact;
    // At rest the ring is an emblem, not a readout, so it steps down a size
    // and leaves the headline and the button to lead.
    final ring =
        scanning || bytes != null ? layout.scanRing : layout.scanRing * 0.72;
    final gap = short ? AppSpacing.lg : AppSpacing.xl;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(height: gap),
            // The ring sits in its own pool of light. Without it the gauge
            // floats on the canvas as a thin outline, which reads as a loading
            // spinner rather than as the centrepiece of the screen.
            Stack(
              alignment: Alignment.center,
              children: [
                IgnorePointer(
                  child: Container(
                    width: ring * 1.43,
                    height: ring * 1.43,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          lift.withValues(alpha: 0.12),
                          lift.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
                GaugeRing(
                  progress: scanning ? fraction : (bytes == null ? 1 : null),
                  size: ring,
                  child: Center(
                    child:
                        bytes != null
                            ? AnimatedBytes(
                              bytes: bytes!,
                              valueStyle: context.text.displayL,
                            )
                            : icon == null
                            ? BrandMark(
                              size: short ? 38 : 44,
                              tile: false,
                              color: colors.accent,
                            )
                            : Icon(
                              icon,
                              size: short ? 38 : 44,
                              color: colors.accent,
                            ),
                  ),
                ),
              ],
            ),
            SizedBox(height: gap),
            Text(
              headline,
              textAlign: TextAlign.center,
              style: context.text.titleM,
            ),
            if (message != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: context.text.bodyM,
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            GradientButton(
              label: actionLabel,
              onPressed: onAction,
              size: GradientButtonSize.large,
            ),
            if (secondaryAction != null) ...[
              const SizedBox(height: AppSpacing.sm),
              secondaryAction!,
            ],
            const SizedBox(height: AppSpacing.lg),
            SizedBox(
              height: 18,
              child:
                  statusLine == null
                      ? null
                      : Text(
                        statusLine!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        textDirection: TextDirection.rtl,
                        style: context.text.mono,
                      ),
            ),
            SizedBox(height: gap),
          ],
        ),
      ),
    );
  }

  /// Convenience for the "nothing to do" state.
  static Widget allClear(
    BuildContext context, {
    required String headline,
    required String message,
    required VoidCallback onRescan,
  }) {
    return ScanHero(
      headline: headline,
      message: message,
      icon: AppIcons.check,
      actionLabel: 'Scan again',
      onAction: onRescan,
    );
  }
}

/// A path shortened for a status line, keeping the tail — the informative end
/// of a long path is the last component, not the first.
String shortenPath(String path, {String? home, int limit = 52}) {
  final collapsed = collapseHome(path, home);
  if (collapsed.length <= limit) return collapsed;
  return '…${collapsed.substring(collapsed.length - limit)}';
}
