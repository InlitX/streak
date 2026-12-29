import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:streak/features/focus/state/focus_controller.dart';
import 'package:streak/features/focus/widgets/focus_log_sheet.dart';

import 'support/app_harness.dart';

void main() {
  useEmptyStore();

  testWidgets('closing a page also closes what was opened over it', (tester) async {
    late BuildContext page;
    await pumpScreen(tester, const Scaffold(body: Text('home')));
    final result = AppNavigator.push<bool>(
      Builder(builder: (context) {
        page = context;
        return const Scaffold(body: Text('page'));
      }),
    );
    await tester.pumpAndSettle();
    final picked = showDatePicker(
      context: page,
      initialDate: DateTime(2026, 5, 10),
      firstDate: DateTime(2026),
      lastDate: DateTime(2027),
    );
    await tester.pumpAndSettle();

    AppNavigator.close(page, true);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(await result, isTrue);
    expect(await picked, isNull);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('tapping save twice logs one focus session', (tester) async {
    await pumpScreen(tester, const Scaffold(body: Text('home')));
    final home = tester.element(find.text('home'));
    showFocusLogSheet(home);
    await tester.pumpAndSettle();
    final save = find.text('Save');
    await tester.tap(save);
    await tester.tap(save);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(home.read<FocusController>().sessions, hasLength(1));
    expect(find.text('home'), findsOneWidget);
    expect(save, findsNothing);
    await tester.pump(const Duration(seconds: 2));
  });
}
