import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/habits/data/habit.dart';

enum ConsistencyPeriod {
  week(7),
  month(30),
  quarter(90),
  year(365);

  const ConsistencyPeriod(this.days);

  final int days;
}

typedef ConsistencyValue = ({int now, int? before});

@immutable
class HabitStats {
  const HabitStats({
    required this.dailyCounts,
    required this.monthly,
    required this.weekday,
    required this.hours,
    required this.hourSamples,
    required this.streakSeries,
    required this.perHabit,
    required this.perfectDays,
    required this.perfectStreak,
    required this.bestPerfectStreak,
    required this.total,
    required this.activeDays,
    required this.currentStreak,
    required this.bestStreak,
    required this.monthRate,
    required this.consistency,
    required this.weekDone,
    required this.monthDone,
    required this.allDone,
  });

  static const window = 90;
  static const perfectWindow = 1825;

  static final empty = HabitStats(
    dailyCounts: const {},
    monthly: List<int>.filled(12, 0),
    weekday: List<int>.filled(7, 0),
    hours: List<int>.filled(24, 0),
    hourSamples: 0,
    streakSeries: List<double>.filled(window, 0),
    perHabit: const {},
    perfectDays: 0,
    perfectStreak: 0,
    bestPerfectStreak: 0,
    total: 0,
    activeDays: 0,
    currentStreak: 0,
    bestStreak: 0,
    monthRate: 0,
    consistency: [
      for (final _ in ConsistencyPeriod.values) (now: 0, before: null),
    ],
    weekDone: 0,
    monthDone: 0,
    allDone: 0,
  );

  final Map<String, int> dailyCounts;
  final List<int> monthly;
  final List<int> weekday;
  final List<int> hours;
  final int hourSamples;
  final List<double> streakSeries;
  final Map<String, int> perHabit;
  final int perfectDays;
  final int perfectStreak;
  final int bestPerfectStreak;
  final int total;
  final int activeDays;
  final int currentStreak;
  final int bestStreak;
  final int monthRate;

  final int weekDone;
  final int monthDone;
  final int allDone;
  final List<ConsistencyValue> consistency;

  ConsistencyValue consistencyOver(ConsistencyPeriod period) =>
      consistency[period.index];

  int get bestWeekday => _argMax(weekday);
  int get bestMonth => _argMax(monthly);
  int get peakHour => _argMax(hours);

  double get perWeek => activeDays == 0 ? 0 : total / (activeDays / 7);

  static int _countFor(Habit habit, int year) {
    var count = 0;
    if (habit.kind == HabitKind.negative) {
      final end = DateTime(year + 1).epochDay;
      for (var day = DateTime(year).epochDay; day < end; day++) {
        if (habit.completedAt(day)) count++;
      }
      return count;
    }
    final today = AppClock.todayEpoch();
    for (final entry in habit.completions.values) {
      if (dayKeyYear(entry.date) != year ||
          !habit.countsInStats(entry) ||
          dayKeyEpoch(entry.date) > today) {
        continue;
      }
      count++;
    }
    for (final day in habit.emptyDays) {
      if (epochDayDate(day).year == year) count++;
    }
    return count;
  }

  static List<double> _streakSeries(List<Habit> habits, DateTime today) {
    final last = today.epochDay;
    final start = last - (window - 1);
    final series = List<double>.filled(window, 0);

    for (final habit in habits) {
      final negative = habit.kind == HabitKind.negative;
      final periodic = !negative &&
          (habit.interval == HabitInterval.weekly ||
              habit.interval == HabitInterval.monthly);
      final daySpecific = !negative && habit.interval.isDaySpecific;
      var run = 0;
      var closed = 0;
      var inPeriod = 0;
      int? period;
      for (var day = habit.startedEpoch; day <= last; day++) {
        if (periodic) {
          final int key;
          if (habit.interval == HabitInterval.weekly) {
            key = day - (epochWeekday(day) - Habit.weekStart + 7) % 7;
          } else {
            key = day - epochDayDate(day).day + 1;
          }
          if (key != period) {
            if (period != null) {
              if (inPeriod >= habit.targetFrequency) {
                closed++;
              } else if (!habit.pausedThrough(period, key - 1)) {
                closed = 0;
              }
            }
            period = key;
            inPeriod = 0;
          }
          if (habit.completedAt(day)) inPeriod++;
          run = closed + (inPeriod >= habit.targetFrequency ? 1 : 0);
        } else if (habit.neutralAt(day) ||
            habit.chanceAt(day) ||
            (daySpecific && !habit.scheduledAt(day))) {
        } else if (daySpecific ? habit.satisfiedAt(day) : habit.completedAt(day)) {
          run++;
        } else if (negative || day != last) {
          run = 0;
        }
        final i = day - start;
        if (i >= 0 && run > series[i]) series[i] = run.toDouble();
      }
    }
    return series;
  }

  static int? _rate(List<Habit> habits, DateTime from, DateTime to) {
    var done = 0.0;
    var possible = 0;
    for (final habit in habits) {
      final tally = habit.tally(from, to);
      done += tally.done * habit.difficultyWeight;
      possible += tally.days * habit.difficultyWeight;
    }
    return possible == 0 ? null : (done / possible * 100).round();
  }

  static int? rateOf(List<Habit> habits, DateTime from, DateTime to) =>
      _rate(habits, from, to);

  static bool _isDue(Habit habit, int day) {
    if (day < habit.startedEpoch) return false;
    if (day == habit.startedEpoch && !habit.completedAt(day)) return false;
    return habit.scheduledAt(day) &&
        !habit.neutralAt(day) &&
        !habit.coveredAt(day);
  }

  static final _perfectMarks = Expando<({int today, int from, Uint8List marks})>();

  static ({int today, int from, Uint8List marks}) _marksOf(Habit habit, int today) {
    final cached = _perfectMarks[habit];
    if (cached != null && cached.today == today) return cached;
    final from = math.max(habit.startedEpoch, today - perfectWindow);
    final marks = Uint8List(math.max(0, today - from + 1));
    for (var i = 0; i < marks.length; i++) {
      if (!_isDue(habit, from + i)) continue;
      marks[i] = habit.completedAt(from + i) ? 1 : 2;
    }
    return _perfectMarks[habit] = (today: today, from: from, marks: marks);
  }

  static ({int current, int best}) perfectStreakOf(
    List<Habit> habits,
    DateTime today,
  ) {
    if (habits.isEmpty) return (current: 0, best: 0);

    final last = today.epochDay;
    final floor = math.max(
      habits.map((h) => h.startedEpoch).reduce(math.min),
      last - perfectWindow,
    );
    final days = last - floor;
    if (days < 0) return (current: 0, best: 0);

    final merged = Uint8List(days + 1);
    for (final habit in habits) {
      final (today: _, :from, :marks) = _marksOf(habit, last);
      final shift = from - floor;
      for (var i = 0; i < marks.length; i++) {
        merged[shift + i] |= marks[i];
      }
    }

    var run = 0;
    var best = 0;
    for (var i = 0; i <= days; i++) {
      if (merged[i] == 0) continue;
      if (merged[i] == 1) {
        run++;
        if (run > best) best = run;
      } else if (i < days) {
        run = 0;
      }
    }
    return (current: run, best: best);
  }

  static int _argMax(List<int> values) {
    var best = 0;
    for (var i = 1; i < values.length; i++) {
      if (values[i] > values[best]) best = i;
    }
    return best;
  }

  static bool isLight(List<Habit> habits) {
    final today = AppClock.today().epochDay;
    final days = habits.fold(
      0,
      (sum, habit) => sum + today - habit.startedAt.epochDay,
    );
    return days < 4000;
  }

  static Future<HabitStats> inBackground(List<Habit> habits, int year) {
    final cutoff = AppClock.cutoffHour;
    final weigh = Habit.weighDifficulty;
    final weekStart = Habit.weekStart;
    final chances = Habit.secondChances;
    return Isolate.run(() {
      AppClock.cutoffHour = cutoff;
      Habit.weighDifficulty = weigh;
      Habit.weekStart = weekStart;
      Habit.secondChances = chances;
      return compute(habits, year);
    });
  }

  static List<Habit> counted(List<Habit> habits) =>
      habits.where((h) => !h.tracking).toList();

  static HabitStats compute(List<Habit> habits, int year) {
    final today = AppClock.today();
    final daily = <String, int>{};
    final monthly = List<int>.filled(12, 0);
    final weekday = List<int>.filled(7, 0);
    final hours = List<int>.filled(24, 0);
    var total = 0;
    var hourSamples = 0;
    var weekDone = 0;
    var monthDone = 0;
    var allDone = 0;
    final weekFloor = today.startOfWeek(Habit.weekStart);
    final last = today.epochDay;
    final weekEpoch = weekFloor.epochDay;

    for (final habit in habits) {
      if (habit.kind == HabitKind.negative) {
        allDone += habit.cleanDays;
        for (var i = 0; i < today.day; i++) {
          final day = today.addDays(-i);
          if (day.isBefore(habit.startedAt)) break;
          if (habit.isCompletedOn(day)) monthDone++;
        }
        for (var day = today;
            !day.isBefore(weekFloor) && !day.isBefore(habit.startedAt);
            day = day.addDays(-1)) {
          if (habit.isCompletedOn(day)) weekDone++;
        }
        for (var m = 1; m <= 12; m++) {
          final daysInMonth = DateTime(year, m + 1, 0).day;
          for (var d = 1; d <= daysInMonth; d++) {
            final date = DateTime(year, m, d);
            if (!habit.completedAt(date.epochDay)) continue;
            daily[date.dayKey] = (daily[date.dayKey] ?? 0) + 1;
            monthly[m - 1]++;
            weekday[date.weekday - 1]++;
            total++;
          }
        }
        continue;
      }
      for (final entry in habit.completions.values) {
        if (!habit.countsInStats(entry)) {
          continue;
        }
        final day = dayKeyEpoch(entry.date);
        if (day > last) continue;
        allDone++;
        if (day > last - today.day) monthDone++;
        if (day >= weekEpoch) weekDone++;
        if (dayKeyYear(entry.date) != year) continue;
        daily[entry.date] = (daily[entry.date] ?? 0) + 1;
        monthly[dayKeyMonth(entry.date) - 1]++;
        weekday[epochWeekday(day) - 1]++;
        total++;
        if (entry.hour != null) {
          hours[entry.hour!.clamp(0, 23)]++;
          hourSamples++;
        }
      }
      for (final day in habit.emptyDays) {
        allDone++;
        if (day > last - today.day) monthDone++;
        if (day >= weekEpoch) weekDone++;
        final date = epochDayDate(day);
        if (date.year != year) continue;
        daily[date.dayKey] = (daily[date.dayKey] ?? 0) + 1;
        monthly[date.month - 1]++;
        weekday[date.weekday - 1]++;
        total++;
      }
    }

    final streakSeries = _streakSeries(habits, today);

    final perHabit = <String, int>{};
    for (final habit in habits) {
      perHabit[habit.id] = _countFor(habit, year);
    }

    var perfectDays = 0;
    for (final key in daily.keys) {
      final day = dayKeyEpoch(key);
      final due = habits.where((h) => _isDue(h, day));
      if (due.isNotEmpty && due.every((h) => h.completedAt(day))) {
        perfectDays++;
      }
    }

    var done = 0;
    var possible = 0;
    for (var i = 0; i < 30; i++) {
      final date = today.addDays(-i);
      for (final habit in habits) {
        if (date.isBefore(habit.startedAt)) continue;
        if (!habit.isScheduledOn(date) ||
            habit.isNeutralOn(date) ||
            habit.isCoveredOn(date)) {
          continue;
        }
        possible += habit.difficultyWeight;
        if (habit.isCompletedOn(date)) done += habit.difficultyWeight;
      }
    }
    final monthRate = possible == 0 ? 0 : (done / possible * 100).round();

    final consistency = [
      for (final period in ConsistencyPeriod.values)
        (
          now: _rate(habits, today.addDays(1 - period.days), today) ?? 0,
          before: _rate(
            habits,
            today.addDays(1 - 2 * period.days),
            today.addDays(-period.days),
          ),
        ),
    ];

    final perfect = perfectStreakOf(habits, today);

    final currentStreak = habits
        .map((h) => h.currentStreak)
        .fold<int>(0, (a, b) => a > b ? a : b);
    final bestStreak = habits
        .map((h) => h.longestStreak)
        .fold<int>(0, (a, b) => a > b ? a : b);

    return HabitStats(
      dailyCounts: daily,
      monthly: monthly,
      weekday: weekday,
      hours: hours,
      hourSamples: hourSamples,
      streakSeries: streakSeries,
      perHabit: perHabit,
      perfectDays: perfectDays,
      perfectStreak: perfect.current,
      bestPerfectStreak: perfect.best,
      total: total,
      activeDays: daily.length,
      currentStreak: currentStreak,
      bestStreak: bestStreak,
      monthRate: monthRate,
      consistency: consistency,
      weekDone: weekDone,
      monthDone: monthDone,
      allDone: allDone,
    );
  }
}
