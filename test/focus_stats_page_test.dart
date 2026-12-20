import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/widgets/period_nav.dart';
import 'package:streak/features/focus/data/focus_session.dart';
import 'package:streak/features/focus/pages/focus_history_page.dart';
import 'package:streak/features/focus/pages/focus_stats_page.dart';
import 'package:streak/features/statistics/widgets/stat_charts.dart';

import 'support/app_harness.dart';

FocusSession _session({
  required String id,
  required String habitId,
  required DateTime startedAt,
  required int minutes,
}) =>
    FocusSession(
      id: id,
      habitId: habitId,
      targetMinutes: minutes,
      seconds: minutes * 60,
      completed: true,
      startedAt: startedAt,
    );

Future<void> _seedSessions(
  WidgetTester tester,
  List<FocusSession> sessions,
) =>
    tester.runAsync(() async {
      for (final session in sessions) {
        await LocalStore.writeFocusSession(session);
      }
    });

Future<void> _waitFor(WidgetTester tester, Finder target) async {
  for (var i = 0; i < 80; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    if (target.evaluate().isNotEmpty) return;
  }
}

void main() {
  useEmptyStore();

  testWidgets('with no sessions it says there is nothing yet', (tester) async {
    await pumpScreen(tester, const FocusStatsPage());

    expect(find.text('No data yet'), findsOneWidget);
    expect(find.byType(ValueBars), findsNothing);
  });

  testWidgets('it totals today, the week, the month and everything',
      (tester) async {
    final today = AppClock.now();
    await seedHabits(tester, [
      testHabit(id: 'a', name: 'Read'),
      testHabit(id: 'b', name: 'Code', order: 1),
    ]);
    await _seedSessions(tester, [
      _session(id: '1', habitId: 'a', startedAt: today, minutes: 30),
      _session(
        id: '2',
        habitId: 'b',
        startedAt: today.subtract(const Duration(days: 1)),
        minutes: 45,
      ),
      _session(
        id: '3',
        habitId: 'a',
        startedAt: today.subtract(const Duration(days: 200)),
        minutes: 60,
      ),
    ]);

    await pumpScreen(tester, const FocusStatsPage());

    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Sessions'), findsOneWidget);
    expect(find.text('30m'), findsWidgets);
    expect(find.text('2h 15m'), findsOneWidget);
    expect(find.byType(ValueBars), findsOneWidget);
  });

  testWidgets('the range switch redraws the chart', (tester) async {
    await _seedSessions(tester, [
      _session(
        id: '1',
        habitId: '',
        startedAt: AppClock.now(),
        minutes: 30,
      ),
    ]);

    await pumpScreen(tester, const FocusStatsPage());
    final week = tester.widget<ValueBars>(find.byType(ValueBars));
    expect(week.values.length, 7);

    await tester.tap(find.text('Year'));
    await tester.pumpAndSettle();

    final year = tester.widget<ValueBars>(find.byType(ValueBars));
    expect(year.values.length, 12);
  });

  testWidgets('swiping the chart pulls in the week before', (tester) async {
    final today = AppClock.now();
    await _seedSessions(tester, [
      _session(id: '1', habitId: '', startedAt: today, minutes: 30),
      _session(
        id: '2',
        habitId: '',
        startedAt: today.addDays(-7),
        minutes: 45,
      ),
    ]);
    await pumpScreen(tester, const FocusStatsPage());
    final chart = find.descendant(
      of: find.byType(PeriodSwipe),
      matching: find.byType(ValueBars),
    );
    await tester.ensureVisible(chart);
    await tester.pumpAndSettle();
    final width = tester.getSize(chart).width;
    double total(Element bars) =>
        (bars.widget as ValueBars).values.fold(0, (sum, value) => sum + value);

    final finger = await tester.startGesture(tester.getCenter(chart));
    await finger.moveBy(const Offset(30, 0));
    await finger.moveBy(Offset(width * 0.4, 0));
    await tester.pump();
    expect(chart.evaluate().map(total), [30, 45]);
    final edge = tester.getTopLeft(chart.first).dx;
    expect(tester.getTopRight(chart.last).dx, moreOrLessEquals(edge));

    await tester.pump(const Duration(seconds: 1));
    await finger.up();
    await tester.pumpAndSettle();
    expect(find.text('Last week'), findsOneWidget);
    expect(chart.evaluate().map(total), [45]);

    await tester.ensureVisible(find.text('Last week'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Last week'));
    await tester.pumpAndSettle();
    expect(find.text('This week'), findsOneWidget);
    expect(chart.evaluate().map(total), [30]);
  });

  testWidgets('a past session can be logged by hand', (tester) async {
    await pumpScreen(tester, const FocusHistoryPage());
    expect(find.text('No sessions yet'), findsOneWidget);

    await tester.tap(find.byIcon(LucideIcons.plus));
    await tester.pumpAndSettle();
    expect(find.text('Log a session'), findsOneWidget);

    await tester.runAsync(() => tester.tap(find.text('Save')));
    await _waitFor(tester, find.text('Free session'));
    await _waitFor(tester, find.text('25m'));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Free session'), findsOneWidget);
    expect(find.text('25m'), findsOneWidget);

    await tester.pumpAndSettle();
  });
}
