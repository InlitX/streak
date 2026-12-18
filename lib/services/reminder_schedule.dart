class ReminderSchedule {
  const ReminderSchedule._();

  static const slotsPerReminder = 64;

  static const quietWeeks = 4;

  static const _quietIdBase = 100000000;

  static int quietId(int id, int week) =>
      week <= 1 ? id : id + _quietIdBase * (week - 1);

  static const _bucketsPerHabit = 100;

  static int _bucketOf(String reminderId) =>
      reminderId.hashCode.abs() % _bucketsPerHabit;

  static int notificationId(
    String habitId,
    String reminderId,
    int slot, {
    List<String> siblings = const [],
  }) {
    final habit = habitId.hashCode.abs() % 10000;
    final reminder = _freeBucket(reminderId, siblings);
    return (habit * _bucketsPerHabit + reminder) * slotsPerReminder + slot;
  }

  static int _freeBucket(String reminderId, List<String> siblings) {
    final taken = <int>{};
    for (final id in siblings) {
      var bucket = _bucketOf(id);
      while (taken.length < _bucketsPerHabit && !taken.add(bucket)) {
        bucket = (bucket + 1) % _bucketsPerHabit;
      }
      if (id == reminderId) return bucket;
    }
    return _bucketOf(reminderId);
  }

  static bool sameReminder(int notificationId, int reminderBase) =>
      notificationId >= 0 &&
      notificationId % _quietIdBase ~/ slotsPerReminder ==
          reminderBase ~/ slotsPerReminder;

  static const _dayMinutes = 24 * 60;

  static int hourlyCap(int days) => slotsPerReminder ~/ (days < 1 ? 1 : days);

  static List<int> hourlySlots({
    required int hour,
    required int minute,
    required int everyMinutes,
    int? until,
    int cap = 24,
  }) {
    final start = hour * 60 + minute;
    if (everyMinutes < 1) return [start];
    final end = until != null && until > start ? until : _dayMinutes - 1;
    final slots = <int>[];
    for (var at = start; at <= end && slots.length < cap; at += everyMinutes) {
      slots.add(at);
    }
    return slots;
  }

  static const todoIdBase = 1000000000;

  static int todoNotificationId(String todoId) =>
      todoIdBase + todoId.hashCode.abs() % 100000000;

  static int todoEarlyId(String todoId) =>
      todoNotificationId(todoId) + 100000000;

  static DateTime? todoFireAt({
    required DateTime now,
    required bool done,
    DateTime? due,
    int? minutes,
  }) {
    if (done || due == null || minutes == null) return null;
    final at = DateTime(due.year, due.month, due.day, 0, minutes);
    return at.isAfter(now) ? at : null;
  }

  static DateTime nextWeekly({
    required DateTime now,
    required int weekday,
    required int hour,
    required int minute,
  }) {
    final ahead = (weekday - now.weekday + 7) % 7;
    final when = DateTime(now.year, now.month, now.day + ahead, hour, minute);
    return when.isBefore(now)
        ? DateTime(now.year, now.month, now.day + ahead + 7, hour, minute)
        : when;
  }

  static const habitDaysHorizon = 800;

  static List<DateTime> onHabitDays({
    required DateTime from,
    required bool Function(DateTime day) due,
    required List<int> slots,
    required int limit,
  }) {
    final moments = <DateTime>[];
    for (var offset = 0; offset < habitDaysHorizon; offset++) {
      final day = DateTime(from.year, from.month, from.day + offset);
      if (!due(day)) continue;
      for (final slot in slots) {
        final at = DateTime(day.year, day.month, day.day, slot ~/ 60, slot % 60);
        if (at.isBefore(from)) continue;
        moments.add(at);
        if (moments.length >= limit) return moments;
      }
    }
    return moments;
  }

  static DateTime nextDaily({
    required DateTime now,
    required int hour,
    required int minute,
  }) {
    final when = DateTime(now.year, now.month, now.day, hour, minute);
    return when.isBefore(now)
        ? DateTime(now.year, now.month, now.day + 1, hour, minute)
        : when;
  }
}
