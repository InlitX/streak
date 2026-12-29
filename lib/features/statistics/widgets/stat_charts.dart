import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/i18n/date_labels.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:streak/features/statistics/widgets/stat_axis.dart';
import 'package:streak/features/statistics/widgets/stat_kit.dart';

class WeekdayBars extends StatelessWidget {
  const WeekdayBars({
    super.key,
    required this.values,
    required this.color,
    this.height = 150,
    this.format,
  });

  final List<int> values;
  final Color color;
  final double height;
  final String Function(double value)? format;

  @override
  Widget build(BuildContext context) {
    final weekStart = context.watch<SettingsController>().weekStart;
    final labels = WeekdayLabels.narrowFrom(
      Localizations.localeOf(context).languageCode,
      weekStart,
    );
    return ValueBars(
      values: [
        for (var i = 0; i < 7; i++) values[(weekStart - 1 + i) % 7].toDouble(),
      ],
      color: color,
      height: height,
      label: (index) => labels[index % 7],
      tooltip: format ?? (value) => '${value.round()}',
    );
  }
}

class ValueBars extends StatelessWidget {
  const ValueBars({
    super.key,
    required this.values,
    required this.color,
    required this.label,
    required this.tooltip,
    this.axisFormat,
    this.height = 150,
    this.barWidth = 12,
    this.goal,
    this.average,
    this.stacks,
    this.selected,
    this.onSelect,
  });

  final List<double> values;
  final List<List<(double, Color)>>? stacks;
  final int? selected;
  final ValueChanged<int>? onSelect;
  final Color color;
  final String Function(int index) label;
  final String Function(double value) tooltip;
  final String Function(double value)? axisFormat;
  final double height;
  final double barWidth;
  final double? goal;
  final double? average;

  List<BarChartRodStackItem> _stack(int index) {
    final pieces = stacks;
    if (pieces == null || index >= pieces.length) return const [];
    var from = 0.0;
    return [
      for (final (value, tint) in pieces[index])
        BarChartRodStackItem(from, from += value, tint),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final goal = this.goal;
    final maxV = values.isEmpty ? 0.0 : values.reduce((a, b) => a > b ? a : b);
    final ceiling = goal == null || goal < maxV ? maxV : goal;
    final scale = axisScale(
      ceiling,
      lines: 3,
      headroom: 0.12,
      whole: axisFormat == null && values.every((v) => v == v.roundToDouble()),
    );
    final maxY = scale.maxY;

    return SizedBox(
      height: height,
      child: BarChart(
        BarChartData(
          alignment: BarChartAlignment.spaceAround,
          maxY: maxY,
          gridData: axisGrid(context, scale.step, top: scale.top),
          borderData: FlBorderData(show: false),
          extraLinesData: ExtraLinesData(
            horizontalLines: [
              if (goal != null && goal > 0)
                HorizontalLine(
                  y: goal,
                  color: context.tokens.muted.withValues(alpha: 0.55),
                  strokeWidth: 1,
                  dashArray: const [4, 4],
                  label: HorizontalLineLabel(
                    show: true,
                    alignment: Alignment.topRight,
                    padding: const EdgeInsets.only(bottom: 2, right: 2),
                    style: statLabel(context),
                    labelResolver: (_) => tooltip(goal),
                  ),
                ),
              if (average case final mean? when mean > 0)
                HorizontalLine(
                  y: mean,
                  color: context.tokens.muted.withValues(alpha: 0.55),
                  strokeWidth: 1,
                  dashArray: const [4, 4],
                  label: HorizontalLineLabel(
                    show: true,
                    alignment: Alignment.topRight,
                    padding: const EdgeInsets.only(bottom: 2, right: 2),
                    style: statLabel(context),
                    labelResolver: (_) =>
                        '${context.l10n.average_short} ${tooltip(mean)}',
                  ),
                ),
            ],
          ),
          barTouchData: BarTouchData(
            touchCallback: onSelect == null
                ? null
                : (event, response) {
                    final spot = response?.spot;
                    if (event is FlTapUpEvent && spot != null) {
                      onSelect!(spot.touchedBarGroupIndex);
                    }
                  },
            touchTooltipData: BarTouchTooltipData(
              getTooltipColor: (_) => context.colors.surfaceContainerHighest,
              getTooltipItem: (group, _, rod, __) => BarTooltipItem(
                tooltip(rod.toY),
                TextStyle(
                  color: context.colors.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          titlesData: FlTitlesData(
            leftTitles: axisLeftTitles(
              context,
              interval: scale.step,
              top: scale.top,
              format: axisFormat ?? tooltip,
            ),
            rightTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            topTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 26,
                getTitlesWidget: (value, _) => Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    label(value.toInt()),
                    textScaler: axisTextScaler(context),
                    style: TextStyle(
                      color: context.tokens.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
          barGroups: [
            for (var i = 0; i < values.length; i++)
              BarChartGroupData(
                x: i,
                barRods: [
                  BarChartRodData(
                    toY: values[i],
                    color: selected == null || selected == i
                        ? color
                        : color.withValues(alpha: 0.4),
                    rodStackItems: _stack(i),
                    width: barWidth,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(barWidth / 2),
                    ),
                    backDrawRodData: BackgroundBarChartRodData(
                      show: true,
                      toY: maxY,
                      color: context.colors.surfaceContainerHighest
                          .withValues(alpha: 0.22),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class HabitRanking extends StatefulWidget {
  const HabitRanking({super.key, required this.entries, this.format});

  final List<({String name, Color color, int count})> entries;
  final String Function(int value)? format;

  @override
  State<HabitRanking> createState() => _HabitRankingState();
}

class _HabitRankingState extends State<HabitRanking>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _step(int index) {
    final start = (index * 0.11).clamp(0.0, 0.5);
    return Curves.easeOutCubic.transform(
      ((_controller.value - start) / 0.5).clamp(0.0, 1.0),
    );
  }

  @override
  Widget build(BuildContext context) {
    final entries = widget.entries;
    final format = widget.format;
    if (entries.isEmpty) return const SizedBox.shrink();
    final max = entries.map((e) => e.count).reduce((a, b) => a > b ? a : b);

    return Column(
      children: [
        for (var i = 0; i < entries.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                SizedBox(
                  width: 92,
                  child: Text(
                    entries[i].name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: context.colors.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) => AnimatedBuilder(
                      animation: _controller,
                      builder: (context, _) {
                        final t = _step(i);
                        final share = max == 0 ? 0.0 : entries[i].count / max;
                        return Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            height: 10,
                            width: (box.maxWidth * share * t)
                                .clamp(4, box.maxWidth),
                            decoration: BoxDecoration(
                              color: entries[i].color,
                              borderRadius: BorderRadius.circular(5),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: format == null ? 34 : 58,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: format == null
                        ? AnimatedStatNumber(
                            value: '${entries[i].count}',
                            style: statNumber(context, 14),
                          )
                        : Text(
                            format(entries[i].count),
                            style: statNumber(context, 13),
                          ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
