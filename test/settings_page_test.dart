import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/features/settings/pages/minimal_settings_page.dart';
import 'package:streak/features/settings/pages/settings_page.dart';
import 'package:streak/features/settings/pages/about_page.dart';
import 'package:streak/services/error_log.dart';

import 'support/app_harness.dart';

void main() {
  useEmptyStore();

  testWidgets('clearing progress keeps the habits and drops everything logged',
      (tester) async {
    await seedHabits(tester, [
      testHabit(id: 'a', name: 'Read', order: 0, done: lastDays(5)),
      testHabit(id: 'b', name: 'Water', order: 1, done: lastDays(3)),
    ]);
    await seedNotes(tester, [
      testNote(
        id: 'n',
        habitId: 'a',
        day: lastDays(1).first,
        text: 'a note',
      ),
    ]);

    await tester.runAsync(LocalStore.clearProgress);

    final habits = LocalStore.readHabits();
    expect(habits.length, 2);
    expect(habits['a']!.name, 'Read');
    expect(habits['a']!.completions, isEmpty);
    expect(habits['b']!.completions, isEmpty);
    expect(LocalStore.readNotes(), isEmpty);
    expect(LocalStore.readFocusSessions(), isEmpty);
  });

  testWidgets('classic lists the four sections', (tester) async {
    await pumpScreen(tester, const SettingsPage());

    expect(find.byType(ClassicSettingsPage), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Preferences'), findsOneWidget);
    expect(find.text('Data'), findsOneWidget);
    expect(find.text('Support'), findsOneWidget);

    await scrollToEnd(tester);
  });

  testWidgets('minimal takes over the same screen', (tester) async {
    await pumpScreen(tester, const SettingsPage(), minimal: true);

    expect(find.byType(MinimalSettingsPage), findsOneWidget);
    expect(find.byType(ClassicSettingsPage), findsNothing);

    await scrollToEnd(tester);
  });

  testWidgets('the style row reads the saved style', (tester) async {
    await pumpScreen(tester, const SettingsPage());
    expect(find.text('Classic'), findsOneWidget);
  });

  testWidgets('the error log only shows once something fails', (tester) async {
    PackageInfo.setMockInitialValues(
      appName: 'Streak',
      packageName: 'com.streak.app',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
    await pumpScreen(tester, const AboutPage());
    expect(find.text('Error log', skipOffstage: false), findsNothing);

    ErrorLog.add(const FormatException('Bad date', 'my secret habit'), null);
    addTearDown(ErrorLog.clear);
    expect(ErrorLog.text, contains('Bad date'));
    expect(ErrorLog.text, isNot(contains('my secret habit')));

    await tester.pumpWidget(const SizedBox());
    await pumpScreen(tester, const AboutPage());
    await tester.scrollUntilVisible(find.text('Error log'), 200);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Error log'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Bad date'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('Error log', skipOffstage: false), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('the error log keeps the latest and never repeats one', () {
    addTearDown(ErrorLog.clear);
    for (var i = 0; i < 60; i++) {
      ErrorLog.add(StateError('n$i'), null);
    }
    ErrorLog.add(StateError('n59'), null);
    expect(ErrorLog.length, ErrorLog.maxEntries);
    expect(ErrorLog.text, contains('n59'));
    expect(ErrorLog.text, isNot(contains('n5\n')));
  });
}
