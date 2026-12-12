import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tidy/core/design/design.dart';
import 'package:tidy/core/di/service_locator.dart';
import 'package:tidy/core/feedback/feedback.dart';
import 'package:tidy/core/services/launch_items_service.dart';
import 'package:tidy/core/widgets/widgets.dart';
import 'package:tidy/features/performance/data/services/maintenance_service.dart';
import 'package:tidy/features/performance/logic/performance_bloc.dart';
import 'package:tidy/features/performance/logic/performance_event.dart';
import 'package:tidy/features/performance/logic/performance_state.dart';
import 'package:tidy/features/performance/presentation/widgets/widgets.dart';
import 'package:tidy/features/shell/domain/app_destination.dart';

/// Optimize: the macOS upkeep tasks, on a page of their own — Mole's
/// `optimize`. Same tasks and the same bloc as before; they just stopped being
/// the fourth tab of a page about startup items.
class OptimizePage extends StatelessWidget {
  const OptimizePage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create:
          (_) => PerformanceBloc(
            launchItems: locator<LaunchItemsService>(),
            maintenance: locator<MaintenanceService>(),
          )..add(const LoadPerformance()),
      child: BlocConsumer<PerformanceBloc, PerformanceState>(
        listenWhen:
            (previous, current) =>
                current.notice != null && previous.notice != current.notice,
        listener: (context, state) {
          final notice = state.notice!;
          if (notice.ok) {
            context.toastSuccess(notice.message);
          } else {
            context.toastError(
              notice.message,
              title: 'That did not go through',
            );
          }
          context.read<PerformanceBloc>().add(const DismissNotice());
        },
        builder:
            (context, state) => ModuleScaffold(
              title: AppDestination.optimize.label,
              subtitle: AppDestination.optimize.blurb,
              scrollable: false,
              busy:
                  state.status == PerformanceStatus.loading ||
                  state.busyIds.isNotEmpty,
              loading:
                  state.status == PerformanceStatus.ready ||
                          state.status == PerformanceStatus.failed
                      ? null
                      : const PageLoading(
                        'Checking upkeep tasks…',
                        message: 'Seeing which of them this Mac can run.',
                      ),
              child:
                  state.status == PerformanceStatus.ready
                      ? MaintenanceSection(state: state)
                      : state.status == PerformanceStatus.failed
                      ? EmptyState(
                        icon: AppIcons.error,
                        accent: context.colors.risky,
                        title: 'That did not work',
                        message: state.error,
                      )
                      : const SizedBox.shrink(),
            ),
      ),
    );
  }
}
