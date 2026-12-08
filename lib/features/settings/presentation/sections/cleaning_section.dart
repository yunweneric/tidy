import 'package:flutter/material.dart';
import 'package:tidy/core/design/design.dart';
import 'package:tidy/core/settings/app_settings.dart';
import 'package:tidy/core/utils/home_dir.dart';
import 'package:tidy/features/performance/data/models/maintenance_task.dart';
import 'package:tidy/features/settings/presentation/widgets/settings_controls.dart';

/// What scans may never touch, and where Purge looks for projects.
class CleaningSection extends StatelessWidget {
  const CleaningSection({super.key, required this.settings});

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
                title: 'Protected',
                children: [
                  const SettingsLabel(
                    title: 'Never clean these',
                    detail:
                        'Nothing at or below these paths is ever offered for '
                        'removal, by any scan. Use ~ for your home folder; * '
                        'matches within a folder name and ** across folders, '
                        'as in ~/Library/Caches/com.figma.* or '
                        '~/code/**/node_modules.',
                  ),
                  _PathList(
                    key: const ValueKey('protected-paths'),
                    paths: settings.protectedPaths,
                    hint: '~/Library/Caches/com.example.app',
                    empty: 'Nothing protected yet.',
                    onChanged: (v) => settings.protectedPaths = v,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              SettingsGroup(
                title: 'Purge',
                children: [
                  const SettingsLabel(
                    title: 'Project folders',
                    detail:
                        'Where Purge looks for projects. Left empty, it looks '
                        'in ~/Documents/code, ~/Developer, ~/Projects, ~/src '
                        'and ~/code — whichever of them exist.',
                  ),
                  _PathList(
                    key: const ValueKey('purge-roots'),
                    paths: settings.purgeRoots,
                    hint: '~/Documents/code',
                    empty: 'Using the default folders.',
                    onChanged: (v) => settings.purgeRoots = v,
                    expandHome: true,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              SettingsGroup(
                title: 'Optimize',
                children: [
                  const SettingsLabel(
                    title: 'Left out of Run all',
                    detail:
                        'Tasks Optimize’s Run all skips. Each can still be run '
                        'on its own. Leave one out from its switch on the '
                        'Optimize page.',
                  ),
                  _SkippedTasks(settings: settings),
                ],
              ),
            ],
          ),
    );
  }
}

/// An editable list of paths: one row each with a remove button, and a field
/// to add another.
class _PathList extends StatefulWidget {
  const _PathList({
    super.key,
    required this.paths,
    required this.hint,
    required this.empty,
    required this.onChanged,
    this.expandHome = false,
  });

  final List<String> paths;
  final String hint;
  final String empty;
  final ValueChanged<List<String>> onChanged;

  /// Store `~` expanded, for lists a scanner reads as real folders.
  final bool expandHome;

  @override
  State<_PathList> createState() => _PathListState();
}

class _PathListState extends State<_PathList> {
  final _field = TextEditingController();

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _add() {
    var value = _field.text.trim();
    if (value.isEmpty) return;
    if (widget.expandHome && value.startsWith('~')) {
      final home = kHomeDir;
      if (home != null) value = '$home${value.substring(1)}';
    }
    if (!widget.paths.contains(value)) {
      widget.onChanged([...widget.paths, value]);
    }
    _field.clear();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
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
          if (widget.paths.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: Text(
                widget.empty,
                style: context.text.bodyS.copyWith(color: colors.textMuted),
              ),
            ),
          for (final path in widget.paths)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Row(
                children: [
                  Icon(AppIcons.locked, size: 15, color: colors.textSecondary),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      path,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodyM,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove',
                    iconSize: 16,
                    icon: const Icon(AppIcons.close),
                    onPressed:
                        () => widget.onChanged([
                          for (final p in widget.paths)
                            if (p != path) p,
                        ]),
                  ),
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _field,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: widget.hint,
                  ),
                  onSubmitted: (_) => _add(),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              OutlinedButton(onPressed: _add, child: const Text('Add')),
            ],
          ),
        ],
      ),
    );
  }
}

/// The Optimize tasks Run all leaves out — Mole's `optimize --whitelist`.
class _SkippedTasks extends StatelessWidget {
  const _SkippedTasks({required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final skipped = settings.optimizeSkipped;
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
          if (skipped.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: Text(
                'None — Run all runs every task.',
                style: context.text.bodyS.copyWith(color: colors.textMuted),
              ),
            ),
          for (final id in skipped)
            Row(
              key: ValueKey('optimize-skipped-$id'),
              children: [
                Icon(
                  AppIcons.performance,
                  size: 15,
                  color: colors.textSecondary,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    kMaintenanceCatalog[id]?.title ?? id,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodyM,
                  ),
                ),
                IconButton(
                  tooltip: 'Include in Run all again',
                  iconSize: 16,
                  icon: const Icon(AppIcons.close),
                  onPressed:
                      () =>
                          settings.optimizeSkipped = [
                            for (final s in skipped)
                              if (s != id) s,
                          ],
                ),
              ],
            ),
        ],
      ),
    );
  }
}
