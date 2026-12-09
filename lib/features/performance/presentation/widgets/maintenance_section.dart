import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tidy/core/design/design.dart';
import 'package:tidy/core/di/service_locator.dart';
import 'package:tidy/core/settings/app_settings.dart';
import 'package:tidy/core/widgets/widgets.dart';
import 'package:tidy/features/performance/data/models/maintenance_task.dart';
import 'package:tidy/features/performance/logic/performance_bloc.dart';
import 'package:tidy/features/performance/logic/performance_event.dart';
import 'package:tidy/features/performance/logic/performance_state.dart';

/// Routine macOS upkeep — Mole's `optimize`.
///
/// Each task runs on its own from its card, or all together with "Run all".
/// A task can be skipped by "Run all" (Mole's `optimize --whitelist`); the
/// skip list lives in [AppSettings.optimizeSkipped]. Tasks that need root ask
/// for the administrator password through macOS's own dialog — once for the
/// whole run.
class MaintenanceSection extends StatelessWidget {
  const MaintenanceSection({super.key, required this.state});

  final PerformanceState state;

  @override
  Widget build(BuildContext context) {
    final settings = locator<AppSettings>();
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final skipped = settings.optimizeSkipped.toSet();
        final queue = [
          for (final task in state.tasks)
            if (task.runnable && !skipped.contains(task.id)) task,
        ];
        final admin = state.tasks.where((t) => t.requiresAdmin).length;
        final anyBusy = state.busyIds.isNotEmpty;

        return ListView(
          padding: EdgeInsets.zero,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    'One-off jobs that fix a specific problem. None of them '
                    'touch your files — they rebuild caches and indexes macOS '
                    'maintains for itself.',
                    style: context.text.bodyM,
                  ),
                ),
                const SizedBox(width: AppSpacing.lg),
                GradientButton(
                  key: const ValueKey('optimize-run-all'),
                  label:
                      queue.isEmpty ? 'Run all' : 'Run all (${queue.length})',
                  icon: AppIcons.maintenance,
                  onPressed:
                      queue.isEmpty || anyBusy
                          ? null
                          : () => context.read<PerformanceBloc>().add(
                            RunAllMaintenance(queue),
                          ),
                ),
              ],
            ),
            if (admin > 0) ...[
              const SizedBox(height: AppSpacing.md),
              _AdminNote(count: admin),
            ],
            const SizedBox(height: AppSpacing.lg),
            if (state.tasks.isEmpty)
              const EmptyState(
                icon: AppIcons.maintenance,
                title: 'No maintenance tasks available',
                message:
                    'Tidy could not find any of the tools macOS normally ships '
                    'these with.',
              )
            else
              for (final task in state.tasks) ...[
                _TaskCard(
                  task: task,
                  busy: state.isBusy(task.id),
                  skipped: skipped.contains(task.id),
                  onSkipChanged: (skip) {
                    final next = {...skipped};
                    skip ? next.add(task.id) : next.remove(task.id);
                    settings.optimizeSkipped = next.toList()..sort();
                  },
                ),
                const SizedBox(height: AppSpacing.md),
              ],
            const SizedBox(height: AppSpacing.md),
          ],
        );
      },
    );
  }
}

class _AdminNote extends StatelessWidget {
  const _AdminNote({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return TidyCard(
      accent: colors.review,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      child: Row(
        children: [
          Icon(AppIcons.locked, size: 17, color: colors.review),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              '$count of these change things only an administrator may. macOS '
              'asks for your password in its own dialog — once per run, and '
              'Tidy never sees or keeps it.',
              style: context.text.bodyM,
            ),
          ),
        ],
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.task,
    required this.busy,
    required this.skipped,
    required this.onSkipChanged,
  });

  final MaintenanceTask task;
  final bool busy;

  /// Left out of "Run all".
  final bool skipped;
  final ValueChanged<bool> onSkipChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final enabled = task.runnable && !busy;
    final tint = enabled ? colors.accent : colors.textMuted;

    return TidyCard(
      key: ValueKey('optimize-task-${task.id}'),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.13),
              borderRadius: AppRadii.mdAll,
            ),
            child: Icon(AppIcons.maintenance, size: 17, color: tint),
          ),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        task.title,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleS,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    if (skipped) ...[
                      StatusChip(
                        label: 'Skipped by Run all',
                        color: colors.textMuted,
                        icon: AppIcons.info,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                    ],
                    if (task.requiresAdmin)
                      StatusChip(
                        label: 'Asks for password',
                        color: colors.review,
                        icon: AppIcons.locked,
                      )
                    else if (!task.available)
                      StatusChip(
                        label: 'Unavailable',
                        color: colors.textMuted,
                        icon: AppIcons.info,
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(task.description, style: context.text.bodyM),
                if (!task.available && task.unavailableReason != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    task.unavailableReason!,
                    style: context.text.caption.copyWith(color: colors.review),
                  ),
                ],
                if (task.available) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      SizedBox(
                        height: 24,
                        child: FittedBox(
                          child: Switch(
                            key: ValueKey('optimize-include-${task.id}'),
                            value: !skipped,
                            onChanged: (include) => onSkipChanged(!include),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        'Include in Run all',
                        style: context.text.caption.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.lg),
          SizedBox(
            width: 110,
            child: Align(
              alignment: Alignment.centerRight,
              child:
                  busy
                      ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Spinner(size: 14),
                          const SizedBox(width: AppSpacing.sm),
                          Text(
                            'Running…',
                            style: context.text.label.copyWith(
                              color: context.colors.accent,
                            ),
                          ),
                        ],
                      )
                      : OutlinedButton(
                        key: ValueKey('optimize-run-${task.id}'),
                        onPressed:
                            enabled
                                ? () => context.read<PerformanceBloc>().add(
                                  RunMaintenanceTask(task),
                                )
                                : null,
                        child: Text(task.actionLabel),
                      ),
            ),
          ),
        ],
      ),
    );
  }
}
