import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:streak/core/utils/app_snackbar.dart';
import 'package:streak/core/widgets/app_confirm_dialog.dart';
import 'package:streak/features/focus/pages/focus_page.dart';
import 'package:streak/features/focus/widgets/focus_pill.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/pages/habit_details_page.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:streak/features/todos/data/todo.dart';

Future<bool> allowManualCheck(
  BuildContext context, {
  required Habit habit,
  required DateTime date,
}) async {
  if (habit.needsFocusSession && !habit.isTimeAmount && habit.isCompletedOn(date)) {
    final cleared = await showAppConfirmDialog(
      context,
      title: context.l10n.focus_only_clear_title,
      message: context.l10n.focus_only_clear_body(habit.name),
      confirmLabel: context.l10n.clear,
      extraLabel: context.l10n.focus_history,
      onExtra: () => AppNavigator.push(
        HabitDetailsPage(habitId: habit.id),
        fade: true,
      ),
      icon: LucideIcons.timer,
    );
    return cleared == true;
  }

  if (habit.kind == HabitKind.positive && habit.isCompletedOn(date)) {
    return confirmUndo(context, habit.name);
  }

  if (!habit.blocksManualCheck(date)) return true;

  if (date.dayKey != AppClock.now().dayKey) {
    AppSnackbar.error(context, context.l10n.focus_only_past(habit.name));
    return false;
  }

  final confirmed = await showAppConfirmDialog(
    context,
    title: context.l10n.focus_only_title,
    message: context.l10n.focus_only_body(habit.name),
    confirmLabel: context.l10n.focus_only_start,
    icon: LucideIcons.timer,
    danger: false,
  );
  if (confirmed != true || !context.mounted) return false;

  await pushFocus(
    context,
    FocusPage(
      startHabitId: habit.id,
      startMinutes: habit.focusMinutes,
      breakMinutes: habit.focusBreakMinutes,
    ),
  );
  return false;
}

Future<bool> confirmUndo(BuildContext context, String name) async {
  if (!context.read<SettingsController>().confirmUndo) return true;
  final undone = await showAppConfirmDialog(
    context,
    title: context.l10n.confirm_undo_title,
    message: context.l10n.confirm_undo_body(name),
    confirmLabel: context.l10n.undo,
    icon: LucideIcons.undo2,
    danger: false,
  );
  return undone == true;
}

Future<void> startTodoFocus(BuildContext context, Todo todo) {
  final settings = context.read<SettingsController>();
  return pushFocus(
    context,
    FocusPage(
      startMinutes: todo.estimate ?? settings.focusMinutes,
      breakMinutes: todo.estimate == null ? settings.focusBreakMinutes : 0,
      startLabel: todo.title,
      startTodoId: todo.id,
    ),
  );
}

Future<bool> allowManualTodo(BuildContext context, Todo todo) async {
  if (!todo.blocksManualCheck) return true;
  final confirmed = await showAppConfirmDialog(
    context,
    title: context.l10n.focus_only_title,
    message: context.l10n.todo_focus_only_body(
      todo.title,
      '${todo.estimate}',
    ),
    confirmLabel: context.l10n.focus_only_start,
    icon: LucideIcons.timer,
    danger: false,
  );
  if (confirmed != true || !context.mounted) return false;

  await pushFocus(
    context,
    FocusPage(
      startMinutes: todo.estimate,
      startLabel: todo.title,
      startTodoId: todo.id,
    ),
  );
  return false;
}
