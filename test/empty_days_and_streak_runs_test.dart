import 'dart:math';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/habits/data/completion.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/data/vacation.dart';
import 'package:streak/features/room/data/coin_ledger.dart';
import 'package:streak/features/statistics/data/habit_stats.dart';

final _today = AppClock.today();

Habit _capped(
  Map<int, double> log, {
  bool empty = true,
  int old = 9,
  HabitInterval interval = HabitInterval.daily,
  int frequency = 1,
  List<int> weekdays = const [],
  List<VacationPeriod> vacations = const [],
}) =>
    Habit(
      id: 'games',
      name: 'Games',
      color: const Color(0xFF00FF00),
      order: 0,
      kind: HabitKind.quantitative,
      perDayTarget: 3,
      atMost: true,
      emptyIsZero: empty,
      interval: interval,
      targetFrequency: frequency,
      scheduleWeekdays: weekdays,
      vacations: vacations,
      createdAt: _today.addDays(-old),
      completions: {
        for (final MapEntry(key: back, value: count) in log.entries)
          _today.addDays(-back).dayKey: Completion(
            date: _today.addDays(-back).dayKey,
            count: count,
          ),
      },
    );

void main() {
  setUp(() => Habit.secondChances = false);
  tearDown(() => Habit.secondChances = true);

  group('empty days in an at most habit', () {
    test('count as done, but never today', () {
      final habit = _capped({});
      expect(habit.isCompletedOn(_today), isFalse);
      expect(habit.isCompletedOn(_today.addDays(-1)), isTrue);
      expect(habit.isCompletedOn(_today.addDays(-9)), isTrue);
      expect(habit.isCompletedOn(_today.addDays(-10)), isFalse);
      expect(habit.currentStreak, 9);
      expect(habit.longestStreak, 9);
      expect(habit.totalCompletions, 9);
    });

    test('a day over the limit still breaks the streak', () {
      final habit = _capped({4: 5, 2: 3});
      expect(habit.isCompletedOn(_today.addDays(-4)), isFalse);
      expect(habit.currentStreak, 3);
      expect(habit.longestStreak, 5);
    });

    test('nothing changes with the option off', () {
      final habit = _capped({4: 5, 2: 3}, empty: false);
      expect(habit.emptyDays, isEmpty);
      expect(habit.currentStreak, 0);
      expect(habit.longestStreak, 1);
      expect(_capped({}, empty: false).consistency, 0);
    });

    test('the option means nothing without a limit', () {
      final habit = _capped({}).copyWith(atMost: false);
      expect(habit.emptyDays, isEmpty);
      expect(habit.currentStreak, 0);
    });

    test('days off and vacations are left out', () {
      final only = _today.addDays(-3);
      final weekly = _capped(
        {},
        interval: HabitInterval.weekdays,
        weekdays: [only.weekday],
      );
      expect(weekly.isCompletedOn(only), isTrue);
      expect(weekly.isCompletedOn(_today.addDays(-2)), isFalse);

      final away = _capped({}, vacations: [
        VacationPeriod(start: _today.addDays(-5), end: _today.addDays(-3)),
      ]);
      expect(away.isCompletedOn(_today.addDays(-4)), isFalse);
      expect(away.isNeutralOn(_today.addDays(-4)), isTrue);
      expect(away.currentStreak, 6);
    });

    test('weeks with nothing logged are inside the limit too', () {
      final habit = _capped(
        {},
        old: 27,
        interval: HabitInterval.weekly,
        frequency: 2,
      );
      expect(habit.longestStreak, greaterThanOrEqualTo(3));
      expect(habit.streakRuns.single.length, habit.longestStreak);
    });

    test('statistics, coins and consistency agree with the calendar', () {
      final habit = _capped({4: 5, 2: 3});
      final stats = [
        for (final year in {_today.addDays(-9).year, _today.year})
          HabitStats.compute([habit], year).total,
      ].fold(0, (a, b) => a + b);
      expect(stats, 8);
      expect(habit.totalCompletions, 8);
      expect(CoinLedger.of([_capped({2: 3})], const [], const []).checks, 9);
      expect(_capped({0: 1}).consistency, 100);
    });

    test('it is kept when saving and loading', () {
      expect(Habit.fromMap(_capped({}).toMap()).emptyIsZero, isTrue);
      expect(_capped({}, empty: false).toMap().containsKey('emptyIsZero'), isFalse);
    });
  });

  test('the listed streaks always match the numbers shown', () {
    final random = Random(735);
    for (var round = 0; round < 3000; round++) {
      Habit.secondChances = random.nextBool();
      Habit.weekStart = random.nextBool() ? 1 : 7;
      final old = 20 + random.nextInt(140);
      final kind = HabitKind.values[random.nextInt(3)];
      final density = kind == HabitKind.negative ? 0.08 : 0.5 + random.nextDouble() / 2;
      final off = random.nextInt(old);
      final habit = Habit(
        id: 'h',
        name: 'h',
        color: const Color(0xFF00FF00),
        order: 0,
        kind: kind,
        atMost: kind == HabitKind.quantitative && random.nextBool(),
        emptyIsZero: random.nextBool(),
        perDayTarget: kind == HabitKind.quantitative ? 3 : 1,
        interval: HabitInterval.values[random.nextInt(HabitInterval.values.length)],
        targetFrequency: 1 + random.nextInt(4),
        scheduleEvery: 1 + random.nextInt(3),
        fromLastDone: random.nextInt(4) == 0,
        scheduleWeekdays: const [1, 3, 5],
        createdAt: _today.addDays(-old),
        vacations: [
          if (random.nextBool())
            VacationPeriod(
              start: _today.addDays(-off),
              end: _today.addDays(-max(0, off - random.nextInt(20))),
            ),
        ],
        completions: {
          for (var back = 0; back <= old; back++)
            if (random.nextDouble() < density)
              _today.addDays(-back).dayKey: Completion(
                date: _today.addDays(-back).dayKey,
                count: kind == HabitKind.quantitative
                    ? 1.0 + random.nextInt(5)
                    : 1,
              ),
        },
      );
      final runs = habit.streakRuns;
      final reason = 'round $round ${habit.kind} ${habit.interval}';
      expect(
        runs.fold(0, (best, run) => max(best, run.length)),
        habit.longestStreak,
        reason: reason,
      );
      if (habit.currentStreak > 0) {
        expect(runs.last.length, habit.currentStreak, reason: reason);
      }
      for (final run in runs) {
        expect(run.to.isBefore(run.from), isFalse, reason: reason);
        expect(run.to.isAfter(_today), isFalse, reason: reason);
      }
    }
    Habit.weekStart = 1;
  });
}
