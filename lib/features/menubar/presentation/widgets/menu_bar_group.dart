import 'package:flutter/material.dart';
import 'package:tidy/core/design/design.dart';

/// Horizontal inset of every group from the popover's edge.
const double kMenuBarGroupInset = AppSpacing.sm + 2;

/// A rounded module inside the popover, in the manner of Control Center.
///
/// The panel used to be one long column cut into bands by hairline dividers,
/// which reads as a form. Grouping each block — the readings, the process
/// list, the clips — into its own inset rounded module gives the eye places to
/// land and lets the popover's own blurred material show between them.
///
/// A sheer veil rather than a solid fill: the popover's backdrop follows the
/// system appearance and wallpaper, and an opaque card would hide that.
class MenuBarGroup extends StatelessWidget {
  const MenuBarGroup({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.margin = const EdgeInsets.fromLTRB(
      kMenuBarGroupInset,
      0,
      kMenuBarGroupInset,
      AppSpacing.sm,
    ),
    this.tint,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;

  /// Layered onto the veil, only where the colour is the information.
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Padding(
      padding: margin,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color:
              tint != null
                  ? Color.alphaBlend(
                    tint!.withValues(alpha: 0.10),
                    colors.surface,
                  )
                  : colors.surface,
          borderRadius: AppRadii.lgAll,
          border: Border.all(
            color: tint?.withValues(alpha: 0.35) ?? colors.border,
            width: 0.5,
          ),
        ),
        child: ClipRRect(
          borderRadius: AppRadii.lgAll,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}
