import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/features/focus/data/focus_session.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/widgets/share_card.dart';
import 'package:streak/features/habits/widgets/share_range_pages.dart';
import 'package:streak/features/habits/widgets/share_stat_card.dart';

import 'support/app_harness.dart';

void main() {
  useEmptyStore();

  Habit habit() => testHabit(
        id: 'run',
        name: 'Run',
        color: const Color(0xFF34D399),
        done: lastDays(12),
      );

  testWidgets('the card and every control are laid out', (tester) async {
    await pumpScreen(tester, SharePage(habit: habit()));

    expect(find.byType(ShareStatCard), findsOneWidget);
    expect(find.byType(Slider), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.pumpAndSettle();
    expect(find.byType(RepaintBoundary), findsWidgets);
  });

  testWidgets('the range tabs move the card', (tester) async {
    await pumpScreen(tester, SharePage(habit: habit()));

    final card = tester.widget<ShareStatCard>(find.byType(ShareStatCard));
    expect(card.range, ShareRange.month);

    await tester.tap(find.text('Year'));
    await tester.pumpAndSettle();

    final updated = tester.widget<ShareStatCard>(find.byType(ShareStatCard));
    expect(updated.range, ShareRange.year);
    expect(tester.takeException(), isNull);
  });

  testWidgets('toggling the stats keeps the page together', (tester) async {
    await pumpScreen(tester, SharePage(habit: habit()));

    await tester.tap(find.text('Stats'));
    await tester.pumpAndSettle();

    final card = tester.widget<ShareStatCard>(find.byType(ShareStatCard));
    expect(card.showStats, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('habits with focus sessions show total hours first and days for streaks',
      (tester) async {
    await tester.runAsync(() async {
      await LocalStore.writeFocusSession(
        FocusSession(
          id: 's1',
          habitId: 'run',
          targetMinutes: 210,
          seconds: 12600,
          completed: true,
          startedAt: DateTime.now(),
        ),
      );
    });

    await pumpScreen(tester, SharePage(habit: habit()));

    expect(find.text('3.5h'), findsOneWidget);
    expect(find.text('12d'), findsNWidgets(2));
    expect(find.text('TOTAL'), findsOneWidget);
    expect(find.text('BEST'), findsOneWidget);
    expect(find.text('CURRENT STREAK'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('formatFocusHours formats decimal hours cleanly', () {
    expect(formatFocusHours(12600), '3.5h');
    expect(formatFocusHours(10800), '3h');
    expect(formatFocusHours(1800), '0.5h');
    expect(formatFocusHours(120), '0.03h');
  });
}
