import 'package:flutter_test/flutter_test.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/features/habits/data/streak_milestones.dart';

import 'support/app_harness.dart';

void main() {
  useEmptyStore();

  List<int> told(Iterable<int> streaks, {int daysOld = 3000}) {
    final reached = <int>[];
    for (final days in streaks) {
      final habit = testHabit(
        id: 'read',
        name: 'Read',
        daysOld: daysOld,
        done: lastDays(days),
      );
      for (final (_, step) in StreakMilestones.check([habit])) {
        reached.add(step);
      }
    }
    return reached;
  }

  test('first look is silent, crossing a milestone tells once', () {
    expect(told([367]), isEmpty);
    expect(told([999, 1000, 1001]), [1000]);
  });

  test('tells 30, 100, 365 and every 1000 after', () {
    expect(told([0, 29, 30, 31, 99, 100, 364, 365, 1999, 2000, 3000]),
        [30, 100, 365, 1000, 2000, 3000]);
  });

  test('unchecking and checking again does not repeat it', () {
    expect(told([0, 30, 29, 30]), [30]);
  });

  test('a broken streak earns the milestone again', () {
    expect(told([0, 60, 0, 30]), [30, 30]);
  });

  test('marking a forgotten yesterday does not repeat it', () {
    expect(told([0, 61, 0, 62]), [30]);
    expect(told([0, 1, 62]), isEmpty);
  });

  test('a jump tells only the highest milestone', () {
    expect(told([10, 120]), [100]);
  });

  test('turned off keeps counting but stays quiet', () async {
    await LocalStore.writeSetting(StreakMilestones.enabledKey, false);
    expect(told([0, 30]), isEmpty);
    await LocalStore.writeSetting(StreakMilestones.enabledKey, true);
    expect(told([31]), isEmpty);
  });
}
