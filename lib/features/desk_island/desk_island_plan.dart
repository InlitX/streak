import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/core/extensions/color_extensions.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/icons/habit_glyph.dart';
import 'package:streak/features/desk_island/desk_island_kit.dart';
import 'package:streak/features/desk_island/desk_island_panel.dart';
import 'package:streak/features/focus/state/focus_controller.dart';
import 'package:streak/features/habits/data/day_plan.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/pages/habit_details_page.dart';
import 'package:streak/features/habits/state/habits_controller.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:streak/features/todos/data/todo.dart';
import 'package:streak/features/todos/pages/todos_page.dart';
import 'package:streak/features/todos/state/todos_controller.dart';

const _rowHeight = 44.0;
const _labelHeight = 28.0;

typedef IslandPlan = ({DayPlan plan, List<Todo> loose});

IslandPlan islandPlan(BuildContext context) {
  final settings = context.read<SettingsController>();
  final today = AppClock.today();
  final todos = settings.planTodos
      ? context.read<TodosController>().plannedOn(today)
      : const <Todo>[];
  final habits = settings.planHabits
      ? [
          for (final habit in context.read<HabitsController>().habits)
            if (!(settings.hideTracking && habit.tracking && !habit.isScale)) habit,
        ]
      : const <Habit>[];
  return (
    plan: DayPlan.of(habits, today, todos: todos),
    loose: [for (final todo in todos) if (todo.minutes == null) todo],
  );
}

double islandPlanHeight(BuildContext context) {
  final (:plan, :loose) = islandPlan(context);
  final timed = plan.slots.where((slot) => !slot.isGap).length;
  final free = plan.anytime.length + loose.length;
  if (timed + free == 0) return 80;
  return (timed + free) * _rowHeight + (timed > 0 && free > 0 ? _labelHeight : 0);
}

class IslandPlanTab extends StatelessWidget {
  const IslandPlanTab({super.key, required this.accent, required this.onLeave});

  final Color accent;
  final VoidCallback onLeave;

  void _openHabit(Habit habit) {
    openInApp(HabitDetailsPage(habitId: habit.id));
    onLeave();
  }

  void _openTodo(Todo todo) {
    openInApp(TodosPage(openId: todo.id));
    onLeave();
  }

  Future<void> _checkHabit(BuildContext context, Habit habit) async {
    final now = AppClock.now();
    if (habit.kind == HabitKind.negative || habit.isScale) return _openHabit(habit);
    if (habit.blocksManualCheck(now)) {
      final focus = context.read<FocusController>();
      if (!context.read<SettingsController>().focusEnabled || focus.isActive) {
        return _openHabit(habit);
      }
      return startIslandFocus(context, habit);
    }
    await context.read<HabitsController>().toggle(habit.id, now);
  }

  @override
  Widget build(BuildContext context) {
    context.watch<HabitsController>();
    context.watch<TodosController>();
    context.watch<SettingsController>();
    final (:plan, :loose) = islandPlan(context);
    final now = AppClock.now();
    final minute = now.hour * 60 + now.minute;

    Widget habitRow(Habit habit, [DaySlot? slot]) {
      final done = habit.isCompletedOn(now) || habit.isCoveredOn(now);
      final color = habit.color.shownIn(context);
      return _PlanRow(
        slot: slot,
        minute: minute,
        title: habit.name,
        color: color,
        icon: HabitGlyph(glyph: habit.icon, photo: habit.iconPhoto, fill: 20, size: 15, color: color),
        done: done,
        play: !done && habit.blocksManualCheck(now),
        onCheck: () => _checkHabit(context, habit),
        onOpen: () => _openHabit(habit),
      );
    }

    Widget todoRow(Todo todo, [DaySlot? slot]) => _PlanRow(
          slot: slot,
          minute: minute,
          title: todo.title,
          color: accent,
          icon: Icon(LucideIcons.squareCheckBig, size: 14, color: accent),
          done: todo.done,
          play: false,
          onCheck: () => todo.blocksManualCheck
              ? _openTodo(todo)
              : context.read<TodosController>().toggle(todo.id),
          onOpen: () => _openTodo(todo),
        );

    final timed = [
      for (final slot in plan.slots)
        if (slot.habit != null)
          habitRow(slot.habit!, slot)
        else if (slot.todo != null)
          todoRow(slot.todo!, slot),
    ];
    final free = [
      for (final habit in plan.anytime) habitRow(habit),
      for (final todo in loose) todoRow(todo),
    ];
    if (timed.isEmpty && free.isEmpty) {
      return Center(
        child: Text(
          context.l10n.day_timeline_empty,
          style: const TextStyle(fontSize: 13.5, color: IslandKit.muted),
        ),
      );
    }
    final rows = [
      ...timed,
      if (timed.isNotEmpty && free.isNotEmpty)
        Container(
          height: _labelHeight,
          alignment: AlignmentDirectional.centerStart,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            context.l10n.day_timeline_anytime,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
              color: IslandKit.faint,
            ),
          ),
        ),
      ...free,
    ];
    return IslandFade(
      child: ListView(
        primary: true,
        padding: EdgeInsets.zero,
        children: [
          for (final (i, row) in rows.indexed) IslandEnter(index: i, child: row),
        ],
      ),
    );
  }
}

class _PlanRow extends StatelessWidget {
  const _PlanRow({
    required this.slot,
    required this.minute,
    required this.title,
    required this.color,
    required this.icon,
    required this.done,
    required this.play,
    required this.onCheck,
    required this.onOpen,
  });

  final DaySlot? slot;
  final int minute;
  final String title;
  final Color color;
  final Widget icon;
  final bool done;
  final bool play;
  final VoidCallback onCheck;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final slot = this.slot;
    final live = slot != null && !done && minute >= slot.start && minute < slot.end;
    return IslandHover(
      onTap: onOpen,
      builder: (context, hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        height: _rowHeight - 4,
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: live
              ? color.withValues(alpha: 0.16)
              : hover
              ? IslandKit.tile
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            if (slot != null) ...[
              SizedBox(
                width: 62,
                child: Text(
                  MaterialLocalizations.of(context).formatTimeOfDay(
                    TimeOfDay(hour: slot.start ~/ 60 % 24, minute: slot.start % 60),
                    alwaysUse24HourFormat:
                        MediaQuery.alwaysUse24HourFormatOf(context),
                  ),
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: live ? Colors.white : IslandKit.muted,
                    fontFeatures: IslandKit.figures,
                  ),
                ),
              ),
              Container(
                width: 3,
                height: 22,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: done ? 0.35 : 1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 12),
            ],
            icon,
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: done ? IslandKit.muted : Colors.white,
                ),
              ),
            ),
            if (slot != null && slot.minutes > 0) ...[
              const SizedBox(width: 8),
              Text(
                spanLabel(slot.minutes),
                style: const TextStyle(
                  fontSize: 12,
                  color: IslandKit.muted,
                  fontFeatures: IslandKit.figures,
                ),
              ),
            ],
            const SizedBox(width: 10),
            Semantics(
              button: true,
              checked: done,
              label: title,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onCheck,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: done ? color : Colors.transparent,
                      border: done
                          ? null
                          : Border.all(color: Colors.white24, width: 1.6),
                    ),
                    child: done
                        ? const Icon(LucideIcons.check, size: 14, color: Colors.black)
                        : play
                        ? Icon(LucideIcons.play, size: 12, color: color)
                        : null,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
