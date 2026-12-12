import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tidy/core/design/design.dart';
import 'package:tidy/core/di/service_locator.dart';
import 'package:tidy/core/settings/app_settings.dart';
import 'package:tidy/features/ntfs/logic/ntfs_bloc.dart';
import 'package:tidy/features/ntfs/logic/ntfs_event.dart';
import 'package:tidy/features/ntfs/logic/ntfs_state.dart';
import 'package:tidy/features/settings/presentation/widgets/settings_controls.dart';

/// How NTFS drives are mounted, and what happens when one is plugged in.
class DrivesSection extends StatelessWidget {
  const DrivesSection({super.key, required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder:
          (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SettingsGroup(
                title: 'When a drive is plugged in',
                children: [
                  SettingsSwitchRow(
                    key: const ValueKey('ntfs-setting-automount'),
                    title: 'Mount NTFS drives read-write automatically',
                    detail:
                        'As soon as one appears, Tidy remounts it so it can '
                        'be written to. macOS asks for your password each '
                        'time. Drives Windows left hibernated stay read-only.',
                    value: settings.ntfsAutoMount,
                    onChanged: (v) => settings.ntfsAutoMount = v,
                  ),
                  SettingsSwitchRow(
                    key: const ValueKey('ntfs-setting-open'),
                    title: 'Open in Finder after mounting',
                    detail: 'Shows the drive’s window once it is writable.',
                    value: settings.ntfsOpenAfterMount,
                    onChanged: (v) => settings.ntfsOpenAfterMount = v,
                  ),
                  SettingsSwitchRow(
                    key: const ValueKey('ntfs-setting-notify'),
                    title: 'Notify when done',
                    detail:
                        'A macOS notification when a drive is mounted, '
                        'unmounted or ejected — useful with the window closed.',
                    value: settings.ntfsNotify,
                    onChanged: (v) => settings.ntfsNotify = v,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              SettingsGroup(
                title: 'Writing',
                children: [
                  SettingsSwitchRow(
                    key: const ValueKey('ntfs-setting-windows-names'),
                    title: 'Refuse names Windows cannot open',
                    detail:
                        'Blocks file names with characters such as : * ? " < '
                        '> | or a trailing space or dot, which macOS allows '
                        'but Windows cannot read back. Applies from the next '
                        'mount.',
                    value: settings.ntfsWindowsNames,
                    onChanged: (v) => settings.ntfsWindowsNames = v,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              SettingsGroup(
                title: 'Never auto-mount',
                children: [
                  const SettingsLabel(
                    title: 'Drives left alone',
                    detail:
                        'These are never mounted automatically; you can '
                        'still mount them from NTFS Drives. Add one from its '
                        'card’s menu.',
                  ),
                  _IgnoredDrives(settings: settings),
                ],
              ),
            ],
          ),
    );
  }
}

class _IgnoredDrives extends StatelessWidget {
  const _IgnoredDrives({required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final bloc = locator<NtfsBloc>();
    return BlocBuilder<NtfsBloc, NtfsState>(
      bloc: bloc,
      builder: (context, state) {
        final names = {for (final v in state.volumes) v.key: v.name};
        final ignored = settings.ntfsIgnoredDrives;
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (ignored.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                  child: Text(
                    'None — every drive is auto-mounted when that is on.',
                    style: context.text.bodyS.copyWith(color: colors.textMuted),
                  ),
                ),
              for (final key in ignored)
                Row(
                  key: ValueKey('ntfs-ignored-$key'),
                  children: [
                    Icon(AppIcons.ntfs, size: 15, color: colors.textSecondary),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: names[key] ?? 'Not connected',
                              style: context.text.bodyM,
                            ),
                            TextSpan(
                              text: '   $key',
                              style: context.text.mono.copyWith(
                                color: colors.textMuted,
                              ),
                            ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Allow auto-mount again',
                      iconSize: 16,
                      icon: const Icon(AppIcons.close),
                      onPressed: () {
                        settings.ntfsIgnoredDrives = [
                          for (final k in ignored)
                            if (k != key) k,
                        ];
                        bloc.add(const NtfsRefreshed());
                      },
                    ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}
