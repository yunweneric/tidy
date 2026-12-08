import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:tidy/core/design/design.dart';
import 'package:tidy/core/feedback/feedback.dart';
import 'package:tidy/core/platform/system_bridge.dart';
import 'package:tidy/core/utils/byte_format.dart';
import 'package:tidy/core/widgets/empty_state.dart';
import 'package:tidy/core/widgets/module_scaffold.dart';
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
      actions: [
        TextButton.icon(
          onPressed: apps == null || _working != null ? null : _load,
          icon: const Icon(AppIcons.refresh, size: 15),
          label: const Text('Refresh'),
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
              ? const Center(child: CircularProgressIndicator())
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
                  Text(
                    '${apps.length} ${apps.length == 1 ? 'app carries' : 'apps carry'} '
                    '${formatBytes(total)} of Intel code this Mac never runs.',
                    style: context.text.bodyM.copyWith(
                      color: context.colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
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
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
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
