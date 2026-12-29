import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/app_lock.dart';
import 'package:streak/app/app_lock_pin.dart';
import 'package:streak/app/theme/app_theme.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:streak/l10n/app_localizations.dart';

import 'support/app_harness.dart';

void main() {
  useEmptyStore();

  final left = DateTime(2026, 8, 9, 10);

  bool ask(int grace, Duration away) => appLockNeedsAuth(
        leftAt: left,
        graceSeconds: grace,
        now: left.add(away),
      );

  group('the grace period', () {
    test('with no delay it always asks again', () {
      expect(ask(0, Duration.zero), isTrue);
      expect(ask(0, const Duration(milliseconds: 200)), isTrue);
    });

    test('coming straight back inside the delay does not ask', () {
      expect(ask(30, const Duration(seconds: 5)), isFalse);
      expect(ask(60, const Duration(seconds: 59)), isFalse);
    });

    test('once the delay is over it asks again', () {
      expect(ask(30, const Duration(seconds: 30)), isTrue);
      expect(ask(60, const Duration(minutes: 3)), isTrue);
    });

    test('a cold start has nowhere to come back from, so it asks', () {
      expect(
        appLockNeedsAuth(leftAt: null, graceSeconds: 300, now: left),
        isTrue,
      );
    });
  });

  testWidgets('leaving a locked app and coming back does not open it', (tester) async {
    await tester.runAsync(() async {
      await AppLockPin.save('1234');
      await LocalStore.writeSetting('appLock', true);
      await LocalStore.writeSetting('appLockMode', 1);
      await LocalStore.writeSetting('appLockDelay', 60);
    });
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => SettingsController(),
        child: MaterialApp(
          theme: AppTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const AppLockGate(child: SizedBox()),
        ),
      ),
    );
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();

    expect(AppLockGate.locked.value, isTrue);
  });

  testWidgets('a screen reader cannot reach what the lock covers', (tester) async {
    final reader = tester.ensureSemantics();
    await tester.runAsync(() async {
      await AppLockPin.save('1234');
      await LocalStore.writeSetting('appLock', true);
      await LocalStore.writeSetting('appLockMode', 1);
    });
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => SettingsController(),
        child: MaterialApp(
          theme: AppTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const AppLockGate(child: Text('secret')),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('secret'), findsOneWidget);
    expect(find.semantics.byLabel('secret'), findsNothing);
    reader.dispose();
  });
}
