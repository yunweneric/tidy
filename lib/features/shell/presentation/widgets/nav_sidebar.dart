import 'package:flutter/material.dart';
import 'package:tidy/core/design/design.dart';
import 'package:tidy/core/platform/system_bridge.dart';
import 'package:tidy/core/widgets/brand_mark.dart';
import 'package:tidy/core/widgets/permission_banner.dart';
import 'package:tidy/features/shell/domain/app_destination.dart';
import 'package:tidy/features/shell/presentation/widgets/rail_sections.dart';
import 'package:tidy/features/shell/presentation/widgets/sidebar_nav_item.dart';
import 'package:tidy/features/shell/presentation/widgets/storage_summary.dart';
import 'package:tidy/features/shell/presentation/widgets/update_chip.dart';

/// The app's permanent left rail.
class NavSidebar extends StatelessWidget {
  const NavSidebar({
    super.key,
    required this.current,
    required this.onSelect,
    required this.disk,
    this.badges = const {},
    this.reclaimableBytes = 0,
    this.fullDiskAccessGranted,
    this.onGrantAccess,
    this.onReclaim,
  });

  final AppDestination current;
  final ValueChanged<AppDestination> onSelect;
  final DiskUsage disk;

  /// Per-destination trailing text, e.g. reclaimable size on Cleanup.
  final Map<AppDestination, String> badges;

  final int reclaimableBytes;

  /// Null while the probe is still running.
  final bool? fullDiskAccessGranted;

  final VoidCallback? onGrantAccess;
  final VoidCallback? onReclaim;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final layout = context.layout;
    final sections = railSections();

    return Container(
      width: layout.sidebarWidth,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors.sidebarGradient,
        ),
        border: Border(right: BorderSide(color: colors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _BrandBlock(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              children: [
                for (final section in sections) ...[
                  if (section.title != null)
                    _SectionLabel(
                      label: section.title!,
                      // Everything under this heading opens onto a roadmap
                      // rather than a working page — said once, here, instead
                      // of after each click.
                      badge:
                          section.members.every((d) => d.group == NavGroup.soon)
                              ? 'SOON'
                              : null,
                    ),
                  for (final destination in section.members)
                    _item(context, destination),
                ],
              ],
            ),
          ),
          Divider(height: 1, color: colors.border),
          SizedBox(height: layout.short ? AppSpacing.sm : AppSpacing.md),
          StorageSummary(
            disk: disk,
            reclaimableBytes: reclaimableBytes,
            onPressed: onReclaim,
          ),
          if (fullDiskAccessGranted == false && onGrantAccess != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.sm,
                AppSpacing.xs,
                AppSpacing.sm,
                0,
              ),
              child: PermissionBanner(
                compact: true,
                onOpenSettings: onGrantAccess!,
              ),
            ),
          const SizedBox(height: AppSpacing.xs),
          // Above Settings rather than inside the footer group: it is a
          // prompt, not a destination, and the row it sits on top of is where
          // the rest of the update controls are.
          const SidebarUpdateChip(),
          for (final destination in AppDestination.of(NavGroup.footer))
            _item(context, destination),
          SizedBox(height: layout.short ? AppSpacing.sm : AppSpacing.md),
        ],
      ),
    );
  }

  Widget _item(BuildContext context, AppDestination destination) =>
      SidebarNavItem(
        icon: destination.icon,
        label: destination.label,
        active: destination == current,
        badge: badges[destination],
        badgeColor: context.colors.safe,
        onTap: () => onSelect(destination),
      );
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label, this.badge});

  final String label;

  /// An optional pill beside the heading, for a group whose rows all share
  /// something the rows themselves do not say — currently only SOON.
  ///
  /// On the heading rather than on every row: six identical badges down the
  /// rail is noise, and the thing being labelled is the group.
  final String? badge;

  @override
  Widget build(BuildContext context) {
    return Padding(
      // Lined up with the row labels' icons, with more room above than below
      // so each heading reads as belonging to the rows under it.
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg + AppSpacing.xs,
        AppSpacing.md + 2,
        AppSpacing.lg,
        AppSpacing.xs,
      ),
      child: Row(
        children: [
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: context.text.caption.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          if (badge != null) ...[
            const SizedBox(width: AppSpacing.sm),
            _SoonBadge(label: badge!),
          ],
        ],
      ),
    );
  }
}

/// The SOON pill.
///
/// Not [AppPill]: that one is sized for body text in a page, and at the rail's
/// overline size it would be taller than the heading it sits beside. Muted
/// accent rather than a warning colour — unbuilt is a statement of fact, not a
/// problem the user has to deal with.
class _SoonBadge extends StatelessWidget {
  const _SoonBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 1,
      ),
      decoration: BoxDecoration(
        color: colors.accentMuted,
        borderRadius: AppRadii.pillAll,
      ),
      child: Text(
        label,
        style: context.text.overline.copyWith(
          color: colors.accent,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _BrandBlock extends StatelessWidget {
  const _BrandBlock();

  @override
  Widget build(BuildContext context) {
    final layout = context.layout;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg + AppSpacing.xs,
        AppSpacing.titleBar + AppSpacing.sm,
        AppSpacing.lg,
        layout.short ? AppSpacing.sm : AppSpacing.md,
      ),
      child: Row(
        children: [
          // The app icon itself, not a stand-in for it, so the rail shows the
          // same mark the user clicked in the Dock.
          const BrandMark(size: 22),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              Brand.name,
              overflow: TextOverflow.ellipsis,
              style: context.text.titleS.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -0.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
