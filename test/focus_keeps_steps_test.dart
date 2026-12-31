import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/focus/state/focus_actions.dart';
import 'package:streak/features/focus/state/focus_controller.dart';
import 'package:streak/features/habits/data/substep.dart';
import 'package:streak/features/habits/state/habits_controller.dart';
import 'package:streak/features/habits/widgets/streak_history.dart';

import 'support/app_harness.dart';

void main() {
  useEmptyStore();

  testWidgets('a finished session leaves the steps for the person to check',
      (tester) async {
    await tester.runAsync(() async {
      await LocalStore.writeHabit(testHabit(
        id: 'steps',
        name: 'Study',
        substeps: const [
          Substep(id: 'a', title: 'Read'),
          Substep(id: 'b', title: 'Write'),
        ],
      ));
      await LocalStore.writeHabit(testHabit(id: 'plain', name: 'Walk'));
    });
    await pumpScreen(tester, const Scaffold(body: SizedBox(key: Key('host'))));
    final context = tester.element(find.byKey(const Key('host')));
    final habits = context.read<HabitsController>();
    final focus = context.read<FocusController>();
    final today = AppClock.today();
    await tester.runAsync(() async {
      for (final id in ['steps', 'plain']) {
        final session = await focus.addSession(
          habitId: id,
          startedAt: AppClock.now(),
          minutes: 25,
        );
        await creditFocusRound(habits, focus, session, on: today);
      }
    });
    expect(habits.byId('steps')!.completions, isEmpty);
    expect(habits.byId('plain')!.isCompletedOn(today), isTrue);
    await tester.pump(const Duration(seconds: 2));
  });

  for (final style in [0, 1, 2]) {
    testWidgets('the best streaks open with their dates in style $style',
        (tester) async {
      final habit = testHabit(id: 'run', name: 'Run', done: lastDays(4));
      await pumpScreen(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showStreakHistory(context, habit),
              child: const Text('open'),
            ),
          ),
        ),
        settings: {'appStyle': style},
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Your streaks'), findsOneWidget);
      expect(find.text('4 days'), findsOneWidget);
      expect(find.text('Current'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
