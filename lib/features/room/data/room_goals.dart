import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/room/data/coin_ledger.dart';

enum RoomGoalKind { streak, checks, perfect, focus, todos }

class RoomGoal {
  const RoomGoal(this.kind, this.target, this.reward);

  final RoomGoalKind kind;
  final int target;
  final int reward;

  String get key => '${kind.name}:$target';
}

const Map<RoomGoalKind, List<(int, int)>> roomGoalTiers = {
  RoomGoalKind.checks: [
    (25, 25),
    (100, 100),
    (250, 200),
    (500, 400),
    (1000, 800),
    (2500, 2000),
    (5000, 4000),
  ],
  RoomGoalKind.perfect: [
    (3, 30),
    (7, 70),
    (30, 250),
    (100, 800),
    (365, 3000),
  ],
  RoomGoalKind.focus: [
    (1, 20),
    (10, 100),
    (50, 400),
    (100, 800),
    (500, 4000),
  ],
  RoomGoalKind.todos: [
    (10, 20),
    (50, 80),
    (200, 300),
    (1000, 1500),
  ],
};

List<RoomGoal> roomGoals(RoomGoalKind kind) => kind == RoomGoalKind.streak
    ? [for (final (days, reward) in CoinLedger.steps) RoomGoal(kind, days, reward)]
    : [for (final (target, reward) in roomGoalTiers[kind]!) RoomGoal(kind, target, reward)];

int roomBestStreak(List<Habit> habits) {
  var best = 0;
  for (final habit in habits) {
    if (habit.tracking) continue;
    if (habit.longestStreak > best) best = habit.longestStreak;
  }
  return best;
}

int roomGoalValue(RoomGoalKind kind, CoinLedger ledger, int bestStreak) => switch (kind) {
      RoomGoalKind.streak => bestStreak,
      RoomGoalKind.checks => ledger.checks,
      RoomGoalKind.perfect => ledger.perfectDays,
      RoomGoalKind.focus => ledger.focusMinutes ~/ 60,
      RoomGoalKind.todos => ledger.todos,
    };

int roomGoalBonus(CoinLedger ledger) {
  var sum = 0;
  for (final entry in roomGoalTiers.entries) {
    final value = roomGoalValue(entry.key, ledger, 0);
    for (final (target, reward) in entry.value) {
      if (value >= target) sum += reward;
    }
  }
  return sum;
}

List<RoomGoal> roomGoalsDone(CoinLedger ledger, int bestStreak) => [
      for (final kind in RoomGoalKind.values)
        for (final goal in roomGoals(kind))
          if (roomGoalValue(kind, ledger, bestStreak) >= goal.target) goal,
    ];
