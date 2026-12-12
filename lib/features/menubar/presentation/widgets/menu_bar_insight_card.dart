import 'package:flutter/material.dart';
import 'package:tidy/core/design/design.dart';
import 'package:tidy/core/insights/health_insight.dart';
import 'package:tidy/features/menubar/presentation/widgets/menu_bar_button.dart';
import 'package:tidy/features/menubar/presentation/widgets/menu_bar_group.dart';
import 'package:tidy/features/menubar/presentation/widgets/menu_bar_vitals.dart';

/// The panel's headline: one sentence about the machine, and the one button
/// that does something about it.
class MenuBarInsightCard extends StatelessWidget {
  const MenuBarInsightCard({
    super.key,
    required this.insight,
    this.enabled = true,
    this.onAction,
  });

  final HealthInsight insight;
  final bool enabled;
  final ValueChanged<HealthInsightAction>? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final color = colorForLevel(context, insight.level);
    final action = insight.action;

    return MenuBarGroup(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sm + 2,
        AppSpacing.sm + 2,
        AppSpacing.sm + 2,
        AppSpacing.sm + 2,
      ),
      tint: insight.level == VitalLevel.good ? null : color,
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  color.withValues(alpha: 0.30),
                  color.withValues(alpha: 0.14),
                ],
              ),
            ),
            child: Icon(_iconFor(insight.kind), size: 15, color: color),
          ),
          const SizedBox(width: AppSpacing.md - 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  insight.headline,
                  style: context.text.label.copyWith(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  insight.detail,
                  style: context.text.caption,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (action != null && insight.actionLabel != null) ...[
            const SizedBox(width: AppSpacing.sm),
            MenuBarButton(
              label: insight.actionLabel!,
              tone: MenuBarButtonTone.filled,
              onPressed:
                  enabled && onAction != null ? () => onAction!(action) : null,
            ),
          ],
        ],
      ),
    );
  }

  static IconData _iconFor(HealthInsightKind kind) => switch (kind) {
    HealthInsightKind.diskCritical ||
    HealthInsightKind.diskFilling => AppIcons.storage,
    HealthInsightKind.memoryPressure => AppIcons.memory,
    HealthInsightKind.thermal => AppIcons.risky,
    HealthInsightKind.cpuBusy => AppIcons.cpu,
    HealthInsightKind.reclaimable => AppIcons.cleanup,
    HealthInsightKind.healthy => AppIcons.safe,
  };
}
