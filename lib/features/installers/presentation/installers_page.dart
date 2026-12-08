import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tidy/core/di/service_locator.dart';
import 'package:tidy/core/platform/full_disk_access_service.dart';
import 'package:tidy/core/scanning/logic/scan_bloc.dart';
import 'package:tidy/core/scanning/presentation/scan_view.dart';
import 'package:tidy/core/store/tidy_store.dart';
import 'package:tidy/features/installers/data/installer_scan_module.dart';

/// Installers: disk images and packages left behind after the install.
class InstallersPage extends StatelessWidget {
  const InstallersPage({super.key});

  @override
  Widget build(BuildContext context) {
    final fullDiskAccess = locator<FullDiskAccessService>();
    return BlocProvider(
      create:
          (_) => ScanBloc(
            locator<InstallerScanModule>(),
            hasFullDiskAccess: fullDiskAccess.granted ?? true,
            store: locator<TidyStore>(),
          ),
      child: ScanView(
        title: 'Installers',
        subtitle: 'Disk images and packages you no longer need.',
        idleHeadline: 'Clear out old installers',
        idleMessage:
            'DMG, PKG, ISO and XIP files, and zips holding an app, from '
            'Downloads, Desktop, Homebrew, Mail and Telegram. Anything newer '
            'than a month is left unticked.',
        actionLabel: 'Find installers',
        onGrantAccess: fullDiskAccess.openSettings,
      ),
    );
  }
}
