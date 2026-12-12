import 'package:flutter/material.dart';
import 'package:tidy/core/design/design.dart';
import 'package:tidy/features/menubar/domain/menu_bar_surface.dart';

/// The consolidated layout's section switcher.
///
/// Not `SegmentedTabs` from `core/widgets/`. That one is sized for a window —
/// a 36pt-tall track with `label` type in it — and in a 460pt popover next to
/// 11pt captions it reads as a control borrowed from somewhere else. This is
/// the pill the process sort toggle already uses two hundred lines below,
/// widened to fit an icon.
class MenuBarTabs extends StatelessWidget {
  const MenuBarTabs({
    super.key,
    required this.surfaces,
    required this.selected,
    required this.onChanged,
  });

  /// The surfaces to offer, in bar order.
  ///
  /// Passed in rather than taken from `MenuBarSurface.values`, which is what
  /// this used to draw: every surface that exists, whatever the user had
  /// switched off in Settings. A tab for a surface you turned off is the
  /// settings page and the panel disagreeing in front of you.
  final List<MenuBarSurface> surfaces;

  final MenuBarSurface selected;
  final ValueChanged<MenuBarSurface> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    // A recessed track with the selected tab raised out of it — the shape of
    // a macOS segmented control, at popover scale.
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sm + 2,
        AppSpacing.sm,
        AppSpacing.sm + 2,
        AppSpacing.sm + 2,
      ),
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: AppRadii.mdAll,
          border: Border.all(color: colors.border, width: 0.5),
        ),
        child: Row(
          children: [
            for (final surface in surfaces)
              Expanded(
                child: _Tab(
                  surface: surface,
                  selected: surface == selected,
                  onTap: () => onChanged(surface),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Tab extends StatefulWidget {
  const _Tab({
    required this.surface,
    required this.selected,
    required this.onTap,
  });

  final MenuBarSurface surface;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_Tab> createState() => _TabState();
}

class _TabState extends State<_Tab> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final selected = widget.selected;

    final background =
        selected
            ? colors.surfaceHover
            : _hovered
            ? colors.surface
            : colors.surface.withValues(alpha: 0);
    final ink =
        selected
            ? colors.textPrimary
            : (_hovered ? colors.textSecondary : colors.textMuted);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: context.motion.normal,
          curve: context.motion.standard,
          height: 26,
          decoration: BoxDecoration(
            color: background,
            borderRadius: const BorderRadius.all(Radius.circular(8)),
            boxShadow: [
              BoxShadow(
                color: colors.shadow.withValues(alpha: selected ? 0.25 : 0),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(widget.surface.icon, size: 13, color: ink),
              const SizedBox(width: AppSpacing.xs),
              Flexible(
                child: Text(
                  widget.surface.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.caption.copyWith(
                    color: ink,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
