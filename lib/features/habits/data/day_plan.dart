import 'package:flutter/foundation.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/todos/data/todo.dart';

@immutable
class DaySlot {
  const DaySlot({
    required this.start,
    required this.end,
    this.habit,
    this.todo,
  });

  final int start;
  final int end;
  final Habit? habit;
  final Todo? todo;

  bool get isGap => habit == null && todo == null;

  int get minutes => end - start;
}

@immutable
class DayPlan {
  const DayPlan({required this.slots, required this.anytime});

  final List<DaySlot> slots;
  final List<Habit> anytime;

  bool get isEmpty => slots.isEmpty && anytime.isEmpty;

  Iterable<Habit> get planned =>
      slots.where((s) => s.habit != null).map((s) => s.habit!);

  static bool isDueOn(Habit habit, DateTime day) =>
      !habit.isArchived &&
      habit.kind != HabitKind.negative &&
      !day.atMidnight.isBefore(habit.startedAt) &&
      habit.isExpectedOn(day) &&
      !habit.isPausedOn(day) &&
      !(day.isAfter(AppClock.today()) &&
          habit.vacations.any((v) => v.isOngoing)) &&
      !habit.isDoneAheadOn(day);

  static int _freeFrom(DaySlot slot, DateTime day) {
    final doneAt = slot.todo?.doneAt;
    if (doneAt == null || doneAt.atMidnight != day.atMidnight) return slot.end;
    final minute = doneAt.hour * 60 + doneAt.minute;
    return minute.clamp(slot.start, slot.end);
  }

  static DayPlan of(
    List<Habit> habits,
    DateTime day, {
    List<Todo> todos = const [],
  }) {
    final due = habits.where((h) => isDueOn(h, day)).toList();

    final planned = [
      for (final habit in due)
        for (final (start, minutes) in habit.planTimes)
          DaySlot(
            start: start,
            end: (start + minutes).clamp(start, Habit.dayMinutes),
            habit: habit,
          ),
      for (final todo in todos.where((t) => t.minutes != null))
        DaySlot(
          start: todo.minutes!,
          end: todo.minutes! + (todo.estimate ?? 0),
          todo: todo,
        ),
    ]..sort((a, b) {
        final byStart = a.start.compareTo(b.start);
        if (byStart != 0) return byStart;
        final byEnd = a.end.compareTo(b.end);
        if (byEnd != 0) return byEnd;
        if ((a.habit == null) != (b.habit == null)) {
          return a.habit == null ? 1 : -1;
        }
        return (a.habit?.order ?? 0).compareTo(b.habit?.order ?? 0);
      });

    final slots = <DaySlot>[];
    var reached = -1;
    for (final slot in planned) {
      if (reached >= 0 && slot.start > reached) {
        slots.add(DaySlot(start: reached, end: slot.start));
      }
      slots.add(slot);
      final free = _freeFrom(slot, day);
      if (free > reached) reached = free;
    }

    return DayPlan(
      slots: slots,
      anytime: due.where((h) => !h.isPlanned).toList(),
    );
  }
}

String spanLabel(int minutes) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h == 0) return '${m}m';
  return m == 0 ? '${h}h' : '${h}h ${m}m';
}
