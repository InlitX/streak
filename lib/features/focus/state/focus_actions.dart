import 'package:provider/provider.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:streak/features/focus/data/focus_session.dart';
import 'package:streak/features/focus/state/focus_controller.dart';
import 'package:streak/features/focus/widgets/focus_next_sheet.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/state/habits_controller.dart';
import 'package:streak/features/todos/state/todos_controller.dart';
import 'package:streak/services/focus_service.dart';

Future<void> applyFocusAction(FocusAction action) async {
  final context = AppNavigator.key.currentContext;
  if (context == null) return;

  final focus = context.read<FocusController>();
  if (!focus.isActive) return;

  final habits = context.read<HabitsController>();
  final todos = context.read<TodosController>();
  final habitId = focus.habitId;
  final todoId = focus.todoId;
  final session = await focus.apply(action);
  await creditFocusTodo(todos, todoId, session);
  if (session == null || habitId.isEmpty) return;

  final habit = habits.byId(habitId);
  if (habit == null) return;
  final today = session.countedOn;

  if (habit.isTimeAmount) {
    final before = habit.isCompletedOn(today);
    await countFocusTime(habits, focus, session);
    final after = habits.byId(habitId);
    if (!before && after != null && after.isCompletedOn(today)) {
      await offerNextFocus(after, today);
    }
    return;
  }

  if (!session.completed || habit.kind != HabitKind.positive) return;
  if (habit.hasSubsteps || habit.isCompletedOn(today)) return;
  await habits.toggle(habit.id, today, fromFocus: true);
  await offerNextFocus(habit, today);
}

Future<void> creditFocusTodo(
  TodosController todos,
  String todoId,
  FocusSession? session,
) async {
  if (todoId.isEmpty || session == null || !session.completed) return;
  final todo = todos.byId(todoId);
  if (todo == null || todo.done || !todo.focusOnly) return;
  await todos.toggle(todoId, fromFocus: true);
}

Future<void> creditFocusRound(
  HabitsController habits,
  FocusController focus,
  FocusSession session, {
  DateTime? on,
}) async {
  final habit = habits.byId(session.habitId);
  if (habit == null) return;
  if (habit.isTimeAmount) return countFocusTime(habits, focus, session);
  final day = on ?? session.countedOn;
  if (!session.completed || habit.kind != HabitKind.positive) return;
  if (habit.hasSubsteps || habit.isCompletedOn(day)) return;
  await habits.toggle(habit.id, day, fromFocus: true);
}

Future<void> countFocusTime(
  HabitsController habits,
  FocusController focus,
  FocusSession session, {
  bool undo = false,
}) async {
  final habit = habits.byId(session.habitId);
  if (habit == null || !habit.isTimeAmount) return;
  if (undo && !session.counted) return;
  for (final piece in session.split()) {
    final minutes = piece.seconds / 60;
    await habits.addProgress(
      habit.id,
      piece.countedOn,
      undo ? -minutes : minutes,
      chime: false,
    );
    if (!undo) await focus.markCounted(piece.id);
  }
}

Future<void> drainFocusActions() async {
  if (AppNavigator.key.currentContext == null) return;
  for (final action in await FocusService.drain()) {
    await applyFocusAction(action);
  }
}
