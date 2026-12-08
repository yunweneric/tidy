import 'package:flutter/material.dart';
import 'package:tidy/core/design/design.dart';
import 'package:tidy/core/platform/system_bridge.dart';
import 'package:tidy/core/utils/byte_format.dart';
import 'package:tidy/core/widgets/gradient_button.dart';
import 'package:tidy/core/widgets/size_bar.dart';

/// Disk usage at the foot of the sidebar, with the reclaimable figure alongside.
///
/// The bar turns amber past 85% and red past 95%: at that point free space is
/// the user's actual problem and the UI should say so without being asked.
class StorageSummary extends StatelessWidget {
  const StorageSummary({
    super.key,
    required this.disk,
    this.reclaimableBytes = 0,
    this.onPressed,
  });

  final DiskUsage disk;
  final int reclaimableBytes;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final loading = disk.totalBytes == 0;
    final fraction = disk.usedFraction;

    final barColor = switch (fraction) {
      >= 0.95 => colors.risky,
      >= 0.85 => colors.review,
      _ => colors.accent,
    };

    // Flat, not a card: it is a reading at the foot of the rail, and a boxed
    // panel there weighed as much as the page beside it.
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg + AppSpacing.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(AppIcons.storage, size: 13, color: colors.textMuted),
              const SizedBox(width: AppSpacing.xs + 2),
              Expanded(
                child: Text(
                  loading
                      ? 'Reading disk…'
                      : '${formatBytes(disk.freeBytes)} free',
                  overflow: TextOverflow.ellipsis,
                  style: context.text.caption.copyWith(
                    color: colors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              if (!loading)
                Text(
                  '${(fraction * 100).round()}%',
                  style: context.text.caption.copyWith(
                    color: barColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs + 2),
          SizeBar(fraction: loading ? 0 : fraction, color: barColor, height: 3),
          if (reclaimableBytes > 0) ...[
            const SizedBox(height: AppSpacing.sm),
            GradientButton(
              label: 'Reclaim ${formatBytes(reclaimableBytes)}',
              onPressed: onPressed,
              size: GradientButtonSize.compact,
              expand: true,
            ),
          ],
        ],
      ),
    );
  }
}
