import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:provider/provider.dart';
import 'package:streak/core/i18n/date_labels.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/data/habit_note.dart';
import 'package:streak/features/habits/state/notes_controller.dart';
import 'package:streak/features/habits/widgets/day_marks.dart';
import 'package:streak/features/habits/widgets/habit_heatmap.dart';
import 'package:streak/features/habits/widgets/note_widgets.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:streak/core/extensions/color_extensions.dart';

class ActivityCalendar extends StatefulWidget {
  const ActivityCalendar({
    super.key,
    required this.habit,
    required this.onToggle,
    this.onLongPress,
    this.onMonth,
    this.showNotes = false,
  });

  final Habit habit;
  final void Function(DateTime date) onToggle;
  final void Function(DateTime date)? onLongPress;
  final ValueChanged<DateTime>? onMonth;
  final bool showNotes;

  @override
  State<ActivityCalendar> createState() => _ActivityCalendarState();
}

class _ActivityCalendarState extends State<ActivityCalendar> {
  DateTime get _today => AppClock.now();
  late DateTime _month = DateTime(_today.year, _today.month, 1);

  int _weeksFor(int weekStart) {
    final first = DateTime(_month.year, _month.month, 1);
    final offset = first.epochDay - first.startOfWeek(weekStart).epochDay;
    final length = DateTime(_month.year, _month.month + 1, 0).day;
    return ((offset + length) / 7).ceil();
  }

  List<DateTime> _daysFor(int weekStart, int weeks) {
    final first = DateTime(_month.year, _month.month, 1);
    final start = first.startOfWeek(weekStart);
    return List.generate(weeks * 7, (i) => start.addDays(i));
  }

  bool _isCurrentMonth(DateTime d) =>
      d.month == _month.month && d.year == _month.year;

  bool _isToday(DateTime d) =>
      d.year == _today.year && d.month == _today.month && d.day == _today.day;

  void _shift(int by) {
    setState(() => _month = DateTime(_month.year, _month.month + by, 1));
    widget.onMonth?.call(_month);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final habit = widget.habit;
    final atCurrent = _isCurrentMonth(AppClock.now());
    final weekStart = context.watch<SettingsController>().weekStart;
    final weeks = _weeksFor(weekStart);
    final days = _daysFor(weekStart, weeks);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                  _month.year == _today.year
                      ? DateFormat('MMMM', Localizations.localeOf(context).toString())
                          .format(_month)
                      : DateFormat('MMMM yyyy', Localizations.localeOf(context).toString())
                          .format(_month),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurface,
                  ),
                  ),
                ),
                Row(
                  children: [
                    IconButton(
                      onPressed: () => _shift(-1),
                      icon: const Icon(LucideIcons.chevronLeft),
                    ),
                    IconButton(
                      onPressed: atCurrent ? null : () => _shift(1),
                      icon: Icon(
                        LucideIcons.chevronRight,
                        color: atCurrent ? context.tokens.muted : null,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: WeekdayLabels.shortFrom(
                      Localizations.localeOf(context).languageCode, weekStart)
                  .map((d) => Expanded(
                        child: Text(
                          d,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: context.tokens.muted,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 8),
            for (var week = 0; week < weeks; week++)
              Padding(
                padding: EdgeInsets.only(bottom: week == weeks - 1 ? 0 : 4),
                child: Row(
                  children: [
                    for (var day = 0; day < 7; day++)
                      Expanded(
                        child: _CalendarCell(
                          date: days[week * 7 + day],
                          habit: habit,
                          isCurrentMonth:
                              _isCurrentMonth(days[week * 7 + day]),
                          isToday: _isToday(days[week * 7 + day]),
                          onToggle: widget.onToggle,
                          onLongPress: widget.onLongPress,
                          showNotes: widget.showNotes,
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CalendarCell extends StatelessWidget {
  const _CalendarCell({
    required this.date,
    required this.habit,
    required this.isCurrentMonth,
    required this.isToday,
    required this.onToggle,
    required this.onLongPress,
    required this.showNotes,
  });

  final DateTime date;
  final Habit habit;
  final bool isCurrentMonth;
  final bool isToday;
  final void Function(DateTime date) onToggle;
  final void Function(DateTime date)? onLongPress;
  final bool showNotes;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final negative = habit.kind == HabitKind.negative;
    final ratioFill = habit.kind == HabitKind.quantitative || habit.hasSubsteps;
    final future = date.isAfter(AppClock.now());
    final beforeCreation = date.atMidnight.isBefore(habit.startedAt);
    final outOfScope = future || beforeCreation;
    final completed = habit.isCompletedOn(date);
    final relapsed = !completed &&
        !outOfScope &&
        (negative || (habit.capsAmount && (habit.completions[date.dayKey]?.count ?? 0) > 0));
    final paused = isCurrentMonth && !outOfScope && habit.isNeutralOn(date);
    final mark = isCurrentMonth && !beforeCreation ? dayMarkOf(habit, date) : null;
    final tappable = isCurrentMonth && !future;
    final danger = context.tokens.danger;
    final count = future ? 0.0 : (habit.completions[date.dayKey]?.count ?? 0);
    final quantity = habit.kind == HabitKind.quantitative;

    final Color? fillColor;
    if (mark != null) {
      fillColor = Colors.transparent;
    } else if (paused) {
      fillColor = context.tokens.info.withValues(alpha: 0.5);
    } else if (isCurrentMonth && relapsed) {
      fillColor = danger;
    } else if (isCurrentMonth && negative && !outOfScope) {
      fillColor = habit.color.shownIn(context).withValues(alpha: 0.24);
    } else if (isCurrentMonth && ratioFill && count > 0) {
      final ratio = (count / habit.fillTargetOn(date)).clamp(0.25, 1.0);
      fillColor = Color.lerp(
        habit.color.shownIn(context).withValues(alpha: 0.4),
        habit.progressOn(date, count).solidColor(habit.color.shownIn(context)),
        ratio,
      );
    } else if (isCurrentMonth && habit.emptyDoneAt(date.epochDay)) {
      fillColor = habit.color.shownIn(context).withValues(alpha: 0.24);
    } else if (isCurrentMonth && !negative && !ratioFill && completed) {
      fillColor = habit.color.shownIn(context);
    } else if (isCurrentMonth && !outOfScope && habit.isCoveredOn(date)) {
      fillColor = habit.color.shownIn(context).withValues(alpha: 0.22);
    } else {
      fillColor = null;
    }
    final filledStrong = isCurrentMonth &&
        !paused &&
        (relapsed ||
            (!negative && !ratioFill && completed) ||
            (ratioFill && count > 0));

    final Color textColor;
    if (mark != null) {
      textColor = mark.ink(context);
    } else if (filledStrong) {
      textColor = (relapsed ? danger : habit.color.shownIn(context)).computeLuminance() > 0.48
          ? Colors.black
          : Colors.white;
    } else if (!isCurrentMonth) {
      textColor = context.tokens.muted.withValues(alpha: 0.3);
    } else if (future) {
      textColor = context.tokens.muted.withValues(alpha: 0.5);
    } else {
      textColor = scheme.onSurface;
    }

    final pinned = mark == null &&
        !context.watch<SettingsController>().isMinimalStyle;
    final types = !showNotes || !isCurrentMonth
        ? const <NoteType>{}
        : context.watch<NotesController>().typesFor(habit.id, date.dayKey);

    return Padding(
      padding: const EdgeInsets.all(2),
      child: Semantics(
        button: tappable,
        label: isCurrentMonth ? heatmapDayLabel(context, habit, date) : null,
        excludeSemantics: isCurrentMonth,
        onTap: tappable ? () => onToggle(date) : null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: tappable ? () => onToggle(date) : null,
          onLongPress: isCurrentMonth && onLongPress != null
              ? () => onLongPress!(date)
              : null,
          child: DayMarkTile(
            mark: mark,
            radius: 10,
            child: AnimatedContainer(
            duration: const Duration(milliseconds: 280),
            height: quantity ? 44 : 38,
            decoration: BoxDecoration(
              color: fillColor ??
                  (isToday ? scheme.surfaceContainerHighest : Colors.transparent),
              borderRadius: BorderRadius.circular(10),
              border: isToday && !filledStrong
                  ? Border.all(color: habit.color.shownIn(context).withValues(alpha: 0.5))
                  : null,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
            LayoutBuilder(
              builder: (context, box) => FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(
              width: box.maxWidth,
              child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${date.day}',
                  style: TextStyle(color: textColor, fontWeight: FontWeight.w600),
                ),
                if (mark != null)
                  mark.glyph(context, 12),
                if (quantity && isCurrentMonth && count > 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        habit.amountText(count),
                        maxLines: 1,
                        style: TextStyle(
                          color: textColor.withValues(alpha: 0.85),
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          height: 1.1,
                        ),
                      ),
                    ),
                  ),
                if (types.isNotEmpty && !pinned) ...[
                  const SizedBox(height: 2),
                  NoteDots(types: types, size: 4),
                ],
              ],
              ),
              ),
              ),
            ),
            if (types.isNotEmpty && pinned)
              Positioned(
                bottom: quantity ? 2 : 4,
                child: NoteDots(types: types, size: 4),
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
