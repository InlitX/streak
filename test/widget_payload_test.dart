import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/habits/data/completion.dart';
import 'package:streak/features/habits/data/completion_ops.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/data/substep.dart';
import 'package:streak/services/home_widget_service.dart';

import 'support/app_harness.dart';

const _channel = MethodChannel('home_widget');

Future<Map<String, dynamic>> _payloadOf(List<Habit> habits) async {
  String? saved;
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, (call) async {
    if (call.method == 'saveWidgetData') {
      final args = call.arguments as Map;
      if (args['id'] == 'habits_data') saved = args['data'] as String?;
    }
    return true;
  });
  addTearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null),
  );

  await HomeWidgetService.sync(
    {for (final habit in habits) habit.id: habit},
    renderIcons: false,
  );
  expect(saved, isNotNull, reason: 'the widget payload was never saved');
  return json.decode(saved!) as Map<String, dynamic>;
}

void main() {
  useEmptyStore();

  test('the payload carries two weeks of dated days', () async {
    final payload = await _payloadOf([testHabit(id: 'a', name: 'Read')]);
    final days = payload['days'] as List;
    final today = AppClock.now();

    expect(days.length, 14);
    expect(payload['todayKey'], today.dayKey);
    expect(days[6]['key'], today.dayKey);
    expect(days[6]['isToday'], isTrue);
    expect(days[0]['key'], today.subtract(const Duration(days: 6)).dayKey);
    expect(days[13]['key'], today.add(const Duration(days: 7)).dayKey);
    for (final day in days) {
      expect(day['key'], isNotNull);
      expect(day['label'], isNotNull);
      expect(parseDayKey(day['key'] as String), isNotNull);
    }
  });

  test('every habit answers for the whole window', () async {
    final payload = await _payloadOf([
      testHabit(id: 'a', name: 'Read'),
      testHabit(id: 'b', name: 'Water'),
    ]);

    for (final habit in payload['habits'] as List) {
      expect((habit['completions'] as List).length, 14, reason: habit['name']);
      expect((habit['counts'] as List).length, 14, reason: habit['name']);
      expect((habit['scheduled'] as List).length, 14, reason: habit['name']);
    }
  });

  test('a habit that is not due today says so for today and tomorrow',
      () async {
    final today = AppClock.now();
    final payload = await _payloadOf([
      testHabit(
        id: 'a',
        name: 'Only tomorrow',
        interval: HabitInterval.weekdays,
        scheduleWeekdays: [today.add(const Duration(days: 1)).weekday],
      ),
    ]);
    final scheduled = (payload['habits'] as List).first['scheduled'] as List;

    expect(scheduled[6], isFalse);
    expect(scheduled[7], isTrue);
    expect((payload['summary'] as Map)['total'], 0);
  });

  test('the summary carries the streak of days with everything done',
      () async {
    final today = AppClock.today();
    final payload = await _payloadOf([
      testHabit(
        id: 'a',
        name: 'Read',
        done: [for (var i = 1; i <= 5; i++) today.addDays(-i)],
      ),
      testHabit(
        id: 'b',
        name: 'Water',
        done: [for (var i = 1; i <= 2; i++) today.addDays(-i)],
      ),
    ]);
    final summary = payload['summary'] as Map;

    expect(summary['bestStreak'], 5);
    expect(summary['perfectStreak'], 2);
  });

  test('a day over the limit is empty on the map, judged by its own limit',
      () async {
    final today = AppClock.today();
    Completion logged(int ago, double count) => Completion(
          date: today.addDays(-ago).dayKey,
          count: count,
        );
    final habit = Habit(
      id: 'a',
      name: 'Gaming',
      color: const Color(0xFF6750A4),
      order: 0,
      createdAt: today.addDays(-20),
      kind: HabitKind.quantitative,
      perDayTarget: 3,
      atMost: true,
      emptyIsZero: true,
      pastGoals: {today.addDays(-6).dayKey: 5},
      completions: {
        for (final entry in [logged(8, 4), logged(3, 4), logged(2, 1)])
          entry.date: entry,
      },
    );
    final payload = await _payloadOf([habit]);
    final levels = ((payload['habits'] as List).first['heatmap'] as List)
        .where((level) => level != -1)
        .toList()
        .reversed
        .toList();

    expect(habit.isCompletedOn(today.addDays(-8)), isTrue);
    expect(levels[8], greaterThan(0));
    expect(levels[3], 0);
    expect(levels[2], greaterThan(0));
    expect(levels[1], 2);
    expect(levels[0], 0);
  });

  test('archived habits stay out of the widget', () async {
    final payload = await _payloadOf([
      testHabit(id: 'a', name: 'Read'),
      testHabit(id: 'b', name: 'Gone').copyWith(archivedAt: AppClock.now()),
    ]);

    expect(
      [for (final habit in payload['habits'] as List) habit['name']],
      ['Read'],
    );
  });

  test('the habits keep the order of the app', () async {
    final payload = await _payloadOf([
      testHabit(id: 'a', name: 'Third', order: 2),
      testHabit(id: 'b', name: 'First', order: 0),
      testHabit(id: 'c', name: 'Second', order: 1),
    ]);

    expect(
      [for (final habit in payload['habits'] as List) habit['name']],
      ['First', 'Second', 'Third'],
    );
  });

  test('the payload tells the widget where the day is cut', () async {
    addTearDown(() => AppClock.cutoffHour = 0);

    AppClock.cutoffHour = 0;
    var payload = await _payloadOf([testHabit(id: 'a', name: 'Read')]);
    expect(payload['dayCutoff'], 0);
    expect(payload['todayKey'], AppClock.now().dayKey);

    AppClock.cutoffHour = 3;
    payload = await _payloadOf([testHabit(id: 'a', name: 'Read')]);
    expect(payload['dayCutoff'], 3);
    expect(payload['todayKey'], AppClock.now().dayKey);
  });

  test('a habit with steps sends them with the ones done today', () async {
    final today = AppClock.today();
    var habit = testHabit(
      id: 'a',
      name: 'Meals',
      substeps: const [
        Substep(id: 's1', title: 'Breakfast'),
        Substep(id: 's2', title: 'Lunch'),
        Substep(id: 's3', title: 'Dinner'),
      ],
    );
    habit = habit.copyWith(
      completions: CompletionOps.setStep(habit, today, 's2', true),
    );

    final payload = await _payloadOf([habit, testHabit(id: 'b', name: 'Read')]);
    final habits = payload['habits'] as List;

    expect(habits[0]['steps'], [
      ['s1', 'Breakfast'],
      ['s2', 'Lunch'],
      ['s3', 'Dinner'],
    ]);
    expect(habits[0]['stepsDone'], ['s2']);
    expect(habits[0]['stepsNeeded'], 3);
    expect((habits[1] as Map).containsKey('steps'), isFalse);
  });
}
