import 'package:flutter/material.dart';
import 'package:tidy/core/design/design.dart';
import 'package:tidy/core/widgets/task_progress.dart';

/// Which sidebar destination a page belongs to: its glyph and its colour.
///
/// Set once per branch by the router, so the page header can show the module's
/// mark without every page passing its own icon — and without core widgets
/// reaching up into the shell's `AppDestination`.
class PageIdentity extends InheritedWidget {
  const PageIdentity({
    super.key,
    required this.icon,
    required this.tone,
    required super.child,
  });

  final IconData icon;
  final ModuleTone tone;

  static PageIdentity? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PageIdentity>();

  @override
  bool updateShouldNotify(PageIdentity old) =>
      old.icon != icon || old.tone != tone;
}

/// The page frame every module wears.
///
/// Seven modules built independently would drift on title size, gutter width and
/// where the actions sit. Routing them all through one frame is what makes them
/// read as one app.
///
/// The header is a toolbar rather than a hero: module mark, title, one line of
/// context, and the actions on the right — then a hairline that doubles as the
/// page's activity line. Any page that is loading, refreshing or removing
/// passes [busy] (and [progress] when it knows how far along it is), so "is it
/// doing something?" is answered in the same place on every screen.
class ModuleScaffold extends StatelessWidget {
  const ModuleScaffold({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.actions = const [],
    this.banner,
    this.scrollable = true,
    this.contentPadding,
    this.busy = false,
    this.progress,
    this.loading,
  });

  final String title;

  /// One non-technical line under the title.
  final String? subtitle;

  /// Right-aligned header controls (search, refresh, primary action).
  final List<Widget> actions;

  /// Sits between the header and the content — permission prompts, warnings.
  final Widget? banner;

  final Widget child;

  /// False when the module owns its own scrolling (tables, virtualised lists).
  final bool scrollable;

  final EdgeInsetsGeometry? contentPadding;

  /// Something is in flight: a load, a refresh, a removal. Animates the line
  /// under the header.
  final bool busy;

  /// 0–1 when the work knows its own total. Null with [busy] is an
  /// indeterminate sweep.
  final double? progress;

  /// The page's first load. While set, the whole content area — banner
  /// included — is replaced by one [LoadingState] in its exact centre, and the
  /// activity line sweeps.
  ///
  /// This lives on the scaffold rather than in each page because a page
  /// cannot centre a loader on its own: inside a scroll view `Center` has no
  /// height to centre in, and under a row of tabs it centres in what is left.
  /// Both shipped, and the spinner ended up wherever the page happened to put
  /// it.
  final PageLoading? loading;

  @override
  Widget build(BuildContext context) {
    final gutter = context.layout.gutter;
    final padding =
        contentPadding ??
        EdgeInsets.fromLTRB(gutter, AppSpacing.lg, gutter, gutter);

    final loading = this.loading;
    final content = Padding(padding: padding, child: child);
    final body =
        loading != null
            ? LoadingState(
              key: const ValueKey('page-loading'),
              title: loading.title,
              message: loading.message,
            )
            : KeyedSubtree(
              key: const ValueKey('page-content'),
              child:
                  scrollable ? SingleChildScrollView(child: content) : content,
            );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Header(title: title, subtitle: subtitle, actions: actions),
        ActivityLine(busy: busy || loading != null, progress: progress),
        if (banner != null && loading == null)
          Padding(
            padding: EdgeInsets.fromLTRB(gutter, AppSpacing.lg, gutter, 0),
            child: banner,
          ),
        Expanded(
          child: AnimatedSwitcher(
            duration: context.motion.normal,
            switchInCurve: context.motion.standard,
            switchOutCurve: context.motion.standard,
            layoutBuilder:
                (current, previous) => Stack(
                  fit: StackFit.expand,
                  children: [...previous, if (current != null) current],
                ),
            child: body,
          ),
        ),
      ],
    );
  }
}

/// What a page says while it does its first load. See
/// [ModuleScaffold.loading].
@immutable
class PageLoading {
  const PageLoading(this.title, {this.message});

  final String title;
  final String? message;
}

class _Header extends StatelessWidget {
  const _Header({required this.title, this.subtitle, this.actions = const []});

  final String title;
  final String? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final layout = context.layout;
    final identity = PageIdentity.maybeOf(context);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        layout.gutter,
        AppSpacing.titleBar + layout.headerTop,
        layout.gutter,
        layout.headerBottom,
      ),
      child: Row(
        children: [
          if (identity != null) ...[
            ModuleMark(icon: identity.icon, tone: identity.tone),
            const SizedBox(width: AppSpacing.md),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleM.copyWith(
                    fontSize: 19,
                    letterSpacing: -0.2,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodyS.copyWith(
                      color: context.colors.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(width: AppSpacing.lg),
            Wrap(
              spacing: AppSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: actions,
            ),
          ],
        ],
      ),
    );
  }
}

/// The module's glyph on a tile of its own colour.
class ModuleMark extends StatelessWidget {
  const ModuleMark({
    super.key,
    required this.icon,
    required this.tone,
    this.size = 38,
  });

  final IconData icon;
  final ModuleTone tone;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = colors.modulePalette(tone).accent;

    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: colors.isDark ? 0.16 : 0.12),
        borderRadius: AppRadii.mdAll,
        border: Border.all(color: accent.withValues(alpha: 0.28)),
      ),
      child: Icon(icon, size: size * 0.47, color: accent),
    );
  }
}

/// A hairline that turns into a progress bar while work is in flight.
///
/// Always the same height, busy or not, so starting a refresh never nudges the
/// page down by two pixels.
class ActivityLine extends StatelessWidget {
  const ActivityLine({super.key, required this.busy, this.progress});

  final bool busy;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final motion = context.motion;

    return SizedBox(
      height: 2,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(height: 1, color: colors.border),
          ),
          AnimatedOpacity(
            opacity: busy ? 1 : 0,
            duration: motion.normal,
            child:
                busy
                    ? progress != null
                        ? TweenAnimationBuilder<double>(
                          tween: Tween(end: progress!.clamp(0.0, 1.0)),
                          duration: motion.normal,
                          curve: motion.standard,
                          builder:
                              (context, value, _) => LinearProgressIndicator(
                                value: value,
                                minHeight: 2,
                                backgroundColor: Colors.transparent,
                              ),
                        )
                        : LinearProgressIndicator(
                          // Reduce Motion pins it rather than sweeping forever.
                          value: motion.reduced ? 1 : null,
                          minHeight: 2,
                          backgroundColor: Colors.transparent,
                        )
                    : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}
