import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/classic_nav_bar.dart';
import 'package:streak/app/theme/app_theme.dart';
import 'package:streak/core/icons/habit_glyph.dart';
import 'package:streak/core/widgets/search_field.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/pages/icon_crop_page.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:streak/l10n/app_localizations.dart';

import 'support/app_harness.dart';

const _items = [
  (icon: LucideIcons.house, label: 'Today'),
  (icon: LucideIcons.listChecks, label: 'To-do'),
  (icon: LucideIcons.chartBar, label: 'Stats'),
  (icon: LucideIcons.settings, label: 'Settings'),
];

const _pixel =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

Widget _app(Widget child, {TextDirection direction = TextDirection.ltr}) =>
    MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Directionality(
        textDirection: direction,
        child: Scaffold(body: Center(child: child)),
      ),
    );

void main() {
  useEmptyStore();

  for (final direction in TextDirection.values) {
    testWidgets('the classic bar opens what is tapped in ${direction.name}',
        (tester) async {
      var index = 0;
      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => SettingsController(),
          child: _app(
            StatefulBuilder(
              builder: (context, setState) => ClassicNavBar(
                items: _items,
                index: index,
                compact: ValueNotifier(false),
                onSelect: (i) => setState(() => index = i),
              ),
            ),
            direction: direction,
          ),
        ),
      );
      for (final wanted in [3, 1, 2, 0]) {
        await tester.tapAt(tester.getCenter(find.text(_items[wanted].label)));
        await tester.pumpAndSettle();
        expect(index, wanted);
        final lens = find
            .descendant(
              of: find.byType(ClassicNavBar),
              matching: find.byType(DecoratedBox),
            )
            .evaluate()
            .map((e) => tester.getRect(find.byWidget(e.widget)))
            .where((rect) => rect.width < 100 && rect.width > 40)
            .first;
        expect(
          lens.center.dx,
          closeTo(tester.getCenter(find.text(_items[wanted].label)).dx, 1),
        );
      }
      final hold = await tester
          .startGesture(tester.getCenter(find.text(_items[0].label)));
      await tester.pump(const Duration(milliseconds: 400));
      await hold.moveTo(tester.getCenter(find.text(_items[2].label)));
      await tester.pump();
      await hold.up();
      await tester.pumpAndSettle();
      expect(index, 2);
    });
  }

  testWidgets('the clear button empties the search and keeps the keyboard',
      (tester) async {
    var query = '';
    await tester.pumpWidget(
      _app(SearchField(hint: 'Search', onChanged: (v) => query = v)),
    );
    await tester.enterText(find.byType(TextField), 'water');
    await tester.pumpAndSettle();
    expect(query, 'water');
    await tester.tap(find.byIcon(LucideIcons.x));
    await tester.pumpAndSettle();
    expect(query, '');
    expect(find.text('water'), findsNothing);
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('a missing photo falls back to the icon', (tester) async {
    await tester.pumpWidget(
      _app(const HabitGlyph(glyph: 'book', size: 20, photo: '/nowhere.png')),
    );
    expect(find.byType(Icon), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('a photo fills its tile without moving the layout',
      (tester) async {
    final dir = Directory.systemTemp.createTempSync('icon');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/a.png')
      ..writeAsBytesSync(base64Decode(_pixel));
    await tester.pumpWidget(
      _app(
        Container(
          width: 48,
          height: 48,
          color: Colors.red,
          child: HabitGlyph(glyph: 'book', size: 20, fill: 48, photo: file.path),
        ),
      ),
    );
    expect(tester.getSize(find.byType(Image)), const Size.square(48));
    await tester.pumpWidget(
      _app(HabitGlyph(glyph: 'book', size: 16, fill: 20, photo: file.path)),
    );
    expect(tester.getSize(find.byType(HabitGlyph)), const Size.square(16));
    expect(tester.getSize(find.byType(Image)), const Size.square(20));
  });

  test('the crop never leaves the picture', () {
    const wide = Size(400, 200);
    expect(iconCropSource(wide, const Offset(200, 100), 1),
        const Rect.fromLTWH(100, 0, 200, 200));
    expect(iconCropSource(wide, const Offset(-50, 900), 2),
        const Rect.fromLTWH(0, 100, 100, 100));
  });

  test('the photo travels with the habit and is optional', () {
    final habit = testHabit(id: 'a', name: 'A');
    expect(habit.toMap().containsKey('iconPhoto'), isFalse);
    final back = Habit.fromMap(habit.copyWith(iconPhoto: '/x/a.png').toMap());
    expect(back.iconPhoto, '/x/a.png');
    expect(back.icon, habit.icon);
  });
}
