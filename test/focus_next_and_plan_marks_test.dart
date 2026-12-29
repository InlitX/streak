import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak/app/glass_watch.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/focus/widgets/focus_next_sheet.dart';
import 'package:streak/features/habits/data/completion.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/todos/state/todos_controller.dart';

import 'support/app_harness.dart';

void main() {
  useEmptyStore();

  test('only pending habits that Focus completes are offered next', () {
    final today = AppClock.today();
    final read = testHabit(id: 'read', name: 'Read', focusOnly: true);
    final done = testHabit(id: 'done', name: 'Done', focusOnly: true).copyWith(
      completions: {today.dayKey: Completion(date: today.dayKey, hour: 9, count: 1)},
    );
    final plain = testHabit(id: 'plain', name: 'Plain');
    final last = testHabit(id: 'last', name: 'Last', focusOnly: true);
    final next = focusNextHabits([read, done, plain, last], except: 'last');
    expect([for (final habit in next) habit.id], ['read']);
  });

  test('the chosen part of a cover and the bare icon survive a save', () {
    final habit = testHabit(id: 'a', name: 'A').copyWith(
      coverSpot: const Alignment(0, -0.5),
      bareIcon: true,
    );
    final back = Habit.fromMap(habit.toMap());
    expect(back.coverSpot, const Alignment(0, -0.5));
    expect(back.bareIcon, isTrue);
    final plain = testHabit(id: 'b', name: 'B');
    expect(Habit.fromMap(plain.toMap()).coverSpot, Alignment.center);
  });

  testWidgets('days with to-dos are marked', (tester) async {
    await tester.runAsync(() async {
      final todos = TodosController();
      final today = AppClock.today();
      await todos.create(text: 'Buy milk', date: today.addDays(2).dayKey);
      final marks = todos.plannedDays(today, 7);
      expect(marks, {today.addDays(2).epochDay: true});
      expect(
        marks.keys,
        [for (var i = 0; i < 7; i++) today.addDays(i)]
            .where((day) => todos.plannedOn(day).isNotEmpty)
            .map((day) => day.epochDay),
      );
    });
  });

  test('a few slow frames do not turn the glass off', () {
    expect(GlassWatch.isSlow([...List.filled(80, 8000), ...List.filled(10, 90000)]), isFalse);
    expect(GlassWatch.isSlow(List.filled(90, 30000)), isTrue);
  });

  test('a very slow phone is measured without waiting for many frames', () {
    expect(GlassWatch.isEnough(List.filled(11, 700000)), isFalse);
    expect(GlassWatch.isEnough(List.filled(12, 700000)), isTrue);
    expect(GlassWatch.isEnough(List.filled(60, 8000)), isFalse);
    expect(GlassWatch.isEnough(List.filled(90, 8000)), isTrue);
  });
}
