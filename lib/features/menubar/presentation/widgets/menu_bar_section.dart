import 'package:flutter/material.dart';
import 'package:tidy/core/design/design.dart';
import 'package:tidy/features/menubar/presentation/widgets/menu_bar_group.dart';

/// The heading above a group in the popover, with an optional trailing note or
/// control.
///
/// Sentence case in a semibold caption, the way macOS heads the modules in
/// Control Center, rather than tracked-out capitals: in a 320pt panel the
/// uppercase overline shouted louder than the readings under it.
class MenuBarSection extends StatelessWidget {
  const MenuBarSection({
    super.key,
    required this.title,
    this.trailing,
    this.action,
  });

  final String title;

  /// A note — a count, a state. Ignored when [action] is given.
  final String? trailing;

  /// A control that belongs to the section rather than to any one row, such as
  /// the sort toggle over the process list.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Padding(
      // Lined up with the content inside the groups below, not the group edge.
      padding: const EdgeInsets.fromLTRB(
        kMenuBarGroupInset + AppSpacing.xs,
        AppSpacing.xs,
        kMenuBarGroupInset,
        AppSpacing.xs + 2,
      ),
      child: SizedBox(
        height: 22,
        child: Row(
          children: [
            Text(
              title,
              style: context.text.caption.copyWith(
                color: colors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            if (action != null)
              action!
            else if (trailing != null)
              Text(trailing!, style: context.text.caption),
          ],
        ),
      ),
    );
  }
}
