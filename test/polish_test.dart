import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/widgets/fold_header.dart';
import 'package:streak/core/widgets/sliver_width_builder.dart';
import 'package:streak/features/focus/state/focus_controller.dart';
import 'package:streak/features/habits/data/completion.dart';
import 'package:streak/features/habits/data/completion_ops.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/widgets/activity_calendar.dart';
import 'package:streak/features/statistics/widgets/stat_charts.dart';

import 'support/app_harness.dart';

void main() {
  useEmptyStore();

  testWidgets('scrolling does not rebuild a list that only looks at its width',
      (tester) async {
    var builds = 0;
    var rows = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: CustomScrollView(
          slivers: [
            SliverWidthBuilder(
              builder: (context, width) {
                builds++;
                return SliverList.builder(
                  itemCount: 200,
                  itemBuilder: (_, i) {
                    rows++;
                    return SizedBox(height: 100, child: Text('$i'));
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
    final before = rows;
    for (var i = 0; i < 20; i++) {
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -40));
      await tester.pump();
    }
    expect(builds, 1);
    expect(rows - before, lessThan(20));

    tester.view.physicalSize = const Size(1200, 1800);
    addTearDown(tester.view.reset);
    await tester.pump();
    expect(builds, 2);
  });

  testWidgets('an empty ranking closes without errors', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: HabitRanking(entries: []))),
    );
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('a long fold header wraps instead of overflowing', (tester) async {
    await pumpScreen(
      tester,
      Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 160,
            child: FoldHeader(
              label: 'A label that is far too long for one line',
              expanded: false,
              onTap: () {},
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final text = tester.renderObject<RenderParagraph>(
      find.text('A label that is far too long for one line'),
    );
    expect(text.didExceedMaxLines, isFalse);
  });

  test('saving the same amount keeps the time it was logged', () {
    final today = AppClock.today();
    final habit = testHabit(
      id: 'a',
      name: 'Water',
      kind: HabitKind.quantitative,
      perDayTarget: 8,
    ).copyWith(
      completions: {
        today.dayKey: Completion(
          date: today.dayKey,
          count: 3,
          hour: 9,
          minute: 30,
          marks: const [500, 570],
        ),
      },
    );
    final after = CompletionOps.addProgress(habit, today, 0);
    expect(after[today.dayKey]!.marks, [500, 570]);
  });

  testWidgets('the focus time of a day follows the hour the day ends',
      (tester) async {
    await pumpScreen(tester, const Scaffold());
    final focus =
        tester.element(find.byType(Scaffold)).read<FocusController>();
    addTearDown(() => AppClock.cutoffHour = 0);
    await tester.runAsync(() => focus.addSession(
          habitId: 'a',
          startedAt: DateTime(2026, 5, 10, 2),
          minutes: 25,
        ));
    expect(focus.secondsForDay(DateTime(2026, 5, 10)), 25 * 60);
    expect(focus.secondsForHabitOnDay('a', DateTime(2026, 5, 10)), 25 * 60);
    AppClock.cutoffHour = 4;
    expect(focus.secondsForDay(DateTime(2026, 5, 9)), 25 * 60);
    expect(focus.secondsForDay(DateTime(2026, 5, 10)), 0);
  });

  testWidgets('a full day still fits in the month with large text', (tester) async {
    final today = AppClock.today();
    final habit = testHabit(
      id: 'a',
      name: 'Water',
      kind: HabitKind.quantitative,
      perDayTarget: 8,
    ).copyWith(
      restDays: [today.weekday],
      completions: {today.dayKey: Completion(date: today.dayKey, count: 3)},
    );
    await pumpScreen(
      tester,
      MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 640),
          textScaler: TextScaler.linear(2),
        ),
        child: Scaffold(
          body: SizedBox(
            width: 320,
            child: ActivityCalendar(habit: habit, onToggle: (_) {}),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
