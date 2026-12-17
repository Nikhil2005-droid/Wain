import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/wain_tokens.dart';
import '../../../core/widgets/wain_surface.dart';
import '../../focus/domain/focus_logic.dart';
import '../domain/analytics_logic.dart';
import 'analytics_controller.dart';

class AnalyticsScreen extends ConsumerWidget {
  const AnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.wainColors;
    final range = ref.watch(analyticsRangeProvider);
    final summary = ref.watch(analyticsSummaryProvider);

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(WainSpacing.xl),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1040),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  WainPageHeader(
                    title: 'Analytics',
                    subtitle:
                        'Transparent, raw reconciled metrics across tasks, planner blocks, habits, and focus.',
                    trailing: SegmentedButton<AnalyticsRange>(
                      segments: const [
                        ButtonSegment(
                          value: AnalyticsRange.daily,
                          label: Text('Daily'),
                        ),
                        ButtonSegment(
                          value: AnalyticsRange.weekly,
                          label: Text('Weekly'),
                        ),
                        ButtonSegment(
                          value: AnalyticsRange.monthly,
                          label: Text('Monthly'),
                        ),
                      ],
                      selected: {range},
                      onSelectionChanged: (s) => ref
                          .read(analyticsRangeProvider.notifier)
                          .setRange(s.first),
                    ),
                  ),
                  const SizedBox(height: WainSpacing.lg),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 760 ? 4 : 2;
                      final cardWidth =
                          (constraints.maxWidth -
                              (WainSpacing.sm * (columns - 1))) /
                          columns;

                      return Wrap(
                        spacing: WainSpacing.sm,
                        runSpacing: WainSpacing.sm,
                        children: [
                          SizedBox(
                            width: cardWidth,
                            child: _MetricTile(
                              label: 'Tasks Completed',
                              value: '${summary.tasksCompleted}',
                              detail: '${summary.tasksOpen} open in backlog',
                              accent: colors.accent,
                            ),
                          ),
                          SizedBox(
                            width: cardWidth,
                            child: _MetricTile(
                              label: 'Schedule Adherence',
                              value:
                                  '${summary.scheduleAdherencePercent.round()}%',
                              detail:
                                  '${summary.blocksCompleted}/${summary.blocksEvaluated} blocks done',
                              accent: colors.success,
                            ),
                          ),
                          SizedBox(
                            width: cardWidth,
                            child: _MetricTile(
                              label: 'Focus Time',
                              value: formatDurationSummary(
                                summary.focusMinutes * 60,
                              ),
                              detail:
                                  '${summary.focusSessionsCount} completed session(s)',
                              accent: colors.accent,
                            ),
                          ),
                          SizedBox(
                            width: cardWidth,
                            child: _MetricTile(
                              label: 'Habit Consistency',
                              value:
                                  '${summary.habitConsistencyPercent.round()}%',
                              detail:
                                  '${summary.habitCheckInsCompleted} check-ins in range',
                              accent: colors.success,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: WainSpacing.lg),
                  WainCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: WainSpacing.sm,
                          runSpacing: WainSpacing.xs,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'Planned vs. Actual Minutes',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                WainBadge(
                                  label: 'Planned: ${summary.plannedMinutes}m',
                                ),
                                const SizedBox(width: WainSpacing.xs),
                                WainBadge(
                                  label: 'Actual: ${summary.actualMinutes}m',
                                  color: colors.accent,
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: WainSpacing.md),
                        SizedBox(
                          height: 220,
                          child: _PlannedVsActualChart(
                            buckets: summary.dailyBuckets,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: WainSpacing.md),
                  WainCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Time Distribution by Project & Source',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: WainSpacing.sm),
                        if (summary.timeDistribution.isEmpty)
                          Text(
                            'Complete a Focus session or Planner block to see time distribution.',
                            style: Theme.of(context).textTheme.bodySmall,
                          )
                        else
                          for (final item in summary.timeDistribution) ...[
                            Padding(
                              padding: const EdgeInsets.only(
                                bottom: WainSpacing.xs,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: parseHexColor(item.colorHex),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: WainSpacing.sm),
                                  Expanded(
                                    child: Text(
                                      item.label,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodyMedium,
                                    ),
                                  ),
                                  Text(
                                    formatDurationSummary(item.minutes * 60),
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w600,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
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
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.detail,
    required this.accent,
  });

  final String label;
  final String value;
  final String detail;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return WainCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: WainSpacing.xs),
          Text(
            value,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: accent,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(detail, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _PlannedVsActualChart extends StatelessWidget {
  const _PlannedVsActualChart({required this.buckets});

  final List<DailyAnalyticsBucket> buckets;

  @override
  Widget build(BuildContext context) {
    final colors = context.wainColors;
    var maxVal = 60.0;
    for (final b in buckets) {
      if (b.plannedMinutes > maxVal) maxVal = b.plannedMinutes.toDouble();
      if (b.actualMinutes > maxVal) maxVal = b.actualMinutes.toDouble();
    }

    return BarChart(
      BarChartData(
        maxY: maxVal * 1.15,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) =>
              FlLine(color: colors.border, strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 40,
              getTitlesWidget: (val, _) => Text(
                '${val.round()}m',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (val, _) {
                final idx = val.toInt();
                if (idx < 0 || idx >= buckets.length) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    buckets[idx].label,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                );
              },
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < buckets.length; i++)
            BarChartGroupData(
              x: i,
              barsSpace: 4,
              barRods: [
                BarChartRodData(
                  toY: buckets[i].plannedMinutes.toDouble(),
                  width: 10,
                  borderRadius: BorderRadius.circular(3),
                  color: colors.borderStrong,
                ),
                BarChartRodData(
                  toY: buckets[i].actualMinutes.toDouble(),
                  width: 10,
                  borderRadius: BorderRadius.circular(3),
                  color: colors.accent,
                ),
              ],
            ),
        ],
      ),
    );
  }
}
