import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/features/todos/pages/todo_editor_page.dart';
import 'package:streak/features/todos/pages/todos_page.dart';
import 'package:streak/features/todos/state/todos_controller.dart';

import 'support/app_harness.dart';

void main() {
  useEmptyStore();

  Future<void> openLamp(WidgetTester tester) async {
    await seedTodos(tester, [testTodo(id: 'a', text: 'Buy a lamp')]);
    await pumpScreen(tester, const TodosPage(),
        settings: {'todoPapers': false});
    await tester.tap(find.text('Buy a lamp'));
    await tester.pumpAndSettle();
    expect(find.byType(TodoEditorPage), findsOneWidget);
  }

  Future<void> back(WidgetTester tester) async {
    await tester.tap(find.byIcon(LucideIcons.arrowLeft));
    await tester.pumpAndSettle();
  }

  testWidgets('checking a to-do off and going back asks nothing',
      (tester) async {
    await openLamp(tester);
    await tester.tap(find.byIcon(LucideIcons.checkCheck));
    await tester.pumpAndSettle();
    await back(tester);
    await tester.pump(const Duration(milliseconds: 800));

    expect(find.text('Discard changes?'), findsNothing);
    expect(find.byType(TodoEditorPage), findsNothing);
    expect(LocalStore.readTodos().single.done, isTrue);
  });

  testWidgets('the leave warning can save and close', (tester) async {
    await openLamp(tester);
    await tester.enterText(find.byType(TextField).first, 'Buy two lamps');
    await tester.pumpAndSettle();
    await back(tester);

    expect(find.text('Discard changes?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Save'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 800));

    expect(find.byType(TodoEditorPage), findsNothing);
    expect(find.text('Buy two lamps'), findsOneWidget);
  });

  testWidgets('a to-do finished from the list stays done while it is edited',
      (tester) async {
    await openLamp(tester);
    final todos =
        tester.element(find.byType(TodoEditorPage)).read<TodosController>();
    await tester.runAsync(() => todos.toggle('a'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Buy two lamps');
    await tester.pump(const Duration(milliseconds: 700));

    final saved = todos.byId('a')!;
    expect(saved.text, 'Buy two lamps');
    expect(saved.done, isTrue);
    await tester.pump(const Duration(seconds: 1));
  });
}
