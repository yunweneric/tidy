import 'package:flutter/material.dart';
import 'package:tidy/core/design/design.dart';
import 'package:tidy/core/scanning/domain/scan_node.dart';
import 'package:tidy/core/scanning/domain/scan_selection.dart';
import 'package:tidy/core/utils/byte_format.dart';
import 'package:tidy/core/widgets/size_bar.dart';
import 'package:tidy/core/widgets/status_chip.dart';
import 'package:tidy/core/widgets/tidy_card.dart';

/// The results grid: one tile per category, each with a headline number, a
/// plain-language line, and a way in.
///
/// This is the piece that decides whether a cleaner feels calm or alarming.
/// Dropping a user straight into a list of four thousand cache paths is
/// technically more informative and practically useless; a tile that says
/// "4.2 GB of caches your apps will rebuild" is what they can actually act on.
class ResultTiles extends StatelessWidget {
  const ResultTiles({
    super.key,
    required this.roots,
    required this.selection,
    required this.onReview,
    required this.onToggle,
  });

  final List<ScanNode> roots;
  final ScanSelection selection;
  final ValueChanged<ScanNode> onReview;
  final void Function(ScanNode node, bool select) onToggle;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final largest = roots.fold<int>(
      0,
      (max, node) => node.totalBytes > max ? node.totalBytes : max,
    );
    final total = roots.fold<int>(0, (sum, node) => sum + node.totalBytes);
    final items = roots.fold<int>(0, (sum, node) => sum + node.leafCount);

    // A list rather than a grid of tiles: categories are compared by size, and
    // sizes compare best in one aligned column — a row each, biggest first.
    final sorted = [...roots]
      ..sort((a, b) => b.totalBytes.compareTo(a.totalBytes));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              formatBytes(total),
              style: context.text.displayL.copyWith(height: 1),
            ),
            const SizedBox(width: AppSpacing.md),
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                'found in $items item${items == 1 ? '' : 's'} across '
                '${roots.length} '
                'categor${roots.length == 1 ? 'y' : 'ies'}',
                style: context.text.bodyM.copyWith(color: colors.textMuted),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        TidyCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (i, node) in sorted.indexed) ...[
                if (i > 0) Divider(height: 1, color: colors.border),
                _ResultRow(
                  node: node,
                  fractionOfLargest:
                      largest == 0 ? 0 : node.totalBytes / largest,
                  state: selection.stateOf(node),
                  onReview: () => onReview(node),
                  onToggle: (select) => onToggle(node, select),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ResultRow extends StatefulWidget {
  const _ResultRow({
    required this.node,
    required this.fractionOfLargest,
    required this.state,
    required this.onReview,
    required this.onToggle,
  });

  final ScanNode node;
  final double fractionOfLargest;
  final bool? state;
  final VoidCallback onReview;
  final ValueChanged<bool> onToggle;

  @override
  State<_ResultRow> createState() => _ResultRowState();
}

class _ResultRowState extends State<_ResultRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final node = widget.node;
    final safety = node.effectiveSafety;
    final accent = switch (safety) {
      SafetyLevel.safe => colors.safe,
      SafetyLevel.review => colors.review,
      SafetyLevel.risky => colors.risky,
    };
    final dimmed = widget.state == false;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onReview,
        child: AnimatedContainer(
          duration: context.motion.fast,
          color: _hovered ? colors.surfaceHover : Colors.transparent,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md + 2,
          ),
          child: Row(
            children: [
              SizedBox(
                width: 24,
                height: 24,
                child: Checkbox(
                  value: widget.state,
                  tristate: true,
                  onChanged: (_) => widget.onToggle(widget.state != true),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: AppRadii.mdAll,
                ),
                child:
                    node.icon != null
                        ? Image.memory(node.icon!, width: 24, height: 24)
                        : Icon(AppIcons.folder, size: 17, color: accent),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            node.title,
                            style: context.text.titleS.copyWith(
                              color:
                                  dimmed
                                      ? colors.textSecondary
                                      : colors.textPrimary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        StatusChip.safety(safety, context),
                        if (node.containsAdminItems) ...[
                          const SizedBox(width: AppSpacing.xs),
                          Tooltip(
                            message: 'Some items need an administrator',
                            child: Icon(
                              AppIcons.locked,
                              size: 13,
                              color: colors.textMuted,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      node.detail ?? node.subtitle ?? '',
                      style: context.text.bodyS.copyWith(
                        color: colors.textMuted,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                flex: 2,
                child: SizeBar(
                  fraction: widget.fractionOfLargest,
                  color: accent,
                  height: 4,
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              SizedBox(
                width: 96,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      formatBytes(node.totalBytes),
                      style: context.text.titleS.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      '${node.leafCount} item${node.leafCount == 1 ? '' : 's'}',
                      style: context.text.caption,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Icon(
                AppIcons.forward,
                size: 14,
                color: _hovered ? colors.textPrimary : colors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
