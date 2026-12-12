import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:tidy/core/design/design.dart';
import 'package:tidy/core/feedback/feedback.dart';
import 'package:tidy/core/platform/system_bridge.dart';
import 'package:tidy/core/utils/byte_format.dart';
import 'package:tidy/core/widgets/empty_state.dart';
import 'package:tidy/core/widgets/module_scaffold.dart';
import 'package:tidy/core/widgets/stat_tile.dart';
import 'package:tidy/core/widgets/task_progress.dart';
import 'package:tidy/core/widgets/tidy_card.dart';
import 'package:tidy/features/shell/domain/app_destination.dart';
import 'package:tidy/features/slim/data/slim_bridge.dart';

/// Slim: the Intel code universal apps carry on an Apple Silicon Mac.
///
/// Not a scan view: nothing here is deleted. Each app is rewritten — on a
/// copy, checked before it replaces the original — so it is one app at a
/// time, confirmed, with the original kept in the Trash.
class SlimPage extends StatefulWidget {
  const SlimPage({super.key});

  @override
  State<SlimPage> createState() => _SlimPageState();
}

class _SlimPageState extends State<SlimPage> {
  List<SlimCandidate>? _apps;
  Map<String, Uint8List> _icons = const {};
  String? _error;
  String? _working;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _apps = null;
      _error = null;
    });
    try {
      final apps = await SlimBridge.list();
      final icons = await SystemBridge.iconsForPaths([
        for (final a in apps) a.path,
      ]);
      if (!mounted) return;
      setState(() {
        _apps = apps;
        _icons = icons;
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'Your apps could not be read.');
    }
  }

  Future<void> _slim(SlimCandidate app) async {
    final confirmed = await TidyAlert.confirm(
      context,
      title: 'Slim ${app.name}?',
      message:
          'Removes ${formatBytes(app.intelBytes)} of Intel code. The app is '
          'changed on a copy, checked by code signing and Gatekeeper, and only '
          'then swapped in — the original goes to the Trash. An update to the '
          'app brings the Intel code back.',
      confirmLabel: 'Slim',
      icon: AppIcons.applications,
    );
    if (!confirmed || !mounted) return;
    setState(() => _working = app.path);
    final error = await SlimBridge.slim(app.path);
    if (!mounted) return;
    setState(() => _working = null);
    if (error == null) {
      context.toastSuccess(
        '${app.name} is ${formatBytes(app.intelBytes)} smaller.',
      );
      setState(() => _apps = [...?_apps]..remove(app));
    } else {
      context.toastError(error, title: '${app.name} was left as it was');
    }
  }

  @override
  Widget build(BuildContext context) {
    final apps = _apps;
    final total = apps?.fold<int>(0, (a, b) => a + b.intelBytes) ?? 0;
    return ModuleScaffold(
      title: AppDestination.slim.label,
      subtitle: AppDestination.slim.blurb,
      scrollable: false,
      busy: (apps == null && _error == null) || _working != null,
      loading:
          apps == null && _error == null
              ? const PageLoading(
                'Looking for Intel code…',
                message:
                    'Checking which of your apps carry code this Mac never runs.',
              )
              : null,
      actions: [
        RefreshButton(
          busy: apps == null && _error == null,
          onPressed: _working != null ? null : _load,
        ),
      ],
      child:
          _error != null
              ? EmptyState(
                icon: AppIcons.error,
                accent: context.colors.risky,
                title: 'That did not work',
                message: _error,
              )
              : apps == null
              ? const SizedBox.shrink()
              : apps.isEmpty
              ? const EmptyState(
                icon: AppIcons.check,
                title: 'Nothing to slim',
                message:
                    'None of your apps carry Intel code this Mac can do '
                    'without. Apple’s apps, App Store apps and apps set to '
                    'open using Rosetta are always left alone.',
              )
              : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Summary(apps: apps, total: total),
                  const SizedBox(height: AppSpacing.xl),
                  Text('Apps with Intel code', style: context.text.titleS),
                  const SizedBox(height: AppSpacing.sm),
                  Expanded(
                    child: ListView.separated(
                      itemCount: apps.length,
                      separatorBuilder:
                          (_, _) => const SizedBox(height: AppSpacing.sm),
                      itemBuilder: (context, i) => _row(context, apps[i]),
                    ),
                  ),
                ],
              ),
    );
  }

  Widget _row(BuildContext context, SlimCandidate app) {
    final icon = _icons[app.path];
    final busy = _working == app.path;
    return TidyCard(
      selected: busy,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 32,
            height: 32,
            child:
                icon == null
                    ? const Icon(AppIcons.appPlaceholder, size: 24)
                    : Image.memory(icon),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(app.name, style: context.text.titleS),
                Text(
                  [
                    if (app.version.isNotEmpty) app.version,
                    if (app.running) 'Open — quit it to slim it',
                  ].join(' · '),
                  style: context.text.bodyS.copyWith(
                    color: context.colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Text(formatBytes(app.intelBytes), style: context.text.titleS),
          const SizedBox(width: AppSpacing.lg),
          if (busy)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Spinner(size: 14),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  'Slimming…',
                  style: context.text.label.copyWith(
                    color: context.colors.accent,
                  ),
                ),
              ],
            )
          else
            OutlinedButton(
              onPressed:
                  _working != null || app.running ? null : () => _slim(app),
              child: const Text('Slim'),
            ),
        ],
      ),
    );
  }
}

/// What the page found, as three figures rather than one sentence.
///
/// The sentence it replaces said all of this, but as prose above a list it
/// was the least prominent thing on the page — and it is the answer to the
/// only question the page exists for.
class _Summary extends StatelessWidget {
  const _Summary({required this.apps, required this.total});

  final List<SlimCandidate> apps;
  final int total;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final open = apps.where((app) => app.running).length;

    return Row(
      children: [
        Expanded(
          child: StatTile(
            label: 'Intel code you can remove',
            value: formatBytes(total),
            icon: AppIcons.slim,
            color: colors.accent,
          ),
        ),
        const SizedBox(width: AppSpacing.lg),
        Expanded(
          child: StatTile(
            label: apps.length == 1 ? 'App carries it' : 'Apps carry it',
            value: '${apps.length}',
            icon: AppIcons.applications,
            color: colors.info,
          ),
        ),
        const SizedBox(width: AppSpacing.lg),
        Expanded(
          child: StatTile(
            label: 'Open — quit them to slim',
            value: '$open',
            icon: AppIcons.activity,
            color: open == 0 ? colors.safe : colors.review,
          ),
        ),
      ],
    );
  }
}
