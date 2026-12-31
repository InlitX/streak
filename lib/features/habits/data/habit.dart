import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/utils/amount_format.dart';
import 'package:streak/features/habits/data/book_read.dart';
import 'package:streak/features/habits/data/completion.dart';
import 'package:streak/features/habits/data/quant_progress.dart';
import 'package:streak/features/habits/data/reminder.dart';
import 'package:streak/features/habits/data/substep.dart';
import 'package:streak/features/habits/data/vacation.dart';

enum HabitInterval { daily, weekly, monthly, weekdays, everyXDays }

extension HabitIntervalLabel on HabitInterval {
  String get label => switch (this) {
        HabitInterval.daily => 'Daily',
        HabitInterval.weekly => 'Weekly',
        HabitInterval.monthly => 'Monthly',
        HabitInterval.weekdays => 'Days',
        HabitInterval.everyXDays => 'Interval',
      };

  String get unit => switch (this) {
        HabitInterval.daily => 'day',
        HabitInterval.weekly => 'week',
        HabitInterval.monthly => 'month',
        HabitInterval.weekdays => 'day',
        HabitInterval.everyXDays => 'day',
      };

  bool get isDaySpecific =>
      this == HabitInterval.weekdays || this == HabitInterval.everyXDays;
}

enum ScheduleUnit { days, weeks, months }

enum ComebackTone { gentle, chance, hard, avoid }

enum HabitKind { positive, negative, quantitative }

enum QuantKind { generic, water, reading, time, scale }

typedef StreakRun = ({DateTime from, DateTime to, int length});

class Habit {
  Habit({
    required this.id,
    required this.name,
    required this.color,
    required this.order,
    this.icon = 'target',
    this.category = '',
    this.description = '',
    this.perDayTarget = 1,
    this.completions = const {},
    this.interval = HabitInterval.daily,
    this.targetFrequency = 1,
    this.scheduleWeekdays = const [],
    this.scheduleEvery = 2,
    this.scheduleUnit = ScheduleUnit.days,
    this.reminders = const [],
    this.coverPath = '',
    this.coverClarity = 100,
    this.coverSpot = Alignment.center,
    this.bareIcon = false,
    this.iconPhoto = '',
    this.kind = HabitKind.positive,
    this.dailyCost = 0,
    this.trackSpent = false,
    this.cleanGoal = 0,
    this.totalGoal = 0,
    this.unitLabel = '',
    this.incrementAmount = 1,
    this.quantKind = QuantKind.generic,
    this.bookCoverPath = '',
    this.bookPages = 0,
    this.bookSince,
    this.bookSkip = 0,
    this.bookStart = 0,
    this.readsBefore = 0,
    this.pastReads = const [],
    this.soundUri = '',
    this.soundName = '',
    this.focusMinutes = 25,
    this.focusBreakMinutes = 0,
    this.focusOnly = false,
    this.tracking = false,
    this.healthSteps = false,
    this.todoLink = '',
    this.keepReminding = false,
    this.anyAmount = false,
    this.atMost = false,
    this.emptyIsZero = false,
    this.anySteps = false,
    this.stepsNeeded = 1,
    this.difficulty = 0,
    this.startMinute = -1,
    this.durationMinutes = 0,
    this.moreTimes = const [],
    this.substeps = const [],
    this.vacations = const [],
    this.restDays = const [],
    this.pastRestDays = const {},
    this.missReasons = const {},
    this.pastGoals = const {},
    this.archivedAt,
    this.scheduleStart,
    this.fromLastDone = false,
    this.monthWeekday = false,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? AppClock.now();

  final String id;
  final String name;
  final String icon;
  final String category;
  final String description;
  final Color color;
  final int order;

  final double perDayTarget;
  final Map<String, Completion> completions;
  final HabitInterval interval;
  final int targetFrequency;

  final List<int> scheduleWeekdays;

  final int scheduleEvery;

  final ScheduleUnit scheduleUnit;

  int get scheduleSpanDays => switch (scheduleUnit) {
        ScheduleUnit.days => scheduleEvery,
        ScheduleUnit.weeks => scheduleEvery * 7,
        ScheduleUnit.months => scheduleEvery * 31,
      };

  final List<Reminder> reminders;

  bool isScheduledOn(DateTime date) => scheduledAt(date.epochDay);

  late final DateTime _scheduleFrom = (scheduleStart ?? createdAt).atMidnight;
  late final int _scheduleEpoch = _scheduleFrom.epochDay;

  bool scheduledAt(int epochDay) {
    switch (interval) {
      case HabitInterval.weekdays:
        return scheduleWeekdays.contains(epochWeekday(epochDay));
      case HabitInterval.everyXDays:
        if (scheduleEvery <= 0 || epochDay < _scheduleEpoch) return false;
        if (!fromLastDone && scheduleUnit != ScheduleUnit.months) {
          return (epochDay - _scheduleEpoch) % scheduleSpanDays == 0;
        }
        final day = epochDayDate(epochDay);
        final start = _scheduleFrom;
        if (fromLastDone) return _dueSinceLastDone(day, start);
        final months = (day.year - start.year) * 12 + day.month - start.month;
        if (months < 0 || months % scheduleEvery != 0) return false;
        if (monthWeekday) return _sameWeekdaySlot(day, start);
        final last = DateTime(day.year, day.month + 1, 0).day;
        return day.day == (start.day <= last ? start.day : last);
      case HabitInterval.daily:
      case HabitInterval.weekly:
      case HabitInterval.monthly:
        return true;
    }
  }

  bool _sameWeekdaySlot(DateTime day, DateTime start) {
    if (day.weekday != start.weekday) return false;
    final nth = (start.day - 1) ~/ 7;
    if (nth < 4) return (day.day - 1) ~/ 7 == nth;
    return day.day + 7 > DateTime(day.year, day.month + 1, 0).day;
  }

  bool isExpectedOn(DateTime date) {
    final day = date.atMidnight;
    final today = AppClock.today();
    if (interval != HabitInterval.everyXDays ||
        !fromLastDone ||
        scheduleEvery <= 0 ||
        !day.isAfter(today)) {
      return isScheduledOn(day);
    }
    final start = (scheduleStart ?? createdAt).atMidnight;
    if (day.isBefore(start)) return false;
    final last = _lastDoneBefore(day.epochDay);
    var due = last == null || last < start.epochDay
        ? start
        : _nextDueAfter(epochDayDate(last));
    if (due.isBefore(today)) due = today;
    for (var guard = 0; due.isBefore(day) && guard < 2000; guard++) {
      due = _nextDueAfter(due);
    }
    return due.epochDay == day.epochDay;
  }

  bool _dueSinceLastDone(DateTime day, DateTime start) {
    final last = _lastDoneBefore(day.epochDay);
    if (last == null || last < start.epochDay) return true;
    return !day.isBefore(_nextDueAfter(epochDayDate(last)));
  }

  int? _lastDoneBefore(int epochDay) {
    var low = 0;
    var high = _doneDays.length;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (_doneDays[mid] < epochDay) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low == 0 ? null : _doneDays[low - 1];
  }

  DateTime _nextDueAfter(DateTime done) {
    if (scheduleUnit != ScheduleUnit.months) {
      return done.addDays(scheduleSpanDays);
    }
    final month = DateTime(done.year, done.month + scheduleEvery);
    final last = DateTime(month.year, month.month + 1, 0).day;
    return DateTime(month.year, month.month, math.min(done.day, last));
  }

  late final List<int> _doneDays = [
    for (final day in _marked)
      if (completedAt(day)) day,
  ]..sort();

  final String coverPath;
  final int coverClarity;
  final Alignment coverSpot;
  final bool bareIcon;
  final String iconPhoto;
  final DateTime createdAt;

  final DateTime? scheduleStart;

  final bool fromLastDone;

  final bool monthWeekday;

  final HabitKind kind;
  final double dailyCost;

  final bool trackSpent;

  final int cleanGoal;

  final double totalGoal;

  final String unitLabel;
  final double incrementAmount;
  final QuantKind quantKind;

  final String bookCoverPath;

  final double bookPages;

  final DateTime? bookSince;

  final double bookSkip;

  final double bookStart;

  final int readsBefore;

  final List<BookRead> pastReads;

  bool get tracksBook =>
      kind == HabitKind.quantitative &&
      quantKind == QuantKind.reading &&
      bookPages > 0;

  late final BookProgress book = BookProgress.of(
    completions: completions.values,
    pages: bookPages,
    since: bookSince,
    skip: bookSkip,
    atPage: bookStart,
    before: readsBefore,
    past: pastReads,
  );

  List<BookRead> get finishedReads => tracksBook
      ? book.reads.where((read) => read.isFinished).toList()
      : pastReads;

  double get _readToday => completions[AppClock.today().dayKey]?.count ?? 0;

  Habit newBook(double pages) => copyWith(
        bookPages: pages,
        bookSince: AppClock.today(),
        bookSkip: _readToday,
        bookStart: 0,
        pastReads: finishedReads,
      );

  Habit atPage(double page) => copyWith(
        bookSince: AppClock.today(),
        bookSkip: _readToday,
        bookStart: page,
        pastReads: finishedReads,
      );

  Habit keepBook(Habit before) {
    if (!tracksBook || bookPages == before.bookPages) return this;
    if (before.bookPages <= 0 && !startedAt.isBefore(AppClock.today())) return this;
    return copyWith(
      bookSince: AppClock.today(),
      bookSkip: _readToday,
      bookStart: 0,
      pastReads: before.finishedReads,
    );
  }

  final String soundUri;
  final String soundName;

  final int focusMinutes;
  final int focusBreakMinutes;
  final bool focusOnly;

  final bool tracking;

  final bool healthSteps;

  bool get readsSteps => healthSteps && kind == HabitKind.quantitative;

  final String todoLink;

  List<String> get todoLinks =>
      todoLink.isEmpty ? const [] : todoLink.split(',');

  final bool keepReminding;

  final bool anyAmount;

  final bool atMost;

  final bool emptyIsZero;

  final bool anySteps;

  final int stepsNeeded;

  final int difficulty;

  static bool weighDifficulty = false;
  static int weekStart = DateTime.monday;
  static bool secondChances = false;
  static const chanceEvery = 30;
  static const chanceCap = 3;

  int get difficultyWeight => !weighDifficulty
      ? 2
      : switch (difficulty) {
          1 => 1,
          3 => 3,
          _ => 2,
        };

  bool silencesRemindersOn(DateTime date) =>
      !keepReminding &&
      kind != HabitKind.negative &&
      (isCompletedOn(date) || _periodMetOn(date));

  bool _periodMetOn(DateTime date) =>
      (interval == HabitInterval.weekly || interval == HabitInterval.monthly) &&
      !isPausedOn(date) &&
      (_periodDone[_periodOf(date.atMidnight)] ?? 0) >= targetFrequency;

  final int startMinute;
  final int durationMinutes;
  final List<(int, int)> moreTimes;

  static const dayMinutes = 24 * 60;

  bool get isPlanned => startMinute >= 0;

  List<(int, int)> get planTimes =>
      isPlanned ? [(startMinute, durationMinutes), ...moreTimes] : const [];

  int get endMinute =>
      (startMinute + durationMinutes).clamp(startMinute, dayMinutes);

  bool get isTimeAmount =>
      kind == HabitKind.quantitative && quantKind == QuantKind.time;

  bool get isScale =>
      kind == HabitKind.quantitative && quantKind == QuantKind.scale;

  String amountText(double value) => isTimeAmount
      ? formatMinutes(value)
      : isScale
          ? '${value.round()}/5'
          : formatAmount(value);

  bool get needsFocusSession =>
      focusOnly && (kind == HabitKind.positive || isTimeAmount) && substeps.isEmpty;

  bool blocksManualCheck(DateTime date, {bool fromFocus = false}) =>
      needsFocusSession && !fromFocus && (isTimeAmount || !isCompletedOn(date));

  final List<Substep> substeps;

  final List<VacationPeriod> vacations;

  final List<int> restDays;

  final Map<String, List<int>> pastRestDays;

  late final List<(int, List<int>)> _restSteps = [
    for (final entry in pastRestDays.entries) (dayKeyEpoch(entry.key), entry.value),
  ]..sort((a, b) => a.$1.compareTo(b.$1));

  List<int> _restDaysAt(int epochDay) {
    for (final (until, days) in _restSteps) {
      if (epochDay < until) return days;
    }
    return restDays;
  }

  Habit rememberRestDays(Habit before) {
    final old = before.restDays.toSet();
    if (old.length == restDays.toSet().length && old.containsAll(restDays)) {
      return this;
    }
    final today = AppClock.today();
    if (!startedAt.isBefore(today)) return this;
    final key = today.dayKey;
    if (pastRestDays.containsKey(key)) return this;
    return copyWith(pastRestDays: {...pastRestDays, key: before.restDays});
  }

  final Map<String, String> missReasons;

  final Map<String, double> pastGoals;

  late final List<(int, double)> _goalSteps = [
    for (final entry in pastGoals.entries) (dayKeyEpoch(entry.key), entry.value),
  ]..sort((a, b) => a.$1.compareTo(b.$1));

  double? _pastGoalAt(int epochDay) {
    for (final (until, goal) in _goalSteps) {
      if (epochDay < until) return goal;
    }
    return null;
  }

  double? pastGoalOn(DateTime date) =>
      pastGoals.isEmpty ? null : _pastGoalAt(date.epochDay);

  double goalOn(DateTime date) => pastGoalOn(date) ?? perDayTarget;

  double get _shownGoal => acceptsAnyAmount ? 0 : perDayTarget;

  Habit rememberGoal(Habit before) {
    if (kind != HabitKind.quantitative || before.kind != kind) {
      return pastGoals.isEmpty ? this : copyWith(pastGoals: const {});
    }
    final old = before._shownGoal;
    if (old == _shownGoal) return this;
    final today = AppClock.today();
    if (!startedAt.isBefore(today)) return this;
    final key = today.dayKey;
    if (pastGoals.containsKey(key)) return this;
    return copyWith(pastGoals: {...pastGoals, key: old});
  }

  final DateTime? archivedAt;

  bool get isArchived => archivedAt != null;

  bool get hasSubsteps => substeps.isNotEmpty;

  double get effectiveTarget =>
      hasSubsteps ? substeps.length.toDouble() : perDayTarget;

  bool isRestDay(DateTime date) => _restsAt(date.epochDay);

  bool _restsAt(int epochDay) =>
      (restDays.isNotEmpty || pastRestDays.isNotEmpty) &&
      _restDaysAt(epochDay).contains(epochWeekday(epochDay));

  bool ringsOnWeekday(int weekday) =>
      !restDays.contains(weekday) &&
      (interval != HabitInterval.weekdays ||
          scheduleWeekdays.isEmpty ||
          scheduleWeekdays.contains(weekday));

  late final List<(int, int?)> _breaks = [
    for (final period in vacations) (period.start.epochDay, period.end?.epochDay),
  ];

  bool isPausedOn(DateTime date) => pausedAt(date.epochDay);

  bool pausedAt(int epochDay) {
    if (_restsAt(epochDay)) return true;
    for (final (from, to) in _breaks) {
      if (epochDay >= from && epochDay <= (to ?? AppClock.todayEpoch())) return true;
    }
    return false;
  }

  bool isOffDay(DateTime date) => !isScheduledOn(date) || isPausedOn(date);

  bool get isOnVacation =>
      vacations.any((v) => v.isOngoing || v.contains(AppClock.today()));

  DateTime? get vacationEnd {
    final today = AppClock.today();
    DateTime? last;
    for (final v in vacations) {
      if (v.isOngoing) return null;
      if (v.contains(today) && (last == null || v.end!.isAfter(last))) last = v.end;
    }
    return last;
  }

  bool isVacationOn(DateTime date) =>
      isNeutralOn(date) && vacations.any((v) => v.contains(date));

  bool isNeutralOn(DateTime date) => neutralAt(date.epochDay);

  bool neutralAt(int epochDay) =>
      epochDay >= startedEpoch &&
      pausedAt(epochDay) &&
      !_marked.contains(epochDay);

  bool isSatisfiedOn(DateTime date) => satisfiedAt(date.epochDay);

  bool satisfiedAt(int epochDay) =>
      completedAt(epochDay) || _doneAheadOf(epochDay);

  bool isDoneAheadOn(DateTime date) => _aheadAt(date.epochDay);

  bool _aheadAt(int epochDay) =>
      !completedAt(epochDay) && _doneAheadOf(epochDay);

  bool _doneAheadOf(int epochDay) {
    final span = scheduleSpanDays;
    if (interval != HabitInterval.everyXDays || span <= 1 || fromLastDone) {
      return false;
    }
    for (var back = epochDay - 1; back > epochDay - span; back--) {
      if (back < startedEpoch) return false;
      if (scheduledAt(back)) return false;
      if (completedAt(back)) return true;
    }
    return false;
  }

  int _periodOf(DateTime day) => interval == HabitInterval.weekly
      ? _weekOf(day.epochDay)
      : day.year * 12 + day.month;

  static int _weekOf(int epochDay) =>
      epochDay - (epochWeekday(epochDay) - weekStart + 7) % 7;

  late final Map<int, int> _periodDone = _countPeriods();

  Map<int, int> _countPeriods() {
    if (interval != HabitInterval.weekly && interval != HabitInterval.monthly) {
      return const {};
    }
    final counts = <int, int>{};
    for (final day in _marked.followedBy(emptyDays)) {
      if (!completedAt(day)) continue;
      final period = interval == HabitInterval.weekly
          ? _weekOf(day)
          : _periodOf(epochDayDate(day));
      counts[period] = (counts[period] ?? 0) + 1;
    }
    return counts;
  }

  bool isCoveredOn(DateTime date) => coveredAt(date.epochDay);

  bool coveredAt(int epochDay) {
    if (interval == HabitInterval.daily || interval == HabitInterval.weekdays) {
      return false;
    }
    if (epochDay > AppClock.todayEpoch() || epochDay < startedEpoch) {
      return false;
    }
    if (interval == HabitInterval.weekly ||
        interval == HabitInterval.monthly) {
      if (pausedAt(epochDay) || completedAt(epochDay)) return false;
      final period = interval == HabitInterval.weekly
          ? _weekOf(epochDay)
          : _periodOf(epochDayDate(epochDay));
      return (_periodDone[period] ?? 0) >= targetFrequency;
    }
    final span = scheduleSpanDays;
    if (span <= 1) return false;
    if (scheduledAt(epochDay)) return _aheadAt(epochDay);
    for (var back = epochDay - 1; back > epochDay - span; back--) {
      if (back < startedEpoch) return false;
      if (completedAt(back)) return true;
      if (scheduledAt(back)) return false;
    }
    return false;
  }

  late final DateTime startedAt = _startedAt();
  late final int startedEpoch = startedAt.epochDay;

  late final Set<int> _marked = {for (final key in completions.keys) dayKeyEpoch(key)};

  late final Set<int> _done = {
    for (final entry in completions.entries)
      if (isDoneEntry(entry.value)) dayKeyEpoch(entry.key),
  };

  DateTime _startedAt() {
    final created = createdAt.atMidnight;
    var first = created.epochDay;
    for (final key in completions.keys) {
      final day = dayKeyEpoch(key);
      if (day < first) first = day;
    }
    return first == created.epochDay ? created : epochDayDate(first);
  }

  bool isCompletedOn(DateTime date) => completedAt(date.epochDay);

  bool completedAt(int epochDay) => kind == HabitKind.negative
      ? epochDay >= startedEpoch &&
          !_marked.contains(epochDay) &&
          epochDay <= AppClock.todayEpoch()
      : (_done.contains(epochDay) && epochDay <= AppClock.todayEpoch()) ||
          emptyDoneAt(epochDay);

  bool get countsEmpty => emptyIsZero && capsAmount;

  bool emptyDoneAt(int epochDay) =>
      countsEmpty &&
      epochDay >= startedEpoch &&
      epochDay < AppClock.todayEpoch() &&
      !_marked.contains(epochDay) &&
      scheduledAt(epochDay) &&
      !pausedAt(epochDay);

  late final List<int> emptyDays = [
    if (countsEmpty)
      for (var day = startedEpoch; day < AppClock.todayEpoch(); day++)
        if (emptyDoneAt(day)) day,
  ];

  bool isDoneEntry(Completion entry) {
    if (!hasSubsteps) {
      final past = pastGoals.isEmpty ? null : _pastGoalAt(dayKeyEpoch(entry.date));
      return reaches(entry.count, goal: past);
    }
    bool checked(Substep step) => entry.steps.contains(step.id);
    if (!anySteps) return substeps.every(checked);
    return substeps.where(checked).length >= stepsNeeded.clamp(1, substeps.length);
  }

  bool countsInStats(Completion entry) =>
      isDoneEntry(entry) || (!capsAmount && entry.count >= effectiveTarget);

  bool get hasGoal => perDayTarget > 0;

  bool get acceptsAnyAmount =>
      kind == HabitKind.quantitative && (anyAmount || !hasGoal);

  bool get capsAmount => atMost && kind == HabitKind.quantitative && hasGoal;

  bool reaches(double count, {double? goal}) {
    if (capsAmount) {
      final limit = goal ?? perDayTarget;
      return count > 0 && (limit <= 0 || count <= limit);
    }
    if (goal != null) return goal <= 0 ? count > 0 : count >= goal;
    return acceptsAnyAmount ? count > 0 : count >= perDayTarget;
  }

  QuantProgress progressFor(double count, {double? goal}) {
    if (capsAmount) return _capped(count, goal ?? perDayTarget);
    if (goal != null) {
      return goal <= 0
          ? QuantProgress(laps: count > 0 ? 1 : 0, fraction: 0)
          : QuantProgress.of(count: count, target: goal);
    }
    return acceptsAnyAmount && count > 0 && (!hasGoal || count < perDayTarget)
        ? const QuantProgress(laps: 1, fraction: 0)
        : QuantProgress.of(count: count, target: perDayTarget);
  }

  QuantProgress progressOn(DateTime date, double count) {
    final past = pastGoalOn(date);
    if (capsAmount) return _capped(count, past ?? effectiveTarget);
    if (past != null) return progressFor(count, goal: past);
    return hasGoal
        ? QuantProgress.of(count: count, target: effectiveTarget)
        : progressFor(count);
  }

  QuantProgress _capped(double count, double limit) =>
      reaches(count, goal: limit)
          ? const QuantProgress(laps: 1, fraction: 0)
          : QuantProgress(laps: 0, fraction: count > 0 ? 1 : 0);

  double fillTargetOn(DateTime date) {
    final target = pastGoalOn(date) ?? effectiveTarget;
    return target <= 0 ? 1.0 : target;
  }

  bool isRelapseOn(DateTime date) =>
      kind == HabitKind.negative && completions.containsKey(date.dayKey);

  bool get hasCost => kind == HabitKind.negative && dailyCost > 0;

  late final int cleanDays = _cleanDays();

  int _cleanDays() {
    if (kind != HabitKind.negative) return 0;
    final floor = startedAt;
    final span = AppClock.today().epochDay - floor.epochDay + 1;
    if (span <= 0) return 0;
    return span - _relapsesSince(floor);
  }

  int _relapsesSince(DateTime floor) {
    final today = AppClock.today();
    var relapses = 0;
    for (final entry in completions.values) {
      final day = parseDayKey(entry.date);
      if (!day.isBefore(floor) && !day.isAfter(today)) relapses++;
    }
    return relapses;
  }

  double get moneySaved => hasCost ? cleanDays * dailyCost : 0;

  bool get logsSpent => kind == HabitKind.negative && trackSpent;

  bool get hasCleanGoal => kind == HabitKind.negative && cleanGoal > 0;

  bool get hasTotalGoal => kind != HabitKind.negative && totalGoal > 0;

  late final double totalDone = _totalDone();

  double _totalDone() {
    var total = 0.0;
    for (final entry in completions.values) {
      if (kind == HabitKind.quantitative) {
        total += entry.count;
      } else if (isDoneEntry(entry)) {
        total++;
      }
    }
    return total;
  }

  late final double moneySpent = _moneySpent();

  double _moneySpent() {
    if (kind != HabitKind.negative) return 0;
    var total = 0.0;
    for (final entry in completions.values) {
      total += entry.spent;
    }
    return total;
  }

  late final int totalCompletions = _totalCompletions();

  int _totalCompletions() {
    return completions.values.where(isDoneEntry).length + emptyDays.length;
  }

  bool get isDoneForNow {
    if (kind == HabitKind.negative) return false;
    final now = AppClock.now();
    return isOffDay(now) || isCompletedOn(now) || isCoveredOn(now);
  }

  double _dayValue(int epochDay) {
    if (epochDay < startedEpoch || epochDay > AppClock.todayEpoch()) return 0;
    final marked = _marked.contains(epochDay);
    if (kind == HabitKind.negative) return marked ? 0.0 : 1.0;
    if (!marked) return emptyDoneAt(epochDay) ? 1 : 0;
    if (_done.contains(epochDay)) return 1;
    if (capsAmount) return 0;
    final date = epochDayDate(epochDay);
    final entry = completions[date.dayKey];
    if (entry == null) return 0;
    return (entry.count / fillTargetOn(date)).clamp(0.0, 1.0);
  }

  late final double strength = _strength();

  double _strength() {
    if (completions.isEmpty && !countsEmpty && kind != HabitKind.negative) {
      return 0;
    }
    final now = AppClock.todayEpoch();
    const halfLife = 12.0;
    const window = 90;
    var score = 0.0;
    var norm = 0.0;
    for (var i = 0; i < window; i++) {
      final day = now - i;
      if (!_weighs(day)) {
        continue;
      }
      final weight = math.pow(0.5, i / halfLife).toDouble();
      norm += weight;
      score += weight * _dayValue(day);
    }
    return norm == 0 ? 0 : (score / norm).clamp(0.0, 1.0);
  }

  late final int consistency = (strength * 100).round();

  bool _weighs(int epochDay) =>
      epochDay >= startedEpoch &&
      scheduledAt(epochDay) &&
      !neutralAt(epochDay) &&
      !coveredAt(epochDay);

  ({double done, int days}) tally(DateTime from, DateTime to) {
    var done = 0.0;
    var days = 0;
    final end = to.epochDay;
    for (var day = from.epochDay; day <= end; day++) {
      if (!_weighs(day)) continue;
      days++;
      done += _dayValue(day);
    }
    return (done: done, days: days);
  }

  int _countInRange(DateTime start, DateTime end) {
    var count = 0;
    final last = end.epochDay;
    for (var day = start.epochDay; day <= last; day++) {
      if (completedAt(day)) count++;
    }
    return count;
  }

  bool isPausedThrough(DateTime start, DateTime end) =>
      pausedThrough(start.epochDay, end.epochDay);

  bool pausedThrough(int start, int end) {
    if (vacations.isEmpty || end < startedEpoch) return false;
    for (var day = start; day <= end; day++) {
      if (!pausedAt(day)) return false;
    }
    return true;
  }

  bool get usesChances =>
      secondChances &&
      kind != HabitKind.negative &&
      !tracking &&
      (interval == HabitInterval.daily ||
          interval == HabitInterval.weekdays ||
          interval == HabitInterval.everyXDays);

  late final ({
    int current,
    int best,
    int left,
    List<DateTime> saved,
    Set<int> used,
  })? _chances = _chanceRun();

  int get chancesLeft => _chances?.left ?? 0;

  List<DateTime> get savedDays => _chances?.saved ?? const [];

  bool isChanceDay(DateTime date) => chanceAt(date.epochDay);

  bool chanceAt(int epochDay) => _chances?.used.contains(epochDay) ?? false;

  static bool missFollowable(
    HabitKind kind,
    HabitInterval interval, {
    bool tracking = false,
  }) =>
      !tracking &&
      (kind == HabitKind.negative ||
          interval == HabitInterval.daily ||
          interval == HabitInterval.weekdays ||
          interval == HabitInterval.everyXDays);

  bool get canFollowMisses =>
      missFollowable(kind, interval, tracking: tracking);

  bool get followsMisses =>
      canFollowMisses && reminders.any((reminder) => reminder.afterMiss);

  static const hardSlips = 4;
  static const hardSpanDays = 14;

  bool countsOn(DateTime date) =>
      kind == HabitKind.negative ? !isPausedOn(date) : !isOffDay(date);

  DateTime? dueBefore(DateTime date) {
    var cursor = date.atMidnight;
    for (var step = 0; step < 400; step++) {
      cursor = cursor.addDays(-1);
      if (cursor.isBefore(startedAt)) return null;
      if (countsOn(cursor)) return cursor;
    }
    return null;
  }

  bool slipsOn(DateTime date) {
    final day = date.atMidnight;
    if (day.isBefore(startedAt) ||
        day.isAfter(AppClock.today()) ||
        !countsOn(day)) {
      return false;
    }
    return kind == HabitKind.negative
        ? isRelapseOn(day)
        : !isSatisfiedOn(day) && !isCoveredOn(day);
  }

  ComebackTone? comebackOn(DateTime date) {
    if (!canFollowMisses) return null;
    final day = date.atMidnight;
    final today = AppClock.today();
    if (day.isBefore(today) || !countsOn(day)) return null;
    if (day.isAtSameMomentAs(today) &&
        (kind == HabitKind.negative ? isRelapseOn(day) : isCompletedOn(day))) {
      return null;
    }
    final missed = dueBefore(day);
    if (missed == null || !slipsOn(missed)) return null;
    final earlier = dueBefore(missed);
    if (earlier != null && slipsOn(earlier)) return null;
    if (kind == HabitKind.negative) return ComebackTone.avoid;
    if (_savedByChance(missed, earlier)) return ComebackTone.chance;
    var slips = 0;
    for (var back = 0; back < hardSpanDays; back++) {
      if (slipsOn(missed.addDays(-back))) slips++;
    }
    return slips >= hardSlips ? ComebackTone.hard : ComebackTone.gentle;
  }

  bool _savedByChance(DateTime missed, DateTime? earlier) {
    if (!usesChances) return false;
    if (missed.isBefore(AppClock.today())) return isChanceDay(missed);
    return chancesLeft > 0 && (earlier == null || !isChanceDay(earlier));
  }

  ({
    int current,
    int best,
    int left,
    List<DateTime> saved,
    Set<int> used,
  })? _chanceRun() {
    if (!usesChances) return null;
    final today = AppClock.todayEpoch();
    final daily = interval == HabitInterval.daily;
    var run = 0;
    var best = 0;
    var bank = 0;
    var missed = false;
    var saved = <int>[];
    final used = <int>{};
    for (var day = startedEpoch; day <= today; day++) {
      if (neutralAt(day) || (!daily && !scheduledAt(day))) continue;
      if (daily ? completedAt(day) : satisfiedAt(day)) {
        run++;
        if (run > best) best = run;
        if (run % chanceEvery == 0 && bank < chanceCap) bank++;
        missed = false;
        continue;
      }
      if (day == today) continue;
      if (!missed && bank > 0) {
        bank--;
        missed = true;
        saved.add(day);
        used.add(day);
        continue;
      }
      if (missed && saved.isNotEmpty) used.remove(saved.last);
      run = 0;
      bank = 0;
      missed = false;
      saved = [];
    }
    return (
      current: run,
      best: best,
      left: bank,
      saved: [for (final day in saved) epochDayDate(day)],
      used: used,
    );
  }

  late final int currentStreak = _currentStreak();

  int _currentStreak() {
    if (_chances case final chances?) return chances.current;
    if (kind == HabitKind.negative) return _runUntil(AppClock.todayEpoch());

    if (completions.isEmpty && !countsEmpty) return 0;
    final now = AppClock.now();

    switch (interval) {
      case HabitInterval.daily:
        final today = now.epochDay;
        return _runUntil(completedAt(today) || neutralAt(today) ? today : today - 1);

      case HabitInterval.weekly:
        var first = now.startOfWeek(weekStart);
        var streak = 0;
        if (_countInRange(first, first.addDays(6)) >= targetFrequency) {
          streak++;
        }
        first = first.addDays(-7);
        while (true) {
          final end = first.addDays(6);
          if (_countInRange(first, end) >= targetFrequency) {
            streak++;
          } else if (!isPausedThrough(first, end)) {
            break;
          }
          first = first.addDays(-7);
        }
        return streak;

      case HabitInterval.monthly:
        var monthStart = DateTime(now.year, now.month, 1);
        final monthEnd =
            DateTime(now.year, now.month + 1, 1).addDays(-1);
        var streak = 0;
        if (_countInRange(monthStart, monthEnd) >= targetFrequency) streak++;
        monthStart = DateTime(monthStart.year, monthStart.month - 1, 1);
        while (true) {
          final end = DateTime(monthStart.year, monthStart.month + 1, 1)
              .addDays(-1);
          if (_countInRange(monthStart, end) >= targetFrequency) {
            streak++;
          } else if (!isPausedThrough(monthStart, end)) {
            break;
          }
          monthStart = DateTime(monthStart.year, monthStart.month - 1, 1);
        }
        return streak;

      case HabitInterval.weekdays:
      case HabitInterval.everyXDays:
        return _daySpecificCurrentStreak();
    }
  }

  int _runUntil(int epochDay) {
    var streak = 0;
    for (var day = epochDay; day >= startedEpoch; day--) {
      if (neutralAt(day)) continue;
      if (!completedAt(day)) break;
      streak++;
    }
    return streak;
  }

  int _daySpecificCurrentStreak() {
    final today = AppClock.todayEpoch();
    var streak = 0;
    for (var day = today; day >= startedEpoch; day--) {
      if (neutralAt(day) || !scheduledAt(day)) continue;
      if (satisfiedAt(day)) {
        streak++;
      } else if (day != today) {
        break;
      }
    }
    return streak;
  }

  int _daySpecificLongestStreak() {
    final end = AppClock.todayEpoch();
    var best = 0;
    var run = 0;
    for (var day = startedEpoch; day <= end; day++) {
      if (neutralAt(day) || !scheduledAt(day)) continue;
      if (satisfiedAt(day)) {
        run++;
        if (run > best) best = run;
      } else {
        run = 0;
      }
    }
    return best;
  }

  late final int longestStreak = _longestStreak();

  int _dailyBest() {
    final today = AppClock.todayEpoch();
    var best = 0;
    var run = 0;
    for (var day = startedEpoch; day <= today; day++) {
      if (neutralAt(day)) continue;
      if (completedAt(day)) {
        run++;
        if (run > best) best = run;
      } else {
        run = 0;
      }
    }
    return best;
  }

  int _longestStreak() {
    if (_chances case final chances?) return chances.best;
    if (kind == HabitKind.negative) return _dailyBest();

    if (completions.isEmpty && !countsEmpty) return 0;
    if (interval == HabitInterval.daily) return _dailyBest();
    var low = countsEmpty
        ? startedEpoch
        : dayKeyEpoch(completions.keys.first);
    var high = countsEmpty ? AppClock.todayEpoch() : low;
    for (final key in completions.keys) {
      final day = dayKeyEpoch(key);
      if (day < low) low = day;
      if (day > high) high = day;
    }
    final first = epochDayDate(low);
    final last = epochDayDate(high);

    switch (interval) {
      case HabitInterval.daily:
        return _dailyBest();

      case HabitInterval.weekly:
        var start = first.startOfWeek(weekStart);
        final end = last.startOfWeek(weekStart).addDays(6);
        var best = 0;
        var run = 0;
        while (!start.isAfter(end)) {
          if (_countInRange(start, start.addDays(6)) >=
              targetFrequency) {
            run++;
          } else if (!isPausedThrough(start, start.addDays(6))) {
            run = 0;
          }
          if (run > best) best = run;
          start = start.addDays(7);
        }
        return best;

      case HabitInterval.monthly:
        var start = DateTime(first.year, first.month, 1);
        final end = DateTime(last.year, last.month + 1, 1).addDays(-1);
        var best = 0;
        var run = 0;
        while (!start.isAfter(end)) {
          final mEnd = DateTime(start.year, start.month + 1, 1)
              .addDays(-1);
          if (_countInRange(start, mEnd) >= targetFrequency) {
            run++;
          } else if (!isPausedThrough(start, mEnd)) {
            run = 0;
          }
          if (run > best) best = run;
          start = DateTime(start.year, start.month + 1, 1);
        }
        return best;

      case HabitInterval.weekdays:
      case HabitInterval.everyXDays:
        return _daySpecificLongestStreak();
    }
  }

  late final List<StreakRun> streakRuns = _streakRuns();

  List<StreakRun> _streakRuns() {
    final runs = <StreakRun>[];
    final today = AppClock.todayEpoch();
    int? from;
    var to = 0;
    var length = 0;
    void grow(int start, int end) {
      from ??= start;
      to = end;
      length++;
    }

    void close() {
      final start = from;
      if (start != null) {
        runs.add((
          from: epochDayDate(start),
          to: epochDayDate(to < today ? to : today),
          length: length,
        ));
      }
      from = null;
      length = 0;
    }

    final periodic = kind != HabitKind.negative &&
        (interval == HabitInterval.weekly || interval == HabitInterval.monthly);
    if (!periodic) {
      final everyDay =
          kind == HabitKind.negative || interval == HabitInterval.daily;
      for (var day = startedEpoch; day <= today; day++) {
        if (neutralAt(day) || (!everyDay && !scheduledAt(day))) continue;
        if (everyDay ? completedAt(day) : satisfiedAt(day)) {
          grow(day, day);
        } else if (day != today && !chanceAt(day)) {
          close();
        }
      }
      close();
      return runs;
    }

    final weekly = interval == HabitInterval.weekly;
    final last = epochDayDate(today);
    var start = weekly
        ? startedAt.startOfWeek(weekStart)
        : DateTime(startedAt.year, startedAt.month);
    while (!start.isAfter(last)) {
      final next =
          weekly ? start.addDays(7) : DateTime(start.year, start.month + 1);
      final end = next.addDays(-1);
      if (_countInRange(start, end) >= targetFrequency) {
        grow(start.epochDay, end.epochDay);
      } else if (!end.isAfter(last) && !isPausedThrough(start, end)) {
        close();
      }
      start = next;
    }
    close();
    return runs;
  }

  Habit copyWith({
    String? name,
    String? icon,
    String? category,
    String? description,
    Color? color,
    int? order,
    double? perDayTarget,
    Map<String, Completion>? completions,
    HabitInterval? interval,
    int? targetFrequency,
    List<int>? scheduleWeekdays,
    int? scheduleEvery,
    ScheduleUnit? scheduleUnit,
    List<Reminder>? reminders,
    String? coverPath,
    int? coverClarity,
    Alignment? coverSpot,
    bool? bareIcon,
    String? iconPhoto,
    HabitKind? kind,
    double? dailyCost,
    bool? trackSpent,
    int? cleanGoal,
    double? totalGoal,
    String? unitLabel,
    double? incrementAmount,
    QuantKind? quantKind,
    String? bookCoverPath,
    double? bookPages,
    DateTime? bookSince,
    double? bookSkip,
    double? bookStart,
    int? readsBefore,
    List<BookRead>? pastReads,
    String? soundUri,
    String? soundName,
    int? focusMinutes,
    int? focusBreakMinutes,
    bool? focusOnly,
    bool? tracking,
    bool? healthSteps,
    String? todoLink,
    bool? keepReminding,
    bool? anyAmount,
    bool? atMost,
    bool? emptyIsZero,
    bool? anySteps,
    int? stepsNeeded,
    int? difficulty,
    int? startMinute,
    int? durationMinutes,
    List<(int, int)>? moreTimes,
    List<Substep>? substeps,
    List<VacationPeriod>? vacations,
    List<int>? restDays,
    Map<String, List<int>>? pastRestDays,
    Map<String, String>? missReasons,
    Map<String, double>? pastGoals,
    DateTime? archivedAt,
    bool clearArchived = false,
    DateTime? scheduleStart,
    bool clearScheduleStart = false,
    bool? fromLastDone,
    bool? monthWeekday,
    DateTime? createdAt,
  }) {
    return Habit(
      id: id,
      name: name ?? this.name,
      icon: icon ?? this.icon,
      category: category ?? this.category,
      description: description ?? this.description,
      color: color ?? this.color,
      order: order ?? this.order,
      perDayTarget: perDayTarget ?? this.perDayTarget,
      completions: completions ?? this.completions,
      interval: interval ?? this.interval,
      targetFrequency: targetFrequency ?? this.targetFrequency,
      scheduleWeekdays: scheduleWeekdays ?? this.scheduleWeekdays,
      scheduleEvery: scheduleEvery ?? this.scheduleEvery,
      scheduleUnit: scheduleUnit ?? this.scheduleUnit,
      reminders: reminders ?? this.reminders,
      coverPath: coverPath ?? this.coverPath,
      coverClarity: coverClarity ?? this.coverClarity,
      coverSpot: coverSpot ?? this.coverSpot,
      bareIcon: bareIcon ?? this.bareIcon,
      iconPhoto: iconPhoto ?? this.iconPhoto,
      kind: kind ?? this.kind,
      dailyCost: dailyCost ?? this.dailyCost,
      trackSpent: trackSpent ?? this.trackSpent,
      cleanGoal: cleanGoal ?? this.cleanGoal,
      totalGoal: totalGoal ?? this.totalGoal,
      unitLabel: unitLabel ?? this.unitLabel,
      incrementAmount: incrementAmount ?? this.incrementAmount,
      quantKind: quantKind ?? this.quantKind,
      bookCoverPath: bookCoverPath ?? this.bookCoverPath,
      bookPages: bookPages ?? this.bookPages,
      bookSince: bookSince ?? this.bookSince,
      bookSkip: bookSkip ?? this.bookSkip,
      bookStart: bookStart ?? this.bookStart,
      readsBefore: readsBefore ?? this.readsBefore,
      pastReads: pastReads ?? this.pastReads,
      soundUri: soundUri ?? this.soundUri,
      soundName: soundName ?? this.soundName,
      focusMinutes: focusMinutes ?? this.focusMinutes,
      focusOnly: focusOnly ?? this.focusOnly,
      tracking: tracking ?? this.tracking,
      healthSteps: healthSteps ?? this.healthSteps,
      todoLink: todoLink ?? this.todoLink,
      keepReminding: keepReminding ?? this.keepReminding,
      anyAmount: anyAmount ?? this.anyAmount,
      atMost: atMost ?? this.atMost,
      emptyIsZero: emptyIsZero ?? this.emptyIsZero,
      anySteps: anySteps ?? this.anySteps,
      stepsNeeded: stepsNeeded ?? this.stepsNeeded,
      difficulty: difficulty ?? this.difficulty,
      focusBreakMinutes: focusBreakMinutes ?? this.focusBreakMinutes,
      startMinute: startMinute ?? this.startMinute,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      moreTimes: moreTimes ?? this.moreTimes,
      substeps: substeps ?? this.substeps,
      vacations: vacations ?? this.vacations,
      restDays: restDays ?? this.restDays,
      pastRestDays: pastRestDays ?? this.pastRestDays,
      missReasons: missReasons ?? this.missReasons,
      pastGoals: pastGoals ?? this.pastGoals,
      archivedAt: clearArchived ? null : (archivedAt ?? this.archivedAt),
      scheduleStart: clearScheduleStart
          ? null
          : (scheduleStart ?? this.scheduleStart),
      fromLastDone: fromLastDone ?? this.fromLastDone,
      monthWeekday: monthWeekday ?? this.monthWeekday,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Habit rebuildId(String id, {int? order}) => Habit.fromMap({
        ...toMap(),
        'id': id,
        if (order != null) 'order': order,
      });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'icon': icon,
        'category': category,
        'description': description,
        'color': color.toARGB32(),
        'order': order,
        'numberOfCompletionsPerDay': perDayTarget,
        'completions':
            completions.map((key, value) => MapEntry(key, value.toMap())),
        'interval': interval.index,
        'targetFrequency': targetFrequency,
        'scheduleWeekdays': scheduleWeekdays,
        'scheduleEvery': scheduleEvery,
        'scheduleUnit': scheduleUnit.index,
        'reminders': reminders.map((r) => r.toMap()).toList(),
        'coverPath': coverPath,
        'coverClarity': coverClarity,
        if (coverSpot != Alignment.center) 'coverSpot': [coverSpot.x, coverSpot.y],
        if (bareIcon) 'bareIcon': true,
        if (iconPhoto.isNotEmpty) 'iconPhoto': iconPhoto,
        'createdAt': createdAt.toIso8601String(),
        if (scheduleStart != null) 'scheduleStart': scheduleStart!.dayKey,
        if (fromLastDone) 'fromLastDone': true,
        if (monthWeekday) 'monthWeekday': true,
        'kind': kind.index,
        'dailyCost': dailyCost,
        if (trackSpent) 'trackSpent': true,
        if (cleanGoal > 0) 'cleanGoal': cleanGoal,
        if (totalGoal > 0) 'totalGoal': totalGoal,
        'unitLabel': unitLabel,
        'incrementAmount': incrementAmount,
        'quantKind': quantKind.index,
        'bookCoverPath': bookCoverPath,
        if (bookPages > 0) 'bookPages': bookPages,
        if (bookSince != null) 'bookSince': bookSince!.dayKey,
        if (bookSkip > 0) 'bookSkip': bookSkip,
        if (bookStart > 0) 'bookStart': bookStart,
        if (readsBefore > 0) 'readsBefore': readsBefore,
        if (pastReads.isNotEmpty)
          'pastReads': pastReads.map((read) => read.toMap()).toList(),
        if (soundUri.isNotEmpty) 'soundUri': soundUri,
        if (soundUri.isNotEmpty) 'soundName': soundName,
        'focusMinutes': focusMinutes,
        'focusBreakMinutes': focusBreakMinutes,
        'focusOnly': focusOnly,
        'tracking': tracking,
        if (healthSteps) 'healthSteps': true,
        if (todoLink.isNotEmpty) 'todoLink': todoLink,
        if (keepReminding) 'keepReminding': true,
        'anyAmount': anyAmount,
        if (atMost) 'atMost': true,
        if (emptyIsZero) 'emptyIsZero': true,
        'anySteps': anySteps,
        'stepsNeeded': stepsNeeded,
        'difficulty': difficulty,
        'startMinute': startMinute,
        'durationMinutes': durationMinutes,
        if (moreTimes.isNotEmpty)
          'moreTimes': [for (final (start, minutes) in moreTimes) [start, minutes]],
        'substeps': substeps.map((s) => s.toMap()).toList(),
        'vacations': vacations.map((v) => v.toMap()).toList(),
        'restDays': restDays,
        if (pastRestDays.isNotEmpty) 'pastRestDays': pastRestDays,
        if (missReasons.isNotEmpty) 'missReasons': missReasons,
        if (pastGoals.isNotEmpty) 'pastGoals': pastGoals,
        if (archivedAt != null) 'archivedAt': archivedAt!.toIso8601String(),
      };

  factory Habit.fromMap(Map<String, dynamic> map) => Habit(
        id: map['id'] as String,
        name: map['name'] as String,
        icon: (map['icon'] ?? 'target') as String,
        category: (map['category'] ?? '') as String,
        description: (map['description'] ?? '') as String,
        color: Color(map['color'] as int),
        order: (map['order'] ?? 0) as int,
        perDayTarget:
            ((map['numberOfCompletionsPerDay'] ?? 1) as num).toDouble(),
        completions: (map['completions'] as Map?)?.map(
              (key, value) => MapEntry(
                key as String,
                Completion.fromMap(Map<String, dynamic>.from(value as Map)),
              ),
            ) ??
            const {},
        interval: HabitInterval.values[(map['interval'] ?? 0) as int],
        targetFrequency: math.max(1, (map['targetFrequency'] ?? 1) as int),
        scheduleWeekdays: (map['scheduleWeekdays'] as List?)
                ?.map((e) => e as int)
                .toList() ??
            const [],
        scheduleEvery: (map['scheduleEvery'] ?? 2) as int,
        scheduleUnit: ScheduleUnit.values[((map['scheduleUnit'] ?? 0) as num)
            .toInt()
            .clamp(0, ScheduleUnit.values.length - 1)],
        reminders: map['reminders'] == null
            ? const []
            : (map['reminders'] as List)
                .map((r) => Reminder.fromMap(Map<String, dynamic>.from(r as Map)))
                .toList(),
        coverPath: (map['coverPath'] ?? '') as String,
        coverClarity: ((map['coverClarity'] ?? 100) as num).toInt(),
        coverSpot: _spotFrom(map['coverSpot']),
        bareIcon: map['bareIcon'] == true,
        iconPhoto: (map['iconPhoto'] ?? '') as String,
        createdAt: map['createdAt'] != null
            ? DateTime.tryParse(map['createdAt'] as String)
            : null,
        scheduleStart: map['scheduleStart'] is String
            ? parseDayKey(map['scheduleStart'] as String)
            : null,
        fromLastDone: map['fromLastDone'] == true,
        monthWeekday: map['monthWeekday'] == true,
        kind: HabitKind.values[(map['kind'] ?? 0) as int],
        dailyCost: ((map['dailyCost'] ?? 0) as num).toDouble(),
        trackSpent: map['trackSpent'] == true,
        cleanGoal: (map['cleanGoal'] as num?)?.toInt() ?? 0,
        totalGoal: (map['totalGoal'] as num?)?.toDouble() ?? 0,
        unitLabel: (map['unitLabel'] ?? '') as String,
        incrementAmount: ((map['incrementAmount'] ?? 1) as num).toDouble(),
        quantKind: QuantKind.values[(map['quantKind'] ?? 0) as int],
        bookCoverPath: (map['bookCoverPath'] ?? '') as String,
        bookPages: (map['bookPages'] as num?)?.toDouble() ?? 0,
        bookSince: map['bookSince'] is String
            ? parseDayKey(map['bookSince'] as String)
            : null,
        bookSkip: (map['bookSkip'] as num?)?.toDouble() ?? 0,
        bookStart: (map['bookStart'] as num?)?.toDouble() ?? 0,
        readsBefore: (map['readsBefore'] as num?)?.toInt() ?? 0,
        pastReads: map['pastReads'] == null
            ? const []
            : (map['pastReads'] as List)
                .map((r) => BookRead.fromMap(Map<String, dynamic>.from(r as Map)))
                .toList(),
        soundUri: (map['soundUri'] ?? '') as String,
        soundName: (map['soundName'] ?? '') as String,
        focusMinutes: ((map['focusMinutes'] ?? 25) as num).toInt(),
        focusBreakMinutes:
            ((map['focusBreakMinutes'] ?? 0) as num).toInt(),
        focusOnly: (map['focusOnly'] ?? false) as bool,
        tracking: (map['tracking'] ?? false) as bool,
        healthSteps: map['healthSteps'] == true,
        todoLink: (map['todoLink'] ?? '') as String,
        keepReminding: map['keepReminding'] == true,
        anyAmount: (map['anyAmount'] ?? false) as bool,
        atMost: map['atMost'] == true,
        emptyIsZero: map['emptyIsZero'] == true,
        anySteps: (map['anySteps'] ?? false) as bool,
        stepsNeeded: (map['stepsNeeded'] as num?)?.toInt() ?? 1,
        difficulty: ((map['difficulty'] ?? 0) as num).toInt().clamp(0, 3),
        startMinute: ((map['startMinute'] ?? -1) as num).toInt(),
        durationMinutes: ((map['durationMinutes'] ?? 0) as num).toInt(),
        moreTimes: [
          for (final time in (map['moreTimes'] as List?) ?? const [])
            if (time is List && time.length == 2)
              ((time[0] as num).toInt(), (time[1] as num).toInt()),
        ],
        substeps: map['substeps'] == null ||
                (map['kind'] ?? 0) != HabitKind.positive.index
            ? const []
            : (map['substeps'] as List)
                .map((s) => Substep.fromMap(Map<String, dynamic>.from(s as Map)))
                .toList(),
        vacations: map['vacations'] == null
            ? const []
            : (map['vacations'] as List)
                .map((v) =>
                    VacationPeriod.fromMap(Map<String, dynamic>.from(v as Map)))
                .toList(),
        restDays:
            (map['restDays'] as List?)?.map((e) => e as int).toList() ?? const [],
        pastRestDays: map['pastRestDays'] == null
            ? const {}
            : (map['pastRestDays'] as Map).map(
                (key, value) => MapEntry(
                  key as String,
                  (value as List).map((e) => e as int).toList(),
                ),
              ),
        missReasons: map['missReasons'] == null
            ? const {}
            : Map<String, String>.from(map['missReasons'] as Map),
        pastGoals: map['pastGoals'] == null
            ? const {}
            : (map['pastGoals'] as Map).map(
                (key, value) => MapEntry(key as String, (value as num).toDouble()),
              ),
        archivedAt: map['archivedAt'] == null
            ? null
            : DateTime.tryParse(map['archivedAt'] as String),
      );

  String toJson() => json.encode(toMap());

  factory Habit.fromJson(String source) =>
      Habit.fromMap(json.decode(source) as Map<String, dynamic>);
}

Alignment _spotFrom(Object? saved) {
  if (saved is! List || saved.length != 2) return Alignment.center;
  final x = saved[0], y = saved[1];
  if (x is! num || y is! num) return Alignment.center;
  return Alignment(
    x.toDouble().clamp(-1.0, 1.0),
    y.toDouble().clamp(-1.0, 1.0),
  );
}
