import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/i18n/date_labels.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/widgets/period_nav.dart';
import 'package:streak/core/utils/amount_format.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/data/quant_stats.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:streak/features/statistics/widgets/stat_charts.dart';
import 'package:streak/core/extensions/color_extensions.dart';

String amountWithUnit(Habit habit, double value) =>
    habit.isTimeAmount || habit.unitLabel.isEmpty
        ? habit.amountText(value)
        : '${formatAmount(value)} ${habit.unitLabel}';

class QuantRangeBars extends StatelessWidget {
  const QuantRangeBars({
    super.key,
    required this.habit,
    required this.stats,
    required this.range,
    this.height = 150,
  });

  final Habit habit;
  final QuantStats stats;
  final QuantRange range;
  final double height;

  double get _barWidth => switch (range) {
    QuantRange.week => 14,
    QuantRange.month => 5,
    QuantRange.year => 11,
  };

  String _label(BuildContext context, int index) {
    if (index < 0 || index >= stats.buckets.length) return '';
    final locale = Localizations.localeOf(context);
    switch (range) {
      case QuantRange.week:
        return WeekdayLabels.narrowFrom(
          locale.languageCode,
          context.read<SettingsController>().weekStart,
        )[index];
      case QuantRange.month:
        final day = index + 1;
        return day == 1 || day % 5 == 0 ? '$day' : '';
      case QuantRange.year:
        return index.isEven
            ? DateFormat.MMM(locale.toString()).format(stats.buckets[index])
            : '';
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueBars(
      key: ValueKey(range),
      values: stats.series,
      color: habit.color.shownIn(context),
      height: height,
      barWidth: _barWidth,
      goal: range == QuantRange.year || !habit.hasGoal ? null : habit.perDayTarget,
      label: (index) => _label(context, index),
      tooltip: (value) => amountWithUnit(habit, value),
      axisFormat: (value) => habit.amountText(value),
    );
  }
}

class QuantRangePager extends StatefulWidget {
  const QuantRangePager({super.key, required this.habit, required this.range});

  final Habit habit;
  final QuantRange range;

  @override
  State<QuantRangePager> createState() => _QuantRangePagerState();
}

class _QuantRangePagerState extends State<QuantRangePager> {
  int _offset = 0;

  @override
  void didUpdateWidget(QuantRangePager oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.range != widget.range ||
        oldWidget.habit.id != widget.habit.id) {
      _offset = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final habit = widget.habit;
    final range = widget.range;
    final now = AppClock.now();
    final weekStart = context.watch<SettingsController>().weekStart;
    final oldest = QuantStats.oldestOffset(
      habit: habit,
      range: range,
      now: now,
      weekStart: weekStart,
    );
    final offset = _offset < oldest ? oldest : _offset;
    QuantStats statsAt(int offset) => QuantStats.compute(
      habit: habit,
      range: range,
      now: now,
      weekStart: weekStart,
      offset: offset,
    );
    final stats = statsAt(offset);
    void go(int value) => setState(() => _offset = value);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PeriodBar(
          label: periodLabel(
            context,
            PeriodKind.values[range.index],
            offset,
            stats.buckets.first,
          ),
          summary:
              '${context.l10n.total}  ·  ${amountWithUnit(habit, stats.rangeTotal)}',
          offset: offset,
          oldest: oldest,
          onOffset: go,
          accent: habit.color.shownIn(context),
        ),
        const SizedBox(height: 14),
        PeriodSwipe(
          key: ValueKey((habit.id, range)),
          offset: offset,
          oldest: oldest,
          onOffset: go,
          builder: (shown) => QuantRangeBars(
            habit: habit,
            stats: shown == offset ? stats : statsAt(shown),
            range: range,
          ),
        ),
      ],
    );
  }
}
