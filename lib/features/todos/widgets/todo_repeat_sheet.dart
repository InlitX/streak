import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/i18n/date_labels.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/utils/responsive.dart';
import 'package:streak/core/widgets/sheet_action.dart';
import 'package:streak/core/widgets/sheet_type.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/todos/data/todo_repeat.dart';
import 'package:streak/features/todos/widgets/todo_labels.dart';

String todoRepeatLabel(BuildContext context, TodoRepeat repeat) {
  if (repeat.spaced) return context.l10n.todo_repeat_spaced;
  if (repeat.isWorkdays) return context.l10n.todo_repeat_workdays;
  final every = repeat.every;
  return switch (repeat.unit) {
    RepeatUnit.days => context.l10n.todo_repeat_days(every),
    RepeatUnit.weeks => context.l10n.todo_repeat_weeks(every),
    RepeatUnit.months => context.l10n.todo_repeat_months(every),
    RepeatUnit.years => context.l10n.todo_repeat_years(every),
  };
}

Future<void> showTodoRepeatSheet(
  BuildContext context, {
  required TodoRepeat? repeat,
  required DateTime due,
  required ValueChanged<TodoRepeat?> onChanged,
  required ValueChanged<DateTime> onDueChanged,
  VoidCallback? onSkip,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    constraints: BoxConstraints(
      maxWidth: phoneWidth,
      maxHeight: MediaQuery.sizeOf(context).height * 0.85,
    ),
    builder: (sheet) => _RepeatSheet(
      initial: repeat,
      due: due,
      onChanged: onChanged,
      onDueChanged: onDueChanged,
      onSkip: onSkip,
    ),
  );
}

class _RepeatSheet extends StatefulWidget {
  const _RepeatSheet({
    required this.initial,
    required this.due,
    required this.onChanged,
    required this.onDueChanged,
    required this.onSkip,
  });

  final TodoRepeat? initial;
  final DateTime due;
  final ValueChanged<TodoRepeat?> onChanged;
  final ValueChanged<DateTime> onDueChanged;
  final VoidCallback? onSkip;

  @override
  State<_RepeatSheet> createState() => _RepeatSheetState();
}

class _RepeatSheetState extends State<_RepeatSheet> {
  late TodoRepeat? _repeat = widget.initial;
  late DateTime _due = widget.due;

  static const _presets = [
    TodoRepeat(unit: RepeatUnit.days),
    TodoRepeat(unit: RepeatUnit.weeks, weekdays: TodoRepeat.workdays),
    TodoRepeat(unit: RepeatUnit.weeks),
    TodoRepeat(unit: RepeatUnit.months),
    TodoRepeat(unit: RepeatUnit.years),
  ];

  static const _icons = [
    LucideIcons.sun,
    LucideIcons.briefcase,
    LucideIcons.calendarRange,
    LucideIcons.calendarDays,
    LucideIcons.calendar,
  ];

  void _set(TodoRepeat? repeat) {
    final anchored = repeat?.anchoredTo(_due);
    setState(() => _repeat = anchored);
    widget.onChanged(anchored);
  }

  Future<void> _pickStart() async {
    final today = AppClock.today();
    final picked = await showDatePicker(
      context: context,
      initialDate: _due,
      firstDate: DateTime(today.year - 1),
      lastDate: DateTime(today.year + 5),
    );
    if (picked == null || !mounted) return;
    _due = picked;
    widget.onDueChanged(picked);
    _set(_repeat);
  }

  bool _matches(TodoRepeat preset) {
    final repeat = _repeat;
    if (repeat == null || repeat.fromDone || repeat.spaced) return false;
    return repeat.copyWith(day: 0) == preset;
  }

  void _pickMonthMode(TodoRepeat repeat, int mode) {
    if (mode == 2) {
      final last = DateTime(_due.year, _due.month + 1, 0);
      if (last != _due) {
        _due = last;
        widget.onDueChanged(last);
      }
    }
    _set(repeat.copyWith(byWeekday: mode == 1, lastDay: mode == 2));
  }

  void _toggleWeekday(TodoRepeat repeat, int weekday) {
    final days = repeat.weekdays.isEmpty ? [_due.weekday] : [...repeat.weekdays];
    if (days.contains(weekday)) {
      if (days.length == 1) return;
      days.remove(weekday);
    } else {
      days.add(weekday);
    }
    _set(repeat.copyWith(weekdays: days..sort()));
  }

  @override
  Widget build(BuildContext context) {
    final repeat = _repeat;
    final presets = [
      (context.l10n.todo_repeat_never, LucideIcons.ban, null),
      for (final (index, preset) in _presets.indexed)
        (todoRepeatLabel(context, preset), _icons[index], preset),
    ];
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 4, 22, 12),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(context.l10n.todo_repeat, style: sheetTitleStyle(context)),
              const SizedBox(height: 10),
              for (final (label, icon, preset) in presets)
                _OptionRow(
                  label: label,
                  icon: icon,
                  selected: preset == null ? repeat == null : _matches(preset),
                  onTap: () => _set(preset),
                ),
              _OptionRow(
                label: context.l10n.todo_repeat_spaced,
                icon: LucideIcons.brain,
                selected: repeat?.spaced ?? false,
                onTap: () => _set(
                  repeat != null && repeat.spaced
                      ? repeat
                      : const TodoRepeat(unit: RepeatUnit.days, spaced: true),
                ),
              ),
              if (repeat != null && repeat.spaced) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(33, 0, 0, 6),
                  child: Text(
                    context.l10n.todo_repeat_spaced_sub,
                    style: TextStyle(fontSize: 13, height: 1.35, color: context.tokens.muted),
                  ),
                ),
                if (repeat.stage > 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(33, 0, 0, 6),
                    child: Text(
                      context.l10n.todo_repeat_spaced_stage(
                        repeat.stage.clamp(0, TodoRepeat.spacedGaps.length),
                        TodoRepeat.spacedGaps.length,
                      ),
                      style: sheetLabelStyle(context),
                    ),
                  ),
                const SizedBox(height: 8),
                SheetAction(
                  inset: 0,
                  icon: LucideIcons.calendarDays,
                  label: context.l10n.todo_repeat_starts,
                  badge: todoDateLabel(context, _due),
                  onTap: _pickStart,
                ),
              ],
              if (repeat != null && !repeat.spaced) ...[
                const SizedBox(height: 8),
                SheetAction(
                  inset: 0,
                  icon: LucideIcons.calendarDays,
                  label: context.l10n.todo_repeat_starts,
                  badge: todoDateLabel(context, _due),
                  onTap: _pickStart,
                ),
                const SizedBox(height: 18),
                Text(
                  context.l10n.todo_repeat_custom,
                  style: sheetLabelStyle(context),
                ),
                const SizedBox(height: 10),
                _EveryRow(
                  label: todoRepeatLabel(context, repeat.copyWith(weekdays: const [])),
                  every: repeat.every,
                  onChanged: (every) => _set(repeat.copyWith(every: every)),
                ),
                if (repeat.unit == RepeatUnit.weeks) ...[
                  const SizedBox(height: 14),
                  _WeekdayRow(
                    picked: repeat.weekdays.isEmpty
                        ? [_due.weekday]
                        : repeat.weekdays,
                    onTap: (weekday) => _toggleWeekday(repeat, weekday),
                  ),
                ],
                if (repeat.unit == RepeatUnit.months) ...[
                  const SizedBox(height: 14),
                  _MonthRow(
                    due: _due,
                    mode: repeat.lastDay ? 2 : (repeat.byWeekday ? 1 : 0),
                    onChanged: (mode) => _pickMonthMode(repeat, mode),
                  ),
                ],
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    context.l10n.todo_repeat_from_done,
                    style: sheetOptionStyle(context, size: 15),
                  ),
                  value: repeat.fromDone,
                  onChanged: (value) => _set(repeat.copyWith(fromDone: value)),
                ),
              ],
              if (repeat != null && widget.onSkip != null) ...[
                const SizedBox(height: 4),
                SheetAction(
                  inset: 0,
                  icon: LucideIcons.skipForward,
                  label: context.l10n.todo_repeat_skip,
                  onTap: () {
                    Navigator.of(context).pop();
                    widget.onSkip!();
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = context.colors.primary;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 13),
          child: Row(
            children: [
              Icon(
                icon,
                size: 19,
                color: selected ? accent : context.tokens.muted,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  style: sheetOptionStyle(
                    context,
                    selected: selected,
                    color: selected ? accent : null,
                  ),
                ),
              ),
              if (selected) Icon(LucideIcons.check, size: 18, color: accent),
            ],
          ),
        ),
      ),
    );
  }
}

class _EveryRow extends StatelessWidget {
  const _EveryRow({
    required this.label,
    required this.every,
    required this.onChanged,
  });

  final String label;
  final int every;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(label, style: sheetHeadingStyle(context, size: 16)),
        ),
        IconButton.filledTonal(
          onPressed: every > 1 ? () => onChanged(every - 1) : null,
          icon: const Icon(LucideIcons.minus, size: 18),
        ),
        const SizedBox(width: 6),
        IconButton.filledTonal(
          onPressed: every < 99 ? () => onChanged(every + 1) : null,
          icon: const Icon(LucideIcons.plus, size: 18),
        ),
      ],
    );
  }
}

class _MonthRow extends StatelessWidget {
  const _MonthRow({
    required this.due,
    required this.mode,
    required this.onChanged,
  });

  final DateTime due;
  final int mode;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toString();
    final weekday = DateFormat.EEEE(locale).format(due);
    final nth = TodoRepeat.weekOfMonth(due);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ChoiceChip(
          label: Text(context.l10n.todo_repeat_on_day(due.day)),
          selected: mode == 0,
          showCheckmark: false,
          onSelected: (_) => onChanged(0),
        ),
        ChoiceChip(
          label: Text(context.l10n.todo_repeat_on_weekday('$nth', weekday)),
          selected: mode == 1,
          showCheckmark: false,
          onSelected: (_) => onChanged(1),
        ),
        ChoiceChip(
          label: Text(context.l10n.todo_repeat_last_day),
          selected: mode == 2,
          showCheckmark: false,
          onSelected: (_) => onChanged(2),
        ),
      ],
    );
  }
}

class _WeekdayRow extends StatelessWidget {
  const _WeekdayRow({required this.picked, required this.onTap});

  final List<int> picked;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toString();
    final start = Habit.weekStart;
    final labels = WeekdayLabels.narrowFrom(locale, start);
    final scheme = context.colors;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (var i = 0; i < 7; i++)
          Builder(
            builder: (context) {
              final weekday = (start - 1 + i) % 7 + 1;
              final on = picked.contains(weekday);
              return Semantics(
                button: true,
                selected: on,
                child: GestureDetector(
                  onTap: () => onTap(weekday),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 38,
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: on ? scheme.primary : scheme.surfaceContainerHighest,
                    ),
                    child: Text(
                      labels[i],
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: on ? scheme.onPrimary : scheme.onSurface,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}
