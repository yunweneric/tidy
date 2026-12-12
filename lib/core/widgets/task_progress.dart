import 'package:flutter/material.dart';
import 'package:tidy/core/design/design.dart';
import 'package:tidy/core/utils/byte_format.dart';
import 'package:tidy/core/widgets/ambient_background.dart';
import 'package:tidy/core/widgets/gauge_ring.dart';
import 'package:tidy/core/widgets/module_scaffold.dart';

/// A header Refresh action that shows it is working.
///
/// The glyph spins and the label changes while [busy], and the button stops
/// taking clicks — a refresh that gives no sign of having started gets
/// clicked three more times.
class RefreshButton extends StatelessWidget {
  const RefreshButton({
    super.key,
    required this.onPressed,
    this.busy = false,
    this.label = 'Refresh',
    this.busyLabel = 'Refreshing…',
  });

  final VoidCallback? onPressed;
  final bool busy;
  final String label;
  final String busyLabel;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: busy ? null : onPressed,
      icon:
          busy
              ? const SizedBox.square(dimension: 14, child: Spinner(size: 14))
              : const Icon(AppIcons.refresh, size: 16),
      label: AnimatedSwitcher(
        duration: context.motion.fast,
        child: Text(busy ? busyLabel : label, key: ValueKey(busy)),
      ),
    );
  }
}

/// A small circular activity indicator in the current accent.
class Spinner extends StatelessWidget {
  const Spinner({super.key, this.size = 16, this.color, this.value});

  final double size;
  final Color? color;

  /// 0–1 for a determinate ring; null spins.
  final double? value;

  @override
  Widget build(BuildContext context) {
    final reduced = context.motion.reduced;
    return SizedBox.square(
      dimension: size,
      child: CircularProgressIndicator(
        value: value ?? (reduced ? 0.75 : null),
        strokeWidth: size < 20 ? 2 : 2.6,
        strokeCap: StrokeCap.round,
        color: color ?? context.colors.accent,
        backgroundColor: context.colors.surfaceHover,
      ),
    );
  }
}

/// Live progress for a long-running action: what it is doing, how far it has
/// got, and what it is on right now.
///
/// Built for removals, which are the actions people most want to watch — but
/// nothing here is specific to them. Pass [completed]/[total] when the work is
/// countable; leave [total] null for an honest indeterminate sweep.
class TaskProgressCard extends StatelessWidget {
  const TaskProgressCard({
    super.key,
    required this.title,
    this.icon,
    this.completed,
    this.total,
    this.current,
    this.bytes,
    this.bytesLabel = 'freed',
    this.unit = 'item',
    this.tone,
    this.onCancel,
    this.width = 440,
  });

  final String title;
  final IconData? icon;
  final int? completed;
  final int? total;

  /// What is being worked on now — a file name, an app, a step.
  final String? current;

  /// A running byte figure (freed, trashed, restored) when there is one.
  final int? bytes;
  final String bytesLabel;

  /// Singular noun for the counter: "3 of 12 items".
  final String unit;

  final Color? tone;
  final VoidCallback? onCancel;
  final double width;

  double? get _fraction {
    final t = total;
    final c = completed;
    if (t == null || c == null || t <= 0) return null;
    return (c / t).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final motion = context.motion;
    final accent = tone ?? colors.accent;
    final fraction = _fraction;

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.xl),
        decoration: BoxDecoration(
          color: colors.floatingSurface(null),
          borderRadius: AppRadii.lgAll,
          border: Border.all(color: colors.border),
          boxShadow: [
            BoxShadow(
              color: colors.shadow,
              blurRadius: 28,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                SizedBox.square(
                  dimension: 36,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Spinner(size: 36, color: accent, value: fraction),
                      if (icon != null) Icon(icon, size: 15, color: accent),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: context.text.titleS),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        _counter,
                        style: context.text.bodyS.copyWith(
                          color: colors.textMuted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                if (fraction != null)
                  Text(
                    '${(fraction * 100).round()}%',
                    style: context.text.titleS.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            ClipRRect(
              borderRadius: AppRadii.xsAll,
              child:
                  fraction == null
                      ? LinearProgressIndicator(
                        value: motion.reduced ? 0 : null,
                        minHeight: 6,
                        color: accent,
                        backgroundColor: colors.surfaceHover,
                      )
                      : TweenAnimationBuilder<double>(
                        tween: Tween(end: fraction),
                        duration: motion.normal,
                        curve: motion.standard,
                        builder:
                            (context, value, _) => LinearProgressIndicator(
                              value: value,
                              minHeight: 6,
                              color: accent,
                              backgroundColor: colors.surfaceHover,
                            ),
                      ),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: AnimatedSwitcher(
                    duration: motion.fast,
                    layoutBuilder:
                        (current, previous) => Stack(
                          alignment: Alignment.centerLeft,
                          children: [...previous, if (current != null) current],
                        ),
                    child: Text(
                      current ?? 'Working…',
                      key: ValueKey(current),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.mono.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                ),
                if (bytes != null && bytes! > 0) ...[
                  const SizedBox(width: AppSpacing.md),
                  Text(
                    '${formatBytes(bytes!)} $bytesLabel',
                    style: context.text.label.copyWith(color: colors.safe),
                  ),
                ],
              ],
            ),
            if (onCancel != null) ...[
              const SizedBox(height: AppSpacing.md),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: onCancel,
                  child: const Text('Stop'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String get _counter {
    final t = total;
    final c = completed;
    if (t == null || c == null) return 'This can take a moment';
    final noun = t == 1 ? unit : '${unit}s';
    return '${c.clamp(0, t)} of $t $noun';
  }
}

/// Lays a progress card over [child] while [busy], and blocks clicks on it.
///
/// The content stays visible under a dim rather than being swapped out, so the
/// list the user just acted on is still there to watch shrink.
class BusyOverlay extends StatelessWidget {
  const BusyOverlay({
    super.key,
    required this.busy,
    required this.child,
    this.card,
  });

  final bool busy;
  final Widget child;

  /// Usually a [TaskProgressCard]. Defaults to a plain spinner.
  final Widget? card;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final motion = context.motion;

    return Stack(
      children: [
        AbsorbPointer(absorbing: busy, child: child),
        Positioned.fill(
          child: IgnorePointer(
            ignoring: !busy,
            child: AnimatedOpacity(
              opacity: busy ? 1 : 0,
              duration: motion.normal,
              child: Container(
                decoration: BoxDecoration(
                  color: colors.canvas.withValues(alpha: 0.55),
                  borderRadius: AppRadii.lgAll,
                ),
                alignment: Alignment.center,
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: busy ? (card ?? const Spinner(size: 28)) : null,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The first load of a page: the module's mark in a sweeping ring, and a
/// sentence about what it is doing.
///
/// Every page used to roll its own — a bare `CircularProgressIndicator` here,
/// one with a caption there, one pinned under a row of tabs. One shape, always
/// in the middle of the page, means a loading page always looks like a loading
/// page. Pages should normally pass `ModuleScaffold.loading` rather than build
/// this themselves: the scaffold is what guarantees it is centred in the whole
/// content area rather than in whatever is left under a toolbar.
class LoadingState extends StatelessWidget {
  const LoadingState({super.key, required this.title, this.message});

  final String title;
  final String? message;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final identity = PageIdentity.maybeOf(context);
    final palette = ModuleTint.of(context);
    final glow = palette?.lift ?? colors.accent;
    const ring = 92.0;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                alignment: Alignment.center,
                children: [
                  // The same pool of light the scan hero sits in, so a page
                  // that is loading and a page that is scanning are visibly the
                  // same family.
                  IgnorePointer(
                    child: Container(
                      width: ring * 1.9,
                      height: ring * 1.9,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            glow.withValues(alpha: colors.isDark ? 0.16 : 0.22),
                            glow.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                  GaugeRing(
                    size: ring,
                    strokeWidth: 5,
                    child: Center(
                      child: Icon(
                        identity?.icon ?? AppIcons.refresh,
                        size: 30,
                        color: colors.accent,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                title,
                textAlign: TextAlign.center,
                style: context.text.titleM,
              ),
              if (message != null) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: context.text.bodyM.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
