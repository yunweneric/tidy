import 'package:flutter/material.dart';
import 'package:tidy/core/design/design.dart';
import 'package:tidy/core/widgets/tidy_card.dart';

/// A page's standing explanation: what it does, or what it deliberately does
/// not do.
///
/// Several pages opened on a bare paragraph sitting straight on the backdrop,
/// which read as stray text rather than as part of the page. This gives that
/// paragraph a frame, a glyph and a bold first line, so it reads as a note the
/// page is making — and so every page makes it the same way.
class InfoNote extends StatelessWidget {
  const InfoNote({
    super.key,
    required this.message,
    this.title,
    this.icon = AppIcons.info,
    this.color,
    this.trailing,
  });

  final String message;
  final String? title;
  final IconData icon;

  /// The glyph's colour. Defaults to the module's accent.
  final Color? color;

  /// A control on the right — usually the page's one bulk action.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tint = color ?? colors.accent;

    return TidyCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: tint.withValues(alpha: colors.isDark ? 0.16 : 0.12),
              borderRadius: AppRadii.mdAll,
            ),
            child: Icon(icon, size: 16, color: tint),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null) ...[
                  Text(title!, style: context.text.titleS),
                  const SizedBox(height: AppSpacing.xxs),
                ],
                Text(
                  message,
                  style: context.text.bodyM.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: AppSpacing.lg),
            trailing!,
          ],
        ],
      ),
    );
  }
}
