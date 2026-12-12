import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tidy/core/design/design.dart';
import 'package:tidy/core/di/service_locator.dart';
import 'package:tidy/core/feedback/feedback.dart';
import 'package:tidy/core/settings/app_settings.dart';
import 'package:tidy/core/utils/byte_format.dart';
import 'package:tidy/core/widgets/widgets.dart';
import 'package:tidy/features/ntfs/domain/ntfs_volume.dart';
import 'package:tidy/features/ntfs/logic/ntfs_bloc.dart';
import 'package:tidy/features/ntfs/logic/ntfs_event.dart';

/// One NTFS partition: what it is, how it is mounted, and what can be done.
class NtfsVolumeCard extends StatelessWidget {
  const NtfsVolumeCard({
    super.key,
    required this.volume,
    required this.ready,
    required this.canRepair,
    this.busyLabel,
  });

  final NtfsVolume volume;

  /// macFUSE and ntfs-3g are both installed.
  final bool ready;
  final bool canRepair;

  /// Set while an action is running on this drive.
  final String? busyLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final state = volume.state;
    final tone = _tone(context, state);
    final busy = busyLabel != null;

    return TidyCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      accent: state == NtfsMountState.readWrite ? colors.safe : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tone.withValues(alpha: 0.13),
                  borderRadius: AppRadii.mdAll,
                ),
                child: Icon(
                  volume.internal ? AppIcons.storage : AppIcons.ntfs,
                  size: 20,
                  color: tone,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            volume.name,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.titleS,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        StatusChip(
                          key: ValueKey('ntfs-state-${volume.device}'),
                          label: state.label,
                          color: tone,
                          icon:
                              state == NtfsMountState.readWrite
                                  ? AppIcons.writable
                                  : state.isMounted
                                  ? AppIcons.locked
                                  : null,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      [
                        formatBytes(volume.size),
                        volume.busLabel,
                        volume.device,
                        if (volume.deviceDescription.isNotEmpty)
                          volume.deviceDescription,
                      ].join('  ·  '),
                      style: context.text.caption.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              _Menu(volume: volume, canRepair: canRepair, enabled: !busy),
            ],
          ),
          if (state.isMounted && volume.used != null) ...[
            const SizedBox(height: AppSpacing.md),
            SizeBar(
              fraction: volume.size == 0 ? 0 : volume.used! / volume.size,
              color: tone,
              height: 6,
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Text(
                  '${formatBytes(volume.used!)} used',
                  style: context.text.caption,
                ),
                const Spacer(),
                Text(
                  '${formatBytes(volume.free!)} free',
                  style: context.text.caption,
                ),
              ],
            ),
          ],
          if (volume.mountPoint != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              volume.mountPoint!,
              style: context.text.mono.copyWith(color: colors.textMuted),
            ),
          ],
          if (state.isHibernated) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              'Windows did not shut this drive down completely — it is '
              'hibernated, or Fast Startup is on. Writing to it now could '
              'corrupt it. Shut Windows down fully (hold Shift while choosing '
              'Shut Down) and plug it back in, or remove the hibernation data '
              'here.',
              style: context.text.bodyS.copyWith(color: colors.review),
            ),
          ] else if (state == NtfsMountState.appleReadOnly && ready) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              'Mounted by macOS, which only reads NTFS.',
              style: context.text.bodyS.copyWith(color: colors.textSecondary),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          busy
              ? Row(
                children: [
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(busyLabel!, style: context.text.bodyM),
                ],
              )
              : Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: _actions(context),
              ),
        ],
      ),
    );
  }

  List<Widget> _actions(BuildContext context) {
    final bloc = context.read<NtfsBloc>();
    final state = volume.state;
    final id = volume.device;

    return [
      if (state.isHibernated) ...[
        if (!state.isMounted)
          OutlineActionButton(
            key: ValueKey('ntfs-mount-ro-$id'),
            label: 'Mount read-only',
            icon: AppIcons.mount,
            onPressed:
                () => bloc.add(NtfsMountRequested(volume, readOnly: true)),
          ),
        if (ready)
          OutlineActionButton(
            key: ValueKey('ntfs-hiberfile-$id'),
            label: 'Remove hibernation and mount…',
            icon: AppIcons.writable,
            onPressed: () => _confirmRemoveHibernation(context),
          ),
      ] else if (state.canMountReadWrite)
        GradientButton(
          key: ValueKey('ntfs-mount-rw-$id'),
          label: 'Mount read-write',
          icon: AppIcons.writable,
          size: GradientButtonSize.compact,
          onPressed: ready ? () => bloc.add(NtfsMountRequested(volume)) : null,
        ),
      if (state.isMounted) ...[
        OutlineActionButton(
          key: ValueKey('ntfs-reveal-$id'),
          label: 'Show in Finder',
          icon: AppIcons.revealInFinder,
          onPressed: () => bloc.add(NtfsRevealRequested(volume)),
        ),
        OutlineActionButton(
          key: ValueKey('ntfs-unmount-$id'),
          label: 'Unmount',
          icon: AppIcons.unmount,
          onPressed: () => bloc.add(NtfsUnmountRequested(volume)),
        ),
      ],
      if (volume.canEject)
        OutlineActionButton(
          key: ValueKey('ntfs-eject-$id'),
          label: 'Eject',
          icon: AppIcons.eject,
          onPressed: () => bloc.add(NtfsEjectRequested(volume)),
        ),
    ];
  }

  Future<void> _confirmRemoveHibernation(BuildContext context) async {
    final bloc = context.read<NtfsBloc>();
    final confirmed = await TidyAlert.confirm(
      context,
      title: 'Remove Windows’ hibernation data?',
      message:
          'Windows saved an open session on this drive to resume later. '
          'Removing it lets the drive be written to, but anything unsaved in '
          'that Windows session is lost, and Windows will start fresh.',
      confirmLabel: 'Remove and mount',
      destructive: true,
      tone: FeedbackTone.danger,
    );
    if (confirmed) bloc.add(NtfsRemoveHibernationRequested(volume));
  }

  static Color _tone(BuildContext context, NtfsMountState state) {
    final colors = context.colors;
    return switch (state) {
      NtfsMountState.readWrite => colors.safe,
      NtfsMountState.hibernated ||
      NtfsMountState.hibernatedUnmounted => colors.review,
      NtfsMountState.appleReadOnly || NtfsMountState.readOnly => colors.info,
      NtfsMountState.unmounted => colors.textMuted,
    };
  }
}

enum _MenuAction { info, readOnly, repair, ignore }

class _Menu extends StatelessWidget {
  const _Menu({
    required this.volume,
    required this.canRepair,
    required this.enabled,
  });

  final NtfsVolume volume;
  final bool canRepair;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final settings = locator<AppSettings>();
    final ignored = settings.ntfsIgnoredDrives.contains(volume.key);

    return PopupMenuButton<_MenuAction>(
      key: ValueKey('ntfs-menu-${volume.device}'),
      enabled: enabled,
      tooltip: 'More',
      icon: const Icon(AppIcons.menu, size: 18),
      onSelected: (action) => _onSelected(context, action, ignored),
      itemBuilder:
          (_) => [
            const PopupMenuItem(
              value: _MenuAction.info,
              child: Text('Drive info'),
            ),
            if (!volume.state.isMounted && !volume.state.isHibernated)
              const PopupMenuItem(
                value: _MenuAction.readOnly,
                child: Text('Mount read-only'),
              ),
            if (canRepair)
              const PopupMenuItem(
                value: _MenuAction.repair,
                child: Text('Repair…'),
              ),
            PopupMenuItem(
              value: _MenuAction.ignore,
              child: Text(
                ignored
                    ? 'Auto-mount this drive'
                    : 'Never auto-mount this drive',
              ),
            ),
          ],
    );
  }

  Future<void> _onSelected(
    BuildContext context,
    _MenuAction action,
    bool ignored,
  ) async {
    final bloc = context.read<NtfsBloc>();
    switch (action) {
      case _MenuAction.info:
        await _showInfo(context);
      case _MenuAction.readOnly:
        bloc.add(NtfsMountRequested(volume, readOnly: true));
      case _MenuAction.repair:
        final confirmed = await TidyAlert.confirm(
          context,
          title: 'Repair ${volume.name}?',
          message:
              'Tidy unmounts the drive and runs ntfsfix, which fixes common '
              'inconsistencies, clears the “dirty” flag and resets the journal '
              'so Windows checks the drive on its next start. It is first aid, '
              'not a replacement for chkdsk. The drive is left unmounted.',
          confirmLabel: 'Repair',
        );
        if (confirmed) bloc.add(NtfsRepairRequested(volume));
      case _MenuAction.ignore:
        final settings = locator<AppSettings>();
        final next = {...settings.ntfsIgnoredDrives};
        ignored ? next.remove(volume.key) : next.add(volume.key);
        settings.ntfsIgnoredDrives = next.toList();
        bloc.add(const NtfsRefreshed());
    }
  }

  Future<void> _showInfo(BuildContext context) {
    String orDash(String? v) => v == null || v.isEmpty ? '—' : v;
    return TidyAlert.notify(
      context,
      title: volume.name,
      icon: AppIcons.ntfs,
      details: [
        AlertDetail(title: 'State', detail: volume.state.label),
        AlertDetail(title: 'Capacity', detail: formatBytes(volume.size)),
        if (volume.free != null)
          AlertDetail(
            title: 'Used / free',
            detail:
                '${formatBytes(volume.used!)} / ${formatBytes(volume.free!)}',
          ),
        AlertDetail(title: 'Mount point', detail: orDash(volume.mountPoint)),
        AlertDetail(title: 'Mounted as', detail: orDash(volume.mountType)),
        AlertDetail(
          title: 'Device',
          detail: '/dev/${volume.device} on /dev/${volume.wholeDisk}',
        ),
        AlertDetail(title: 'Connection', detail: volume.busLabel),
        AlertDetail(
          title: 'Hardware',
          detail: orDash(volume.deviceDescription),
        ),
        AlertDetail(title: 'Partition type', detail: orDash(volume.content)),
        AlertDetail(title: 'Volume UUID', detail: orDash(volume.uuid)),
        AlertDetail(
          title: 'Removable',
          detail: volume.internal ? 'No (internal)' : 'Yes',
        ),
      ],
    );
  }
}
