import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/focus/data/focus_session.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/core/utils/app_dirs.dart';
import 'package:streak/features/habits/data/reminder.dart';
import 'package:streak/features/habits/pages/habit_form_page.dart';
import 'package:streak/features/habits/widgets/reminder_editor_sheet.dart';
import 'package:streak/features/habits/widgets/reminder_tile.dart';
import 'package:streak/services/stopped_reminders.dart';

import 'support/app_harness.dart';

void main() {
  test('a done habit stays quiet unless it keeps reminding', () {
    final today = AppClock.today();
    final habit = testHabit(id: 'a', name: 'Water', done: [today]);
    expect(habit.silencesRemindersOn(today), isTrue);
    final keeps = habit.copyWith(keepReminding: true);
    expect(keeps.silencesRemindersOn(today), isFalse);
  });

  test('keep reminding survives the backup round trip', () {
    final habit = testHabit(id: 'a', name: 'Water').copyWith(keepReminding: true);
    expect(Habit.fromMap(habit.toMap()).keepReminding, isTrue);
    final plain = testHabit(id: 'b', name: 'Read');
    expect(plain.toMap().containsKey('keepReminding'), isFalse);
    expect(Habit.fromMap(plain.toMap()).keepReminding, isFalse);
  });

  test('a weekly habit that met its goal stays quiet for the rest of the week', () {
    final today = AppClock.today();
    final weekStart = today.startOfWeek(Habit.weekStart);
    final habit = testHabit(
      id: 'w',
      name: 'Clean',
      interval: HabitInterval.weekly,
      done: [weekStart],
    );
    for (var day = weekStart; day.isBefore(weekStart.addDays(7)); day = day.addDays(1)) {
      expect(habit.silencesRemindersOn(day), isTrue);
    }
    expect(habit.silencesRemindersOn(weekStart.addDays(7)), isFalse);
    expect(habit.copyWith(keepReminding: true).silencesRemindersOn(today), isFalse);
    final twice = habit.copyWith(targetFrequency: 2);
    expect(twice.silencesRemindersOn(weekStart.addDays(1)), isFalse);
  });

  test('a focus session that crosses midnight counts on the day it started', () {
    final late = FocusSession(
      id: 'late',
      habitId: 'a',
      targetMinutes: 20,
      seconds: 20 * 60,
      completed: true,
      startedAt: DateTime(2026, 11, 18, 23, 45),
    );
    expect(late.countedOn.dayKey, DateTime(2026, 11, 18).dayKey);
  });

  group('with a store', () {
    useEmptyStore();

    test('stopping a reminder for today lasts today and can be undone', () async {
      await appDataDir();
      expect(StoppedReminders.has('a'), isFalse);
      StoppedReminders.add('a');
      StoppedReminders.add('b');
      expect(StoppedReminders.has('a'), isTrue);
      StoppedReminders.remove('a');
      expect(StoppedReminders.has('a'), isFalse);
      expect(StoppedReminders.has('b'), isTrue);
      File('$dataPath/stopped_reminders.json')
          .writeAsStringSync('{"day":"2020-01-01","habits":["b"]}');
      expect(StoppedReminders.has('b'), isFalse);
    });

    testWidgets('closing an edited reminder asks before losing it',
        (tester) async {
      final habit = testHabit(id: 'a', name: 'Water').copyWith(
        reminders: [
          Reminder(id: 'r', hour: 9, minute: 0, days: const [1, 2, 3, 4, 5, 6, 7]),
        ],
      );
      await seedHabits(tester, [habit]);
      await pumpScreen(tester, HabitFormPage(habit: habit));

      Future<void> open() async {
        final tile = find.byType(ReminderTile);
        await tester.scrollUntilVisible(
          tile,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        tester.widget<ReminderTile>(tile).onEdit();
        await tester.pumpAndSettle();
        expect(find.byType(ReminderEditorSheet), findsOneWidget);
      }

      Future<void> leave() async {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(ReminderEditorSheet), findsNothing);
      }

      final field = find.descendant(
        of: find.byType(ReminderEditorSheet),
        matching: find.byType(TextField),
      );

      await open();
      await leave();
      expect(find.text('Discard'), findsNothing);

      await open();
      await tester.enterText(field, 'Drink');
      await leave();
      expect(find.text('Discard'), findsOneWidget);

      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.byType(ReminderEditorSheet), findsOneWidget);
      expect(tester.widget<TextField>(field).controller!.text, 'Drink');

      await leave();
      await tester.tap(find.text('Save').last);
      await tester.pumpAndSettle();
      expect(
        tester.widget<ReminderTile>(find.byType(ReminderTile)).reminder.message,
        'Drink',
      );

      await open();
      await tester.enterText(field, 'Nothing');
      await tester.flingFrom(
        tester.getRect(find.byType(ReminderEditorSheet)).topCenter -
            const Offset(0, 20),
        const Offset(0, 500),
        2000,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<ReminderTile>(find.byType(ReminderTile)).reminder.message,
        'Drink',
      );
      expect(tester.takeException(), isNull);
    });
  });
}
