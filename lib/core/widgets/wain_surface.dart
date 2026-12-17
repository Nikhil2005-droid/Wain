import 'package:flutter/material.dart';

import '../../app/theme/wain_tokens.dart';

/// Minimal bordered surface card matching Wain's Linear/Notion-inspired UI.
class WainCard extends StatelessWidget {
  const WainCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(WainSpacing.md),
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.wainColors;
    final content = Padding(padding: padding, child: child);

    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(WainRadii.md),
        side: BorderSide(color: colors.border),
      ),
      child: onTap != null
          ? InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(WainRadii.md),
              child: content,
            )
          : content,
    );
  }
}

/// Compact pill badge for statuses, counts, and sync/offline indicators.
class WainBadge extends StatelessWidget {
  const WainBadge({super.key, required this.label, this.color, this.icon});

  final String label;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.wainColors;
    final fg = color ?? colors.textSecondary;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: WainSpacing.xs,
        vertical: 3,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(WainRadii.full),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.1,
            ),
          ),
        ],
      ),
    );
  }
}

/// Consistent page header block used across Wain feature views.
class WainPageHeader extends StatelessWidget {
  const WainPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.wainColors;
    final textTheme = Theme.of(context).textTheme;

    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: textTheme.headlineSmall),
        if (subtitle != null) ...[
          const SizedBox(height: WainSpacing.xxs),
          Text(
            subtitle!,
            style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
          ),
        ],
      ],
    );

    if (trailing == null) {
      return titleBlock;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 560) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              titleBlock,
              const SizedBox(height: WainSpacing.sm),
              trailing!,
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: titleBlock),
            const SizedBox(width: WainSpacing.md),
            trailing!,
          ],
        );
      },
    );
  }
}

/// Accessible color-swatch selector shared across Planner and Habit dialogs.
class WainColorPickerRow extends StatelessWidget {
  const WainColorPickerRow({
    super.key,
    required this.hexOptions,
    required this.selectedHex,
    required this.onSelected,
  });

  final List<String> hexOptions;
  final String selectedHex;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.wainColors;

    return Wrap(
      spacing: WainSpacing.xxs,
      children: [
        for (final hex in hexOptions)
          Semantics(
            button: true,
            selected: selectedHex == hex,
            label: 'Select color $hex',
            child: InkWell(
              onTap: () => onSelected(hex),
              borderRadius: BorderRadius.circular(WainRadii.full),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: parseHexColor(hex),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selectedHex == hex
                          ? colors.textPrimary
                          : Colors.transparent,
                      width: 2,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
