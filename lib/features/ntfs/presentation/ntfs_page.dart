import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tidy/core/design/design.dart';
import 'package:tidy/core/di/service_locator.dart';
import 'package:tidy/core/feedback/feedback.dart';
import 'package:tidy/core/platform/system_bridge.dart';
import 'package:tidy/core/widgets/widgets.dart';
import 'package:tidy/features/ntfs/data/ntfs_bridge.dart';
import 'package:tidy/features/ntfs/logic/ntfs_bloc.dart';
import 'package:tidy/features/ntfs/logic/ntfs_event.dart';
import 'package:tidy/features/ntfs/logic/ntfs_state.dart';
import 'package:tidy/features/ntfs/presentation/widgets/ntfs_setup_card.dart';
import 'package:tidy/features/ntfs/presentation/widgets/ntfs_volume_card.dart';
import 'package:tidy/features/shell/domain/app_destination.dart';

/// NTFS Drives: Windows-formatted drives, readable *and* writable.
///
/// The bloc is the app-wide one (see [NtfsBloc]) so the list is live before
/// the page is opened and auto-mount runs with the window closed.
class NtfsPage extends StatelessWidget {
  const NtfsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: locator<NtfsBloc>(),
      child: BlocConsumer<NtfsBloc, NtfsState>(
        listenWhen:
            (previous, current) =>
                current.notice != null && previous.notice != current.notice,
        listener: _showNotice,
        builder: (context, state) {
          final bloc = context.read<NtfsBloc>();
          return ModuleScaffold(
            title: AppDestination.ntfs.label,
            subtitle: AppDestination.ntfs.blurb,
            scrollable: false,
            busy:
                state.status == NtfsStatus.initial ||
                state.status == NtfsStatus.loading,
            actions: [
              RefreshButton(
                key: const ValueKey('ntfs-refresh'),
                busy:
                    state.status == NtfsStatus.initial ||
                    state.status == NtfsStatus.loading,
                onPressed: () => bloc.add(const NtfsRefreshed()),
              ),
            ],
            loading:
                state.status == NtfsStatus.initial ||
                        state.status == NtfsStatus.loading
                    ? const PageLoading(
                      'Looking for Windows drives…',
                      message: 'Checking every mounted volume for NTFS.',
                    )
                    : null,
            child: switch (state.status) {
              NtfsStatus.initial ||
              NtfsStatus.loading => const SizedBox.shrink(),
              NtfsStatus.failed => EmptyState(
                icon: AppIcons.error,
                accent: context.colors.risky,
                title: 'That did not work',
                message: state.error,
              ),
              NtfsStatus.ready => _Body(state: state),
            },
          );
        },
      ),
    );
  }

  void _showNotice(BuildContext context, NtfsState state) {
    final notice = state.notice!;
    if (notice.cancelled) {
      context.toastInfo(notice.message);
    } else if (notice.ok) {
      context.toastSuccess(notice.message, title: notice.title);
    } else {
      context.toastError(
        // The card on the page spells out the fix; the toast only points.
        notice.fuseBlocked
            ? 'macFUSE is not allowed on this Mac yet — the steps are at the '
                'top of the page.'
            : notice.message,
        title: 'That did not go through',
        action:
            notice.fuseBlocked
                ? const ToastAction(
                  label: 'Open System Settings',
                  onPressed: NtfsBridge.openSystemExtensions,
                )
                : notice.needsDiskAccess
                ? const ToastAction(
                  label: 'Open Full Disk Access',
                  onPressed: SystemBridge.openFullDiskAccessSettings,
                )
                : null,
        // Long enough to read, and to reach the button.
        duration: notice.needsDiskAccess ? const Duration(seconds: 12) : null,
      );
    }
    context.read<NtfsBloc>().add(const NtfsNoticeDismissed());
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.state});

  final NtfsState state;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final writable = state.volumes.where((v) => v.state.name == 'readWrite');

    final children = <Widget>[
      const InfoNote(
        title: 'Write to Windows drives',
        message:
            'macOS reads Windows (NTFS) drives but will not write to them. '
            'Tidy remounts them through ntfs-3g so Finder can copy, rename '
            'and delete as on any other drive. Mounting asks for your '
            'administrator password in macOS’s own dialog.',
      ),
      const SizedBox(height: AppSpacing.lg),
      if (!state.environment.ready) ...[
        NtfsSetupCard(environment: state.environment),
        const SizedBox(height: AppSpacing.lg),
      ],
      if (state.environment.ready && state.fuseBlocked) ...[
        const _FuseBlockedCard(),
        const SizedBox(height: AppSpacing.lg),
      ],
      if (state.volumes.isEmpty)
        // Takes the rest of the page so the empty state sits in its middle
        // rather than just under the note.
        const Expanded(
          child: EmptyState(
            icon: AppIcons.ntfs,
            title: 'No NTFS drives connected',
            message:
                'Plug in a drive formatted for Windows and it appears here '
                'on its own.',
          ),
        )
      else ...[
        Row(
          children: [
            Text(
              '${state.volumes.length} '
              '${state.volumes.length == 1 ? 'drive' : 'drives'}',
              style: context.text.titleS,
            ),
            const SizedBox(width: AppSpacing.sm),
            if (writable.isNotEmpty)
              StatusChip(
                label: '${writable.length} writable',
                color: colors.safe,
                icon: AppIcons.writable,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        for (final volume in state.volumes) ...[
          NtfsVolumeCard(
            key: ValueKey('ntfs-volume-${volume.device}'),
            volume: volume,
            ready: state.environment.ready,
            canRepair: state.environment.ntfsfix != null,
            busyLabel: state.busyLabel(volume.device),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
      ],
    ];

    // Empty: one screen, the empty state centred in what the note leaves.
    // Otherwise the drives scroll. `_FitOrScroll` would do both, but the setup
    // card can be tall, and the min-height trick needs an intrinsic pass the
    // volume cards should not have to pay for.
    if (state.volumes.isEmpty) {
      return LayoutBuilder(
        builder:
            (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                ),
              ),
            ),
      );
    }
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

/// Shown after a read-write mount failed because macFUSE's system extension
/// is not allowed — the one step Tidy cannot take for the user.
class _FuseBlockedCard extends StatelessWidget {
  const _FuseBlockedCard();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    Widget step(String n, String text) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 20,
            child: Text(
              n,
              style: context.text.label.copyWith(color: colors.review),
            ),
          ),
          Expanded(child: Text(text, style: context.text.bodyM)),
        ],
      ),
    );

    return TidyCard(
      key: const ValueKey('ntfs-fuse-blocked'),
      accent: colors.review,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(AppIcons.locked, size: 18, color: colors.review),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Install FUSE-T to write to NTFS',
                  style: context.text.titleS,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'macFUSE’s kernel extension is not allowed on this Mac, so the '
            'drive could not be opened for writing. FUSE-T does the same job '
            'without a kernel extension — nothing to allow in Recovery or '
            'Privacy & Security. Install it, then choose Mount read-write '
            'again:',
            style: context.text.bodyM,
          ),
          const SizedBox(height: AppSpacing.sm),
          Container(
            key: const ValueKey('ntfs-fuse-t-command'),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: colors.surfaceRaised,
              borderRadius: AppRadii.mdAll,
              border: Border.all(color: colors.border),
            ),
            child: SelectableText(
              'brew install --cask fuse-t',
              style: context.text.mono,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Or keep macFUSE and allow its kernel extension. On a Mac with '
            'Apple silicon:',
            style: context.text.bodyM,
          ),
          const SizedBox(height: AppSpacing.sm),
          step(
            '1',
            'Shut down, then hold the power button until “Loading startup '
                'options” appears and choose Options.',
          ),
          step(
            '2',
            'Utilities → Startup Security Utility → Reduced Security, with '
                '“Allow user management of kernel extensions” ticked. Restart.',
          ),
          step(
            '3',
            'System Settings → Privacy & Security → Allow macFUSE, and '
                'restart once more.',
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'On an Intel Mac, step 3 alone is enough.',
            style: context.text.bodyS.copyWith(color: colors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              const OutlineActionButton(
                label: 'Open Privacy & Security',
                icon: AppIcons.openExternal,
                onPressed: NtfsBridge.openSystemExtensions,
              ),
              const OutlineActionButton(
                label: 'macFUSE guide',
                icon: AppIcons.info,
                onPressed: NtfsBridge.openMacFuseGuide,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
