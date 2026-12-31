import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:streak/core/extensions/color_extensions.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/widgets/sheet_type.dart';
import 'package:streak/features/habits/data/habit.dart';

const _shown = 20;

List<StreakRun> longestRuns(Habit habit) {
  final runs = [...habit.streakRuns]..sort((a, b) {
      final byLength = b.length.compareTo(a.length);
      return byLength != 0 ? byLength : b.to.compareTo(a.to);
    });
  return runs.take(_shown).toList();
}

String _length(BuildContext context, Habit habit, int value) =>
    habit.kind == HabitKind.negative
        ? context.l10n.count_days(value)
        : switch (habit.interval) {
            HabitInterval.weekly => context.l10n.count_weeks(value),
            HabitInterval.monthly => context.l10n.count_months(value),
            _ => context.l10n.count_days(value),
          };

String _dates(BuildContext context, StreakRun run) {
  final locale = context.l10n.localeName;
  final whole = DateFormat.yMMMd(locale);
  if (run.from.isSameDay(run.to)) return whole.format(run.from);
  final first = run.from.year == run.to.year ? DateFormat.MMMd(locale) : whole;
  return '${first.format(run.from)}  -  ${whole.format(run.to)}';
}

Future<void> showStreakHistory(BuildContext context, Habit habit) {
  final runs = longestRuns(habit);
  final newest = habit.streakRuns.lastOrNull;
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: runs.length < 5 ? 0.5 : 0.7,
      maxChildSize: 0.94,
      builder: (inner, controller) => ListView.separated(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        itemCount: runs.length + 1,
        separatorBuilder: (_, i) => SizedBox(height: i == 0 ? 14 : 16),
        itemBuilder: (row, i) => i == 0
            ? SheetTitle(
                row.l10n.streak_history,
                subtitle: row.l10n.streak_history_sub,
              )
            : _Run(
                habit: habit,
                run: runs[i - 1],
                share: runs[i - 1].length / runs.first.length,
                current: habit.currentStreak > 0 && runs[i - 1] == newest,
              ),
      ),
    ),
  );
}

class _Run extends StatelessWidget {
  const _Run({
    required this.habit,
    required this.run,
    required this.share,
    required this.current,
  });

  final Habit habit;
  final StreakRun run;
  final double share;
  final bool current;

  @override
  Widget build(BuildContext context) {
    final color = habit.color.shownIn(context);
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _length(context, habit, run.length),
                  style: sheetHeadingStyle(context, size: 16),
                ),
              ),
              if (current)
                Text(
                  context.l10n.current,
                  style: sheetLabelStyle(context, size: 12, color: color),
                ),
            ],
          ),
          const SizedBox(height: 2),
          Text(_dates(context, run), style: sheetBodyStyle(context, size: 13)),
          const SizedBox(height: 8),
          FractionallySizedBox(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: share.clamp(0.03, 1),
            child: Container(
              height: 6,
              decoration: BoxDecoration(
                color: color.withValues(alpha: share == 1 ? 1 : 0.5),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
