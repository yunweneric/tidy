import 'package:flutter/material.dart';
import 'package:tidy/core/design/design.dart';

/// The nothing-here state: icon, headline, one explanatory line, optional action.
///
/// Used for genuinely-empty results, unimplemented modules and permission
/// dead-ends alike, so "nothing found" never looks like a bug.
///
/// Drawn as the same family as `LoadingState` and the scan hero — a glyph in a
/// ring, sitting in a faint pool of the module's own light — so a page moving
/// from loading to empty changes what it says, not what it looks like.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.accent,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  /// The glyph's colour. Defaults to the module's accent; pass a status colour
  /// when the emptiness *is* the news (green for "nothing to clean", red for a
  /// failure).
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tint = accent ?? colors.accent;
    const disc = 76.0;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                alignment: Alignment.center,
                children: [
                  IgnorePointer(
                    child: Container(
                      width: disc * 1.9,
                      height: disc * 1.9,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            tint.withValues(alpha: colors.isDark ? 0.13 : 0.16),
                            tint.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Container(
                    width: disc,
                    height: disc,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          tint.withValues(alpha: colors.isDark ? 0.22 : 0.18),
                          tint.withValues(alpha: colors.isDark ? 0.06 : 0.05),
                        ],
                      ),
                      border: Border.all(
                        color: tint.withValues(alpha: 0.30),
                        width: 1.5,
                      ),
                    ),
                    child: Icon(icon, size: 30, color: tint),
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
                const SizedBox(height: AppSpacing.sm),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: context.text.bodyM.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
              if (action != null) ...[
                const SizedBox(height: AppSpacing.xl),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
