import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/habits/data/completion.dart';
import 'package:streak/features/habits/data/day_plan.dart';
import 'package:streak/features/habits/data/habit.dart';

DateTime _today() => DateTime.now().atMidnight;
DateTime _ago(int days) => _today().subtract(Duration(days: days));

Map<String, Completion> _done(Iterable<DateTime> days) => {
      for (final d in days)
        d.atMidnight.dayKey: Completion(date: d.atMidnight.dayKey, count: 1),
    };

Habit _habit({
  required HabitInterval interval,
  List<int> weekdays = const [],
  int every = 2,
  required DateTime createdAt,
  Map<String, Completion> completions = const {},
}) =>
    Habit(
      id: 'h',
      name: 'Test',
      color: const Color(0xFF00FF00),
      order: 0,
      interval: interval,
      scheduleWeekdays: weekdays,
      scheduleEvery: every,
      createdAt: createdAt,
      completions: completions,
    );

void main() {
  group('everyXDays scheduling', () {
    test('isScheduledOn matches the cadence from createdAt', () {
      final h = _habit(
        interval: HabitInterval.everyXDays,
        every: 3,
        createdAt: _ago(6),
      );
      expect(h.isScheduledOn(_ago(6)), isTrue);
      expect(h.isScheduledOn(_ago(5)), isFalse);
      expect(h.isScheduledOn(_ago(3)), isTrue);
      expect(h.isScheduledOn(_ago(0)), isTrue);
    });

    test('streak counts scheduled completions, skips off days', () {
      final h = _habit(
        interval: HabitInterval.everyXDays,
        every: 2,
        createdAt: _ago(6),
        completions: _done([_ago(6), _ago(4), _ago(2)]),
      );
      expect(h.currentStreak, 3);
    });

    test('completing today extends the streak', () {
      final h = _habit(
        interval: HabitInterval.everyXDays,
        every: 2,
        createdAt: _ago(6),
        completions: _done([_ago(6), _ago(4), _ago(2), _ago(0)]),
      );
      expect(h.currentStreak, 4);
    });

    test('a missed scheduled day breaks the streak', () {
      final h = _habit(
        interval: HabitInterval.everyXDays,
        every: 2,
        createdAt: _ago(6),
        completions: _done([_ago(6), _ago(2)]),
      );
      expect(h.currentStreak, 1);
    });

    test('doing it a day early keeps the due day standing', () {
      final h = _habit(
        interval: HabitInterval.everyXDays,
        every: 3,
        createdAt: _ago(6),
        completions: _done([_ago(6), _ago(4)]),
      );
      expect(h.isSatisfiedOn(_ago(3)), isTrue);
      expect(h.currentStreak, 2);
    });

    test('an early day only covers the due day it belongs to', () {
      final h = _habit(
        interval: HabitInterval.everyXDays,
        every: 3,
        createdAt: _ago(9),
        completions: _done([_ago(5)]),
      );
      expect(h.isSatisfiedOn(_ago(3)), isTrue);
      expect(h.isSatisfiedOn(_ago(6)), isFalse);
    });

    test('a due day already done ahead is covered and left out of Plan', () {
      final h = _habit(
        interval: HabitInterval.everyXDays,
        every: 2,
        createdAt: _ago(4),
        completions: _done([_ago(4), _ago(1)]),
      );
      expect(h.isScheduledOn(_today()), isTrue);
      expect(h.isCoveredOn(_today()), isTrue);
      expect(h.isDoneForNow, isTrue);
      expect(DayPlan.isDueOn(h, _today()), isFalse);
      expect(DayPlan.isDueOn(h, _ago(2)), isTrue);
    });

    test('the days after a completion are covered until the next due day', () {
      final h = _habit(
        interval: HabitInterval.everyXDays,
        every: 3,
        createdAt: _ago(6),
        completions: _done([_ago(6)]),
      );
      expect(h.isCoveredOn(_ago(5)), isTrue);
      expect(h.isCoveredOn(_ago(4)), isTrue);
      expect(h.isCoveredOn(_ago(3)), isFalse);
      expect(h.isCoveredOn(_ago(2)), isFalse);
    });

    test('nothing is covered on a habit tied to weekdays', () {
      final h = _habit(
        interval: HabitInterval.weekdays,
        weekdays: [_today().weekday],
        createdAt: _ago(6),
        completions: _done([_ago(7)]),
      );
      expect(h.isCoveredOn(_ago(1)), isFalse);
    });

    test('isDoneForNow is true when today is not a scheduled day', () {
      final h = _habit(
        interval: HabitInterval.everyXDays,
        every: 2,
        createdAt: _ago(1),
      );
      expect(h.isScheduledOn(_today()), isFalse);
      expect(h.isDoneForNow, isTrue);
    });
  });

  group('everyXDays counted from the last time done', () {
    Habit since(List<DateTime> done) => _habit(
          interval: HabitInterval.everyXDays,
          every: 3,
          createdAt: _ago(10),
          completions: _done(done),
        ).copyWith(fromLastDone: true);

    test('a late day moves the next due day', () {
      final h = since([_ago(10), _ago(7), _ago(3)]);
      expect(h.isScheduledOn(_ago(4)), isTrue);
      expect(h.isScheduledOn(_ago(2)), isFalse);
      expect(h.isScheduledOn(_ago(1)), isFalse);
      expect(h.isScheduledOn(_today()), isTrue);
      expect(h.isCoveredOn(_ago(1)), isTrue);
      expect(DayPlan.isDueOn(h, _today()), isTrue);
    });

    test('the missed day still breaks the streak', () {
      final h = since([_ago(10), _ago(7), _ago(3)]);
      expect(h.currentStreak, 1);
      expect(h.longestStreak, 2);
    });

    test('it stays due every day until it is done', () {
      final h = since([_ago(10)]);
      expect(h.isScheduledOn(_ago(8)), isFalse);
      expect(h.isScheduledOn(_ago(7)), isTrue);
      expect(h.isScheduledOn(_ago(6)), isTrue);
      expect(h.isScheduledOn(_today().addDays(1)), isTrue);
    });

    test('doing it today pushes the next one out', () {
      final h = since([_ago(10), _today()]);
      expect(h.isScheduledOn(_today().addDays(1)), isFalse);
      expect(h.isScheduledOn(_today().addDays(3)), isTrue);
    });

    test('the switch survives a round trip', () {
      final h = since(const []);
      expect(Habit.fromMap(h.toMap()).fromLastDone, isTrue);
      expect(Habit.fromMap(h.copyWith(fromLastDone: false).toMap()).fromLastDone,
          isFalse);
    });
  });

  test('last month done does not settle this month', () {
    for (final every in [1, 2]) {
      final done = DateTime(2025, every == 1 ? 2 : 1, 5);
      final due = DateTime(2025, 3, 5);
      final h = _habit(
        interval: HabitInterval.everyXDays,
        every: every,
        createdAt: done,
        completions: _done([done]),
      ).copyWith(scheduleUnit: ScheduleUnit.months);
      expect(h.isScheduledOn(due), isTrue);
      expect(h.isSatisfiedOn(due), isFalse);
      expect(DayPlan.isDueOn(h, due), isTrue);
      expect(h.longestStreak, 1);
    }
  });

  group('same weekday every month', () {
    Habit monthly(DateTime start, {int every = 1}) => _habit(
          interval: HabitInterval.everyXDays,
          every: every,
          createdAt: start,
        ).copyWith(
          scheduleUnit: ScheduleUnit.months,
          scheduleStart: start,
          monthWeekday: true,
        );

    test('keeps the first Monday instead of the date', () {
      final h = monthly(DateTime(2026, 10, 5));
      expect(h.isScheduledOn(DateTime(2026, 11, 2)), isTrue);
      expect(h.isScheduledOn(DateTime(2026, 11, 5)), isFalse);
      expect(h.isScheduledOn(DateTime(2026, 11, 9)), isFalse);
      expect(h.isScheduledOn(DateTime(2026, 12, 7)), isTrue);
    });

    test('a fifth weekday means the last one', () {
      final h = monthly(DateTime(2026, 10, 29));
      expect(h.isScheduledOn(DateTime(2026, 11, 26)), isTrue);
      expect(h.isScheduledOn(DateTime(2026, 11, 19)), isFalse);
      expect(h.isScheduledOn(DateTime(2026, 12, 31)), isTrue);
    });

    test('it still skips the months in between', () {
      final h = monthly(DateTime(2026, 10, 5), every: 2);
      expect(h.isScheduledOn(DateTime(2026, 11, 2)), isFalse);
      expect(h.isScheduledOn(DateTime(2026, 12, 7)), isTrue);
    });

    test('the switch survives a round trip', () {
      final h = monthly(DateTime(2026, 10, 5));
      expect(Habit.fromMap(h.toMap()).monthWeekday, isTrue);
    });
  });

  group('done for now', () {
    test('a weekly habit is settled once it is ticked today', () {
      final pending = _habit(
        interval: HabitInterval.weekly,
        createdAt: _ago(30),
      );
      final ticked = _habit(
        interval: HabitInterval.weekly,
        createdAt: _ago(30),
        completions: _done([_ago(0)]),
      );

      expect(pending.isDoneForNow, isFalse);
      expect(ticked.isDoneForNow, isTrue);
    });

    test('a rest day is settled without ticking it', () {
      final h = Habit(
        id: 'h',
        name: 'Test',
        color: const Color(0xFF00FF00),
        order: 0,
        createdAt: _ago(30),
        restDays: [_today().weekday],
      );

      expect(h.isDoneForNow, isTrue);
    });
  });

  group('weekdays scheduling', () {
    test('isScheduledOn only on the selected weekdays', () {
      final h = _habit(
        interval: HabitInterval.weekdays,
        weekdays: const [1, 3, 5],
        createdAt: _ago(30),
      );
      for (final d in [_ago(0), _ago(1), _ago(2), _ago(3), _ago(4), _ago(5)]) {
        expect(h.isScheduledOn(d), const [1, 3, 5].contains(d.weekday));
      }
    });

    test('streak walks weekly scheduled days, skipping off days', () {
      final wd = _today().weekday;
      final h = _habit(
        interval: HabitInterval.weekdays,
        weekdays: [wd],
        createdAt: _ago(21),
        completions: _done([_ago(0), _ago(7), _ago(14)]),
      );
      expect(h.currentStreak, 3);
    });

    test('a missed scheduled week breaks it', () {
      final wd = _today().weekday;
      final h = _habit(
        interval: HabitInterval.weekdays,
        weekdays: [wd],
        createdAt: _ago(21),
        completions: _done([_ago(0), _ago(7)]),
      );
      expect(h.currentStreak, 2);
    });

    test('longestStreak ignores non-scheduled days', () {
      final wd = _today().weekday;
      final h = _habit(
        interval: HabitInterval.weekdays,
        weekdays: [wd],
        createdAt: _ago(21),
        completions: _done([_ago(21), _ago(14), _ago(7)]),
      );
      expect(h.longestStreak, 3);
    });
  });

  test('round-trips through toMap/fromMap', () {
    final h = _habit(
      interval: HabitInterval.weekdays,
      weekdays: const [2, 4],
      every: 5,
      createdAt: _ago(3),
      completions: _done([_ago(3)]),
    );
    final back = Habit.fromMap(h.toMap());
    expect(back.interval, HabitInterval.weekdays);
    expect(back.scheduleWeekdays, const [2, 4]);
    expect(back.scheduleEvery, 5);
  });

  group('archive', () {
    test('a fresh habit is not archived and survives a round trip', () {
      final habit = _habit(interval: HabitInterval.daily, createdAt: _ago(2));
      expect(habit.isArchived, isFalse);
      expect(Habit.fromMap(habit.toMap()).isArchived, isFalse);
    });

    test('archivedAt round-trips and clearArchived restores', () {
      final stamp = DateTime(2026, 3, 14, 9, 30);
      final archived =
          _habit(interval: HabitInterval.daily, createdAt: _ago(2))
              .copyWith(archivedAt: stamp);
      final back = Habit.fromMap(archived.toMap());
      expect(back.isArchived, isTrue);
      expect(back.archivedAt, stamp);
      expect(back.copyWith(clearArchived: true).isArchived, isFalse);
    });
  });

  group('day cutoff', () {
    tearDown(() => AppClock.cutoffHour = 0);

    test('with no cutoff the logical day is the calendar day', () {
      AppClock.cutoffHour = 0;
      expect(AppClock.today(), DateTime.now().atMidnight);
    });

    test('a cutoff shifts the logical day back by that many hours', () {
      AppClock.cutoffHour = 3;
      final expected =
          DateTime.now().subtract(const Duration(hours: 3)).atMidnight;
      expect(AppClock.today(), expected);
    });
  });
}
