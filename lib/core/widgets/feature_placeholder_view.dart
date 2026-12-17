import 'package:flutter/material.dart';

import '../../app/theme/wain_tokens.dart';
import 'wain_surface.dart';

/// Shared M1 scaffold body for feature tabs prior to milestone implementation.
class FeaturePlaceholderView extends StatelessWidget {
  const FeaturePlaceholderView({
    super.key,
    required this.title,
    required this.subtitle,
    required this.milestoneTag,
    required this.plannedCapabilities,
    this.headerTrailing,
  });

  final String title;
  final String subtitle;
  final String milestoneTag;
  final List<String> plannedCapabilities;
  final Widget? headerTrailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.wainColors;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(WainSpacing.xl),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              WainPageHeader(
                title: title,
                subtitle: subtitle,
                trailing:
                    headerTrailing ??
                    WainBadge(
                      label: milestoneTag,
                      color: colors.accent,
                      icon: Icons.flag_outlined,
                    ),
              ),
              const SizedBox(height: WainSpacing.lg),
              WainCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Planned in $milestoneTag',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: WainSpacing.sm),
                    for (final item in plannedCapabilities) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: WainSpacing.xs),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.circle, size: 6, color: colors.accent),
                            const SizedBox(width: WainSpacing.sm),
                            Expanded(
                              child: Text(
                                item,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
