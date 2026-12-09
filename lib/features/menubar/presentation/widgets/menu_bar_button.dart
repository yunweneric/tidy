import 'package:flutter/material.dart';
import 'package:tidy/core/design/design.dart';

/// How loudly a menu bar button asks to be pressed.
enum MenuBarButtonTone { filled, quiet, danger }

/// The panel's one button.
///
/// The app's [ActionButton] and [OutlineActionButton] are sized for a window;
/// dropped into a popover row they are taller than the row they sit in. This is
/// the same idea at menu bar scale, defined once so the Clean button, the Quit
/// button and the confirmations in the process list are the same object rather
/// than three hand-tuned `TextButton.styleFrom` calls.
///
/// Every tone is a soft rounded rectangle with a hover wash, the way macOS
/// draws the buttons in its own menu bar extras: quiet ones are text until the
/// pointer finds them, filled ones are the accent, danger ones a tinted red.
class MenuBarButton extends StatelessWidget {
  const MenuBarButton({
    super.key,
    required this.label,
    this.onPressed,
    this.tone = MenuBarButtonTone.quiet,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final MenuBarButtonTone tone;

  /// Optional leading glyph.
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final (Color fg, Color bg, Color hover) = switch (tone) {
      MenuBarButtonTone.filled => (
        colors.textOnAccent,
        colors.accent,
        Colors.white.withValues(alpha: 0.12),
      ),
      MenuBarButtonTone.quiet => (
        colors.textSecondary,
        Colors.transparent,
        colors.surfaceHover,
      ),
      MenuBarButtonTone.danger => (
        colors.risky,
        colors.risky.withValues(alpha: 0.14),
        colors.risky.withValues(alpha: 0.12),
      ),
    };

    final style = ButtonStyle(
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.disabled)
                ? fg.withValues(alpha: 0.45)
                : (tone == MenuBarButtonTone.quiet &&
                        states.contains(WidgetState.hovered)
                    ? colors.textPrimary
                    : fg),
      ),
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.disabled) &&
                    tone != MenuBarButtonTone.quiet
                ? bg.withValues(alpha: 0.4)
                : bg,
      ),
      overlayColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.pressed) ||
                    states.contains(WidgetState.hovered)
                ? hover
                : null,
      ),
      textStyle: WidgetStatePropertyAll(
        context.text.label.copyWith(fontWeight: FontWeight.w600),
      ),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: AppSpacing.md - 2),
      ),
      minimumSize: const WidgetStatePropertyAll(Size(0, 26)),
      shape: const WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(7)),
        ),
      ),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      elevation: const WidgetStatePropertyAll(0),
      mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.click),
    );

    final text = Text(label);
    if (icon == null) {
      return TextButton(onPressed: onPressed, style: style, child: text);
    }
    return TextButton.icon(
      onPressed: onPressed,
      style: style,
      icon: Icon(icon, size: 13),
      label: text,
    );
  }
}

/// A borderless icon button sized for the panel's header rows: a glyph until
/// hovered, then a rounded wash behind it.
class MenuBarIconButton extends StatelessWidget {
  const MenuBarIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onPressed,
    this.color,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return IconButton(
      icon: Icon(icon, size: 15),
      color: color ?? colors.textSecondary,
      tooltip: tooltip,
      constraints: const BoxConstraints.tightFor(width: 28, height: 28),
      padding: EdgeInsets.zero,
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(7)),
          ),
        ),
        overlayColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.hovered) ||
                      states.contains(WidgetState.pressed)
                  ? colors.surfaceHover
                  : null,
        ),
        mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.click),
      ),
      onPressed: onPressed,
    );
  }
}
