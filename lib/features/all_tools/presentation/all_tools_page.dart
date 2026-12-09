import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tidy/core/design/design.dart';
import 'package:tidy/core/di/service_locator.dart';
import 'package:tidy/core/platform/full_disk_access_service.dart';
import 'package:tidy/core/scanning/domain/scan_module.dart';
import 'package:tidy/core/scanning/domain/scan_toolbox.dart';
import 'package:tidy/core/scanning/logic/scan_bloc.dart';
import 'package:tidy/core/scanning/logic/scan_state.dart';
import 'package:tidy/core/scanning/presentation/scan_view.dart';
import 'package:tidy/core/store/tidy_store.dart';
import 'package:tidy/core/utils/byte_format.dart';
import 'package:tidy/core/widgets/module_scaffold.dart';
import 'package:tidy/core/widgets/status_chip.dart';
import 'package:tidy/core/widgets/tidy_card.dart';

/// All Tools: every scanner on its own, without the modules that bundle them.
///
/// Smart Care and My Clutter each run several scanners in one pass. That is the
/// right default, and the wrong tool when all you want is your duplicates. This
/// page lists the scanners one by one and opens any of them on the same
/// [ScanView] every module uses — so a tool here is not a second
/// implementation, just the same scan with nothing else attached.
///
/// Each tool gets its own [ScanBloc], created the first time it is opened and
/// kept until the page goes away. Going back to the list and in again lands on
/// the results you left, and a scan still running carries on while you look at
/// another tool — which the list shows, rather than pretending it stopped.
class AllToolsPage extends StatefulWidget {
  const AllToolsPage({super.key});

  @override
  State<AllToolsPage> createState() => _AllToolsPageState();
}

class _AllToolsPageState extends State<AllToolsPage> {
  final Map<ModuleId, ScanBloc> _blocs = {};
  ScanModule? _open;

  ScanBloc _blocFor(ScanModule module) => _blocs.putIfAbsent(
    module.id,
    () => ScanBloc(
      module,
      hasFullDiskAccess: locator<FullDiskAccessService>().granted ?? true,
      store: locator<TidyStore>(),
    ),
  );

  @override
  void dispose() {
    for (final bloc in _blocs.values) {
      bloc.close();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final open = _open;
    if (open != null) {
      return BlocProvider.value(
        // Keyed so switching tools swaps the provider rather than handing the
        // old ScanView a different bloc mid-frame.
        key: ValueKey(open.id),
        value: _blocFor(open),
        child: ScanView(
          title: open.id.label,
          subtitle: open.id.description,
          actionLabel: 'Scan',
          onGrantAccess: locator<FullDiskAccessService>().openSettings,
          headerActions: [
            TextButton.icon(
              onPressed: () => setState(() => _open = null),
              icon: const Icon(AppIcons.back, size: 16),
              label: const Text('All tools'),
            ),
          ],
        ),
      );
    }

    return ModuleScaffold(
      title: 'All Tools',
      subtitle:
          'Every scanner on its own, for when the modules get in the way.',
      child: _Catalogue(
        tools: locator<ScanToolbox>().tools,
        blocs: _blocs,
        onOpen: (module) => setState(() => _open = module),
      ),
    );
  }
}

/// A heading and the tools under it.
class _Group {
  const _Group(this.title, this.note, this.ids);

  final String title;

  /// Where else these scanners run, so nobody wonders whether a tool here is
  /// a different, lesser version of the module they already know.
  final String? note;
  final List<ModuleId> ids;
}

const _groups = [
  _Group('Junk', 'Also part of Smart Care.', [
    ModuleId.systemJunk,
    ModuleId.developerJunk,
    ModuleId.unusedApps,
  ]),
  _Group('Clutter', 'Also part of My Clutter.', [
    ModuleId.duplicates,
    ModuleId.largeAndOld,
    ModuleId.downloadsClutter,
  ]),
  _Group('Projects and installers', 'Each also has a page of its own.', [
    ModuleId.purge,
    ModuleId.installers,
  ]),
];

class _Catalogue extends StatelessWidget {
  const _Catalogue({
    required this.tools,
    required this.blocs,
    required this.onOpen,
  });

  final List<ScanModule> tools;
  final Map<ModuleId, ScanBloc> blocs;
  final ValueChanged<ScanModule> onOpen;

  @override
  Widget build(BuildContext context) {
    final byId = {for (final tool in tools) tool.id: tool};

    // A scanner registered in the toolbox but not given a group still shows,
    // under Other — the toolbox is what decides what exists, the groups only
    // decide where it sits.
    final grouped = {for (final group in _groups) ...group.ids};
    final ungrouped = [
      for (final tool in tools)
        if (!grouped.contains(tool.id)) tool.id,
    ];

    final sections = [
      for (final group in _groups)
        (
          group,
          [
            for (final id in group.ids)
              if (byId[id] != null) byId[id]!,
          ],
        ),
      if (ungrouped.isNotEmpty)
        (
          _Group('Other', null, ungrouped),
          [for (final id in ungrouped) byId[id]!],
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, (group, members)) in sections.indexed)
          if (members.isNotEmpty) ...[
            if (index > 0) const SizedBox(height: AppSpacing.xl),
            _GroupHeader(group: group),
            const SizedBox(height: AppSpacing.sm),
            TidyCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final (i, tool) in members.indexed) ...[
                    if (i > 0) Divider(height: 1, color: context.colors.border),
                    _ToolRow(
                      tool: tool,
                      bloc: blocs[tool.id],
                      onTap: () => onOpen(tool),
                    ),
                  ],
                ],
              ),
            ),
          ],
      ],
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.group});

  final _Group group;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(group.title.toUpperCase(), style: context.text.overline),
        if (group.note != null) ...[
          const SizedBox(width: AppSpacing.sm),
          Text(
            group.note!,
            style: context.text.caption.copyWith(
              color: context.colors.textMuted,
            ),
          ),
        ],
      ],
    );
  }
}

class _ToolRow extends StatefulWidget {
  const _ToolRow({required this.tool, required this.bloc, required this.onTap});

  final ScanModule tool;

  /// Null until the tool has been opened once.
  final ScanBloc? bloc;
  final VoidCallback onTap;

  @override
  State<_ToolRow> createState() => _ToolRowState();
}

class _ToolRowState extends State<_ToolRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tool = widget.tool;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: context.motion.fast,
          color: _hovered ? colors.surfaceHover : Colors.transparent,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: colors.accentMuted,
                  borderRadius: AppRadii.mdAll,
                ),
                child: Icon(tool.icon, size: 16, color: colors.accent),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tool.id.label, style: context.text.titleS),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      tool.id.description,
                      style: context.text.bodyS.copyWith(
                        color: colors.textMuted,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (tool.needsFullDiskAccess) ...[
                const SizedBox(width: AppSpacing.md),
                StatusChip(
                  label: 'Full Disk Access',
                  color: colors.textMuted,
                  icon: AppIcons.locked,
                ),
              ],
              const SizedBox(width: AppSpacing.md),
              if (widget.bloc case final bloc?)
                BlocBuilder<ScanBloc, ScanState>(
                  bloc: bloc,
                  builder: (context, state) => _LastRun(state: state),
                ),
              const SizedBox(width: AppSpacing.sm),
              Icon(AppIcons.forward, size: 16, color: colors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// What the tool found this session, if it has run. Nothing at all before the
/// first scan: "0 B" on a tool that never looked would be a claim it has not
/// earned.
class _LastRun extends StatelessWidget {
  const _LastRun({required this.state});

  final ScanState state;

  @override
  Widget build(BuildContext context) {
    final style = context.text.bodyS.copyWith(color: context.colors.textMuted);
    return switch (state.phase) {
      ScanPhase.scanning => Text('Scanning…', style: style),
      ScanPhase.cleaning => Text('Removing…', style: style),
      ScanPhase.results => Text(
        '${formatBytes(state.totalBytes)} found',
        style: style,
      ),
      _ => const SizedBox.shrink(),
    };
  }
}
