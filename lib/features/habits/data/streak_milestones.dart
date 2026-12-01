import 'package:flutter/foundation.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/features/habits/data/habit.dart';

class StreakMilestones {
  const StreakMilestones._();

  static const _key = 'streakMilestones';
  static const enabledKey = 'streakAlerts';
  static const _steps = [30, 100, 365, 1000];

  static bool _counts(Habit habit) =>
      !habit.isArchived &&
      !habit.tracking &&
      (habit.kind == HabitKind.negative ||
          habit.interval == HabitInterval.daily);

  static int highestUpTo(int days) {
    var best = 0;
    for (final step in _steps) {
      if (step <= days) best = step;
    }
    if (days >= 2000) best = days - days % 1000;
    return best;
  }

  static List<(Habit, int)> check(Iterable<Habit> habits) {
    final stored = LocalStore.settingMap(_key);
    final next = <String, List<int>>{};
    final reached = <(Habit, int)>[];
    for (final habit in habits) {
      if (!_counts(habit)) continue;
      final now = habit.currentStreak;
      final saved = stored[habit.id];
      if (saved is! List || saved.length != 2) {
        next[habit.id] = [now, highestUpTo(now)];
        continue;
      }
      final seen = saved[0] as int;
      var told = saved[1] as int;
      if (now + 1 < told) told = 0;
      final step = highestUpTo(now);
      if (now > seen && step > seen && step > told) {
        reached.add((habit, step));
        told = step;
      }
      next[habit.id] = [now, told];
    }
    final before = {
      for (final entry in stored.entries)
        if (entry.value is List) entry.key: List<int>.from(entry.value as List),
    };
    if (!mapEquals(_flat(before), _flat(next))) {
      LocalStore.writeSetting(_key, next);
    }
    if (!LocalStore.setting(enabledKey, true)) return const [];
    return reached;
  }

  static Map<String, String> _flat(Map<String, List<int>> map) =>
      {for (final entry in map.entries) entry.key: entry.value.join(',')};
}
