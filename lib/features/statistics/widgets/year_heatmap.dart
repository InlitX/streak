import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:provider/provider.dart';
import 'package:streak/features/habits/widgets/habit_heatmap.dart';
import 'package:streak/features/settings/state/settings_controller.dart';

const _gap = 3.0;

class YearHeatmap extends StatefulWidget {
  const YearHeatmap({
    super.key,
    required this.year,
    required this.color,
    this.dailyCounts = const {},
    this.maxCount = 1,
    this.habit,
    this.express = false,
  });

  final int year;
  final Map<String, int> dailyCounts;
  final int maxCount;
  final Color color;
  final Habit? habit;
  final bool express;

  @override
  State<YearHeatmap> createState() => _YearHeatmapState();
}

class _YearHeatmapState extends State<YearHeatmap> {
  final _scroll = ScrollController();

  double get _cell => widget.express ? 15 : 12;

  double get _step => _cell + _gap;

  bool _rollingFor(bool on) => on && widget.year == AppClock.now().year;

  bool get _wholeHistory =>
      widget.habit != null && widget.year == AppClock.now().year;

  DateTime _startFrom(bool rolling, int weekStart) {
    final habit = widget.habit;
    if (rolling) {
      final recent = AppClock.today()
          .startOfWeek(weekStart)
          .addDays(-(7 * 52));
      if (!_wholeHistory) return recent;
      final first = habit!.startedAt.startOfWeek(weekStart);
      final floor = recent.addDays(-7 * 467);
      if (!first.isBefore(recent)) return recent;
      return first.isBefore(floor) ? floor : first;
    }
    final firstYear = _wholeHistory
        ? habit!.startedAt.year.clamp(widget.year - 9, widget.year)
        : widget.year;
    return DateTime(firstYear, 1, 1).startOfWeek(weekStart);
  }

  @override
  void initState() {
    super.initState();
    _focusToday();
  }

  @override
  void didUpdateWidget(YearHeatmap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.year != oldWidget.year) _focusToday();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _focusToday() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final position = _scroll.position;
      final today = AppClock.today();
      final settings = context.read<SettingsController>();
      final rolling = _rollingFor(settings.heatmapRolling);
      final target = today.year != widget.year && !rolling
          ? 0.0
          : ((today.epochDay - _startFrom(rolling, settings.weekStart).epochDay) ~/ 7) * _step +
                _cell / 2 -
                position.viewportDimension / 2;
      position.jumpTo(
        target.clamp(position.minScrollExtent, position.maxScrollExtent),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final today = AppClock.today();
    final settings = context.watch<SettingsController>();
    final rolling = _rollingFor(settings.heatmapRolling);
    final start = _startFrom(rolling, settings.weekStart);
    final lastOfYear = DateTime(widget.year, 12, 31);
    final columns = rolling
        ? (today.startOfWeek(settings.weekStart).epochDay - start.epochDay) ~/ 7 + 1
        : (lastOfYear.epochDay - start.epochDay) ~/ 7 + 1;
    final empty = context.colors.surfaceContainerHighest;
    final max = widget.maxCount <= 0 ? 1 : widget.maxCount;
    final locale = Localizations.localeOf(context).languageCode;

    Color cellColor(DateTime date) {
      if (!rolling && (date.year > widget.year || (!_wholeHistory && date.year != widget.year))) {
        return Colors.transparent;
      }
      final habit = widget.habit;
      if (habit != null) return heatmapCellColor(context, habit, date);
      if (date.isAfter(today)) return empty.withValues(alpha: 0.4);
      final count = widget.dailyCounts[date.dayKey] ?? 0;
      if (count <= 0) return empty;
      final ratio = (count / max).clamp(0.25, 1.0);
      return Color.lerp(widget.color.withValues(alpha: 0.35), widget.color, ratio)!;
    }

    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: box.maxWidth),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: List.generate(columns, (col) {
              final colDate = start.addDays(col * 7);
              final prevDate = start.addDays((col - 1) * 7);
                      final isNewMonth = (rolling || _wholeHistory || colDate.year == widget.year) &&
                  (col == 0 || colDate.month != prevDate.month);
              return Padding(
                padding: const EdgeInsets.only(right: _gap),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: MediaQuery.textScalerOf(context)
                          .clamp(maxScaleFactor: 1.2)
                          .scale(14),
                      width: _cell,
                      child: isNewMonth
                          ? OverflowBox(
                              maxWidth: 40,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                (_wholeHistory && colDate.month == 1
                                    ? DateFormat('MMM yy', locale)
                                    : DateFormat.MMM(locale))
                                    .format(colDate),
                                textScaler: MediaQuery.textScalerOf(context)
                                    .clamp(maxScaleFactor: 1.2),
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: context.tokens.muted,
                                ),
                              ),
                            )
                          : null,
                    ),
                    for (var row = 0; row < 7; row++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: _gap),
                        child: Container(
                          width: _cell,
                          height: _cell,
                          decoration: BoxDecoration(
                            color: cellColor(
                              start.addDays(col * 7 + row),
                            ),
                            borderRadius: BorderRadius.circular(
                              widget.express ? 4 : 3,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
