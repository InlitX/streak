import 'package:flutter_test/flutter_test.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/focus/data/focus_session.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/room/data/coin_ledger.dart';
import 'package:streak/features/todos/data/todo.dart';

import 'support/app_harness.dart';

Habit _habit({
  required String id,
  required List<DateTime> done,
  bool tracking = false,
  List<int> weekdays = const [],
}) =>
    testHabit(
      id: id,
      name: id,
      done: done,
      interval: weekdays.isEmpty ? HabitInterval.daily : HabitInterval.weekdays,
      scheduleWeekdays: weekdays,
    ).copyWith(tracking: tracking);

FocusSession _session(DateTime day, int minutes) => FocusSession(
  id: '${day.dayKey}-$minutes',
  habitId: 'h',
  targetMinutes: minutes,
  seconds: minutes * 60,
  completed: true,
  startedAt: day,
);

void main() {
  useEmptyStore();

  final today = AppClock.today();
  final yesterday = today.subtract(const Duration(days: 1));

  test('every check is worth ten points', () {
    final ledger = CoinLedger.of([
      _habit(id: 'a', done: [today, yesterday]),
    ], const [], const []);
    expect(ledger.checks, 2);
    expect(ledger.earned, 2 * 10 + 2 * 25);
  });

  test('archived habits keep their coins but stop counting after', () {
    final ledger = CoinLedger.of([
      _habit(
        id: 'a',
        done: [yesterday, today],
      ).copyWith(archivedAt: yesterday),
      _habit(id: 'b', done: [today]),
    ], const [], const []);
    expect(ledger.checks, 2);
    expect(ledger.perfectDays, 1);
  });

  test('tracking habits earn nothing', () {
    final ledger = CoinLedger.of([
      _habit(id: 'a', done: [today], tracking: true),
    ], const [], const []);
    expect(ledger.checks, 0);
    expect(ledger.earned, 0);
  });

  test('every focus minute counts', () {
    final ledger = CoinLedger.of(const [], [
      _session(today, 50),
      _session(today, 40),
      _session(yesterday, 20),
    ], const []);
    expect(ledger.focusMinutes, 50 + 40 + 20);
  });

  test('a perfect day needs every habit that was due', () {
    final partial = CoinLedger.of([
      _habit(id: 'a', done: [today]),
      _habit(id: 'b', done: const []),
    ], const [], const []);
    expect(partial.perfectDays, 0);

    final full = CoinLedger.of([
      _habit(id: 'a', done: [today]),
      _habit(id: 'b', done: [today]),
    ], const [], const []);
    expect(full.perfectDays, 1);
  });

  test('a habit that was not due does not spoil the day', () {
    final ledger = CoinLedger.of([
      _habit(id: 'a', done: [today]),
      _habit(id: 'b', done: const [], weekdays: [today.weekday % 7 + 1]),
    ], const [], const []);
    expect(ledger.perfectDays, 1);
  });

  test('finished to-dos and long streaks pay too', () {
    final ledger = CoinLedger.of(
      [_habit(id: 'a', done: lastDays(40))],
      const [],
      [
        Todo(id: 't1', text: 'one', createdAt: today, done: true),
        Todo(id: 't2', text: 'two', createdAt: today),
      ],
    );
    expect(ledger.todos, 1);
    expect(ledger.milestones, 30 + 60 + 150);
  });
}
