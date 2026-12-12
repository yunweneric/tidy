import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tidy/core/design/design.dart';
import 'package:tidy/core/feedback/feedback.dart';
import 'package:tidy/core/widgets/widgets.dart';
import 'package:tidy/features/ntfs/data/ntfs_bridge.dart';
import 'package:tidy/features/ntfs/domain/ntfs_volume.dart';
import 'package:tidy/features/ntfs/logic/ntfs_bloc.dart';
import 'package:tidy/features/ntfs/logic/ntfs_event.dart';

/// What to install before writing works, with each command ready to copy.
///
/// Tidy installs nothing itself: everything comes from Homebrew, which keeps
/// it updated. FUSE-T is the recommended FUSE layer — unlike macFUSE's kernel
/// extension it needs nothing approved in Recovery.
class NtfsSetupCard extends StatelessWidget {
  const NtfsSetupCard({super.key, required this.environment});

  final NtfsEnvironment environment;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return TidyCard(
      key: const ValueKey('ntfs-setup'),
      accent: colors.review,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(AppIcons.info, size: 18, color: colors.review),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'A few free components are needed to write to NTFS',
                  style: context.text.titleS,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Until they are installed, drives stay readable but read-only.',
            style: context.text.bodyM,
          ),
          const SizedBox(height: AppSpacing.md),
          if (!environment.homebrew) ...[
            _Step(
              done: false,
              title: 'Homebrew',
              detail: 'The package manager both come from — see brew.sh.',
              command:
                  '/bin/bash -c "\$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"',
            ),
          ],
          _Step(
            done: environment.fuseT,
            title: 'FUSE-T',
            detail:
                environment.fuseT
                    ? 'Installed. Drives mount read-write without a kernel '
                        'extension — nothing to allow in Recovery.'
                    : 'Lets ntfs-3g run without a kernel extension, so there is '
                        'nothing to allow in Recovery or Privacy & Security.',
            command: 'brew install --cask fuse-t',
          ),
          // Homebrew's ntfs-3g formula will not install without macFUSE
          // present, even though Tidy runs it through FUSE-T. Once ntfs-3g is
          // in, macFUSE needs nothing more — so the step disappears.
          if (environment.ntfs3g == null)
            _Step(
              done: environment.macFuse,
              title: 'macFUSE (installed only)',
              detail:
                  environment.macFuse
                      ? 'Installed${environment.macFuseVersion == null ? '' : ' (${environment.macFuseVersion})'}.'
                      : 'Homebrew’s ntfs-3g needs it present to install. With '
                          'FUSE-T there is no need to allow its extension.',
              command: 'brew install --cask macfuse',
            ),
          _Step(
            done: environment.ntfs3g != null,
            title: 'ntfs-3g',
            detail:
                environment.ntfs3g != null
                    ? 'Installed at ${environment.ntfs3g}.'
                    : 'The NTFS driver itself, with ntfsfix for repairs.',
            command:
                'brew tap gromgit/fuse && brew install gromgit/fuse/ntfs-3g-mac',
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              OutlineActionButton(
                key: const ValueKey('ntfs-recheck'),
                label: 'Check again',
                icon: AppIcons.refresh,
                onPressed:
                    () => context.read<NtfsBloc>().add(const NtfsRefreshed()),
              ),
              OutlineActionButton(
                label: 'Open Privacy & Security',
                icon: AppIcons.openExternal,
                onPressed: NtfsBridge.openSystemExtensions,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.done,
    required this.title,
    required this.detail,
    required this.command,
  });

  final bool done;
  final String title;
  final String detail;
  final String command;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            done ? AppIcons.safe : AppIcons.info,
            size: 17,
            color: done ? colors.safe : colors.textMuted,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.text.label),
                const SizedBox(height: AppSpacing.xxs),
                Text(detail, style: context.text.bodyS),
                if (!done) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceRaised,
                      borderRadius: AppRadii.mdAll,
                      border: Border.all(color: colors.border),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: SelectableText(
                            command,
                            style: context.text.mono,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Copy',
                          iconSize: 16,
                          icon: const Icon(AppIcons.copy),
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(text: command),
                            );
                            if (context.mounted) {
                              context.toastSuccess('Copied to the clipboard.');
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
