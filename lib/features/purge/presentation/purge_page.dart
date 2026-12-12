import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tidy/core/di/service_locator.dart';
import 'package:tidy/core/platform/full_disk_access_service.dart';
import 'package:tidy/core/scanning/logic/scan_bloc.dart';
import 'package:tidy/core/scanning/presentation/scan_view.dart';
import 'package:tidy/core/store/tidy_store.dart';
import 'package:tidy/features/purge/data/purge_scan_module.dart';

/// Purge: build output inside your own projects.
///
/// Its own `ScanBloc`, like My Clutter, so it never overwrites the shell's.
class PurgePage extends StatelessWidget {
  const PurgePage({super.key});

  @override
  Widget build(BuildContext context) {
    final fullDiskAccess = locator<FullDiskAccessService>();
    return BlocProvider(
      create:
          (_) => ScanBloc(
            locator<PurgeScanModule>(),
            hasFullDiskAccess: fullDiskAccess.granted ?? true,
            store: locator<TidyStore>(),
          ),
      child: ScanView(
        title: 'Purge',
        subtitle: 'Build output from projects you are not working on.',
        idleHeadline: 'Clear what your projects can rebuild',
        idleMessage:
            'node_modules, target, build, .dart_tool, Pods and the rest, found '
            'in your code folders and grouped by project. Anything changed this '
            'week is left unticked, and folders git tracks are never listed.',
        actionLabel: 'Scan projects',
        onGrantAccess: fullDiskAccess.openSettings,
      ),
    );
  }
}
