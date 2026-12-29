import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/express/express_switch.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/widgets/sheet_type.dart';
import 'package:streak/core/i18n/date_labels.dart';
import 'package:streak/core/utils/app_snackbar.dart';
import 'package:provider/provider.dart';
import 'package:streak/core/widgets/app_text_field.dart';
import 'package:streak/core/widgets/time_picker.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/data/reminder.dart';
import 'package:streak/features/habits/widgets/minimal_form_fields.dart';
import 'package:streak/features/habits/widgets/reminder_tile.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:uuid/uuid.dart';

class ReminderEditorSheet extends StatefulWidget {
  const ReminderEditorSheet({
    super.key,
    this.initial,
    this.draft,
    this.onLeave,
    this.followsHabit = false,
    this.canFollowMisses = false,
  });

  final Reminder? initial;
  final Reminder? draft;
  final ValueChanged<Reminder>? onLeave;
  final bool followsHabit;
  final bool canFollowMisses;

  @override
  State<ReminderEditorSheet> createState() => _ReminderEditorSheetState();
}

class _ReminderEditorSheetState extends State<ReminderEditorSheet> {
  static const _maxEvery = 90;

  late TimeOfDay _time;
  late final Set<int> _days;
  late final TextEditingController _message;

  final _snoozeField = TextEditingController();
  final _hoursField = TextEditingController();
  final _minutesField = TextEditingController();
  late bool _intervalMode;
  late int _everyDays;
  late int _everyMinutes;
  TimeOfDay? _until;
  late int _snooze;
  late bool _afterMiss;
  late final String _opened;
  late final _id = widget.initial?.id ?? widget.draft?.id ?? const Uuid().v4();

  @override
  void initState() {
    super.initState();
    final initial = widget.draft ?? widget.initial;
    _time = initial != null
        ? TimeOfDay(hour: initial.hour, minute: initial.minute)
        : TimeOfDay.fromDateTime(DateTime.now().add(const Duration(minutes: 1)));
    _days = initial != null ? {...initial.days} : {1, 2, 3, 4, 5, 6, 7};
    _message = TextEditingController(text: initial?.message ?? '');
    _intervalMode = !widget.followsHabit && (initial?.isInterval ?? false);
    _everyDays = (initial != null && initial.isInterval) ? initial.everyDays : 2;
    _everyMinutes = initial?.everyMinutes ?? 0;
    final until = initial?.untilMinute;
    if (until != null) _until = TimeOfDay(hour: until ~/ 60, minute: until % 60);
    _snooze = initial?.snoozeMinutes ?? Reminder.defaultSnoozeMinutes;
    _afterMiss = initial?.afterMiss ?? false;
    _opened = jsonEncode(_built().toMap());
  }

  void _left(bool popped, Reminder? saved) {
    if (!popped || saved != null) return;
    final built = _built();
    if (widget.draft == null && jsonEncode(built.toMap()) == _opened) return;
    widget.onLeave?.call(built);
  }

  bool get _offersAfterMiss => widget.canFollowMisses || _afterMiss;

  void _setAfterMiss(bool on) {
    setState(() {
      _afterMiss = on;
      if (!on) return;
      _intervalMode = false;
      _everyMinutes = 0;
      _until = null;
    });
  }

  @override
  void dispose() {
    _message.dispose();
    _snoozeField.dispose();
    _hoursField.dispose();
    _minutesField.dispose();
    super.dispose();
  }

  void _applyPreset(Set<int> days) {
    setState(() {
      _days
        ..clear()
        ..addAll(days);
    });
  }

  bool get _needsDays => !_intervalMode && !widget.followsHabit;

  static const _everyChoices = [0, 60, 120, 180, 240, 360, 480, 720];

  bool get _customEvery => !_everyChoices.contains(_everyMinutes);

  bool get _customSnooze => !Reminder.snoozeChoices.contains(_snooze);

  Future<void> _pickCustomSnooze() async {
    _snoozeField.text = '$_snooze';
    final picked = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.l10n.snooze_custom),
        content: TextField(
          controller: _snoozeField,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            hintText: dialogContext.l10n.snooze_custom_hint,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(dialogContext.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(
              int.tryParse(_snoozeField.text),
            ),
            child: Text(dialogContext.l10n.save),
          ),
        ],
      ),
    );
    if (picked == null) return;
    setState(() {
      _snooze = picked.clamp(1, Reminder.maxSnoozeMinutes);
    });
  }

  Future<void> _pickCustomEvery() async {
    _hoursField.text = _everyMinutes >= 60 ? '${_everyMinutes ~/ 60}' : '';
    _minutesField.text = _everyMinutes % 60 > 0 ? '${_everyMinutes % 60}' : '';
    final picked = await showDialog<int>(
      context: context,
      builder: (dialogContext) {
        Widget field(TextEditingController c, String unit, {bool focus = false}) =>
            Expanded(
              child: TextField(
                controller: c,
                autofocus: focus,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  hintText: '0',
                  suffixText: unit,
                ),
              ),
            );
        return AlertDialog(
          title: Text(dialogContext.l10n.repeat_hours),
          content: Row(
            children: [
              field(_hoursField, dialogContext.l10n.unit_hours, focus: true),
              const SizedBox(width: 12),
              field(_minutesField, dialogContext.l10n.unit_minutes),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(dialogContext.l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(
                (int.tryParse(_hoursField.text) ?? 0) * 60 +
                    (int.tryParse(_minutesField.text) ?? 0),
              ),
              child: Text(dialogContext.l10n.save),
            ),
          ],
        );
      },
    );
    if (picked == null || !mounted) return;
    setState(() => _everyMinutes = picked.clamp(5, 23 * 60 + 59));
  }

  Future<void> _pickTime() async {
    final picked = await pickTime(context, _time);
    if (picked != null && mounted) setState(() => _time = picked);
  }

  Future<void> _pickUntil() async {
    final picked = await pickTime(
      context,
      _until ?? const TimeOfDay(hour: 23, minute: 0),
    );
    if (picked != null && mounted) setState(() => _until = picked);
  }

  void _save() {
    if (_needsDays && _days.isEmpty) {
      AppSnackbar.error(context, context.l10n.select_one_day);
      return;
    }
    Navigator.of(context).pop(_built());
  }

  Reminder _built() {
    final hourOfPeriod = _time.hourOfPeriod;
    final hour24 = _time.period == DayPeriod.am
        ? (hourOfPeriod == 12 ? 0 : hourOfPeriod)
        : (hourOfPeriod == 12 ? 12 : hourOfPeriod + 12);

    final initial = widget.initial;
    final int? anchor;
    if (!_intervalMode) {
      anchor = null;
    } else if (initial != null &&
        initial.isInterval &&
        initial.everyDays == _everyDays &&
        initial.anchorEpochDay != null) {
      anchor = initial.anchorEpochDay;
    } else {
      anchor = DateTime.now().epochDay;
    }

    return Reminder(
      id: _id,
      hour: hour24,
      minute: _time.minute,
      days: _days.toList()..sort(),
      message: _message.text.trim(),
      everyDays: _intervalMode ? _everyDays : 1,
      everyMinutes: _intervalMode ? 0 : _everyMinutes,
      untilMinute: _intervalMode || _everyMinutes == 0 || _until == null
          ? null
          : _until!.hour * 60 + _until!.minute,
      anchorEpochDay: anchor,
      snoozeMinutes: _snooze,
      afterMiss: _afterMiss,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final minimal = context.watch<SettingsController>().isMinimalStyle;
    final express = context.watch<SettingsController>().isExpressStyle;
    return PopScope<Reminder>(
      onPopInvokedWithResult: _left,
      child: SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.initial == null
                          ? context.l10n.new_reminder
                          : context.l10n.edit_reminder,
                      style: sheetTitleStyle(context),
                    ),
                  ),
                  TextButton(
                    onPressed: (_needsDays && _days.isEmpty) ? null : _save,
                    child: Text(
                      context.l10n.save,
                      style: sheetActionStyle(context, size: 16),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_offersAfterMiss) ...[
                _AfterMissRow(value: _afterMiss, onChanged: _setAfterMiss),
                SizedBox(height: _afterMiss && !widget.followsHabit ? 0 : 16),
              ],
              if (widget.followsHabit)
                _HabitDaysNote(minimal: minimal)
              else if (_afterMiss)
                const SizedBox.shrink()
              else if (minimal)
                Row(
                  children: [
                    for (final mode in [
                      (false, context.l10n.repeat_weekly),
                      (true, context.l10n.repeat_interval),
                    ]) ...[
                      if (mode.$1) const SizedBox(width: 7),
                      Expanded(
                        child: CompactPill(
                          label: mode.$2,
                          selected: _intervalMode == mode.$1,
                          expand: true,
                          onTap: () =>
                              setState(() => _intervalMode = mode.$1),
                        ),
                      ),
                    ],
                  ],
                )
              else
                _ModeToggle(
                  intervalMode: _intervalMode,
                  onChanged: (interval) =>
                      setState(() => _intervalMode = interval),
                ),
              const SizedBox(height: 16),
              if (_intervalMode)
                minimal
                    ? CompactStepperRow(
                        label: context.l10n.every_n_days(_everyDays),
                        value: _everyDays.toDouble(),
                        min: 2,
                        max: _maxEvery.toDouble(),
                        onChanged: (v) =>
                            setState(() => _everyDays = v.round()),
                      )
                    : _IntervalStepper(
                        value: _everyDays,
                        min: 2,
                        max: _maxEvery,
                        onChanged: (v) => setState(() => _everyDays = v),
                      )
              else ...[
                if (!widget.followsHabit)
                Wrap(
                  spacing: minimal ? 7 : 8,
                  runSpacing: minimal ? 7 : 8,
                  children: [
                    for (final preset in [
                      (context.l10n.every_day, {1, 2, 3, 4, 5, 6, 7}),
                      (context.l10n.weekdays, {1, 2, 3, 4, 5}),
                      (context.l10n.weekends, {6, 7}),
                    ])
                      minimal
                          ? CompactPill(
                              label: preset.$1,
                              selected: _days.length == preset.$2.length &&
                                  _days.containsAll(preset.$2),
                              onTap: () => _applyPreset(preset.$2),
                            )
                          : _PresetChip(
                              label: preset.$1,
                              onTap: () => _applyPreset(preset.$2),
                            ),
                  ],
                ),
                if (!widget.followsHabit) ...[
                const SizedBox(height: 16),
                Text(context.l10n.days,
                    style: sheetBodyStyle(context, size: 13)),
                const SizedBox(height: 8),
                ],
                if (widget.followsHabit)
                  const SizedBox.shrink()
                else if (minimal)
                  CompactWeekdays(
                    selected: _days.toList()..sort(),
                    onChanged: (days) => setState(() {
                      _days
                        ..clear()
                        ..addAll(days);
                    }),
                  )
                else
                Row(
                  children: List.generate(7, (i) {
                    final day = (Habit.weekStart - 1 + i) % 7 + 1;
                    final active = _days.contains(day);
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: i == 6 ? 0 : 6),
                        child: Semantics(
                          button: true,
                          selected: active,
                          child: GestureDetector(
                            onTap: () => setState(() {
                              active ? _days.remove(day) : _days.add(day);
                            }),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color: active
                                    ? scheme.primary
                                    : scheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Center(
                                child: Text(
                                  WeekdayLabels.shortFrom(
                                    Localizations.localeOf(context).languageCode,
                                    Habit.weekStart,
                                  )[i],
                                  style: TextStyle(
                                    color: active
                                        ? scheme.onPrimary
                                        : context.tokens.muted,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
                if (!_afterMiss) ...[
                const SizedBox(height: 16),
                Text(context.l10n.repeat_hours,
                    style: sheetBodyStyle(context, size: 13)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: minimal ? 7 : 8,
                  runSpacing: minimal ? 7 : 8,
                  children: [
                    for (final minutes in _everyChoices)
                      if (express)
                        _SnoozeChip(
                          label: minutes == 0
                              ? context.l10n.off
                              : reminderEveryLabel(context, minutes),
                          selected: _everyMinutes == minutes,
                          onTap: () => setState(() => _everyMinutes = minutes),
                        )
                      else
                      CompactPill(
                        label: minutes == 0
                            ? context.l10n.off
                            : reminderEveryLabel(context, minutes),
                        selected: _everyMinutes == minutes,
                        onTap: () => setState(() => _everyMinutes = minutes),
                      ),
                    if (express)
                      _SnoozeChip(
                        label: _customEvery
                            ? reminderEveryLabel(context, _everyMinutes)
                            : context.l10n.snooze_custom,
                        selected: _customEvery,
                        onTap: _pickCustomEvery,
                      )
                    else
                    CompactPill(
                      label: _customEvery
                          ? reminderEveryLabel(context, _everyMinutes)
                          : context.l10n.snooze_custom,
                      selected: _customEvery,
                      onTap: _pickCustomEvery,
                    ),
                  ],
                ),
                ],
              ],
            const SizedBox(height: 20),
            Text(context.l10n.time,
                style: sheetBodyStyle(context, size: 13)),
            const SizedBox(height: 8),
            _TimeField(
              label: _time.format(context),
              minimal: minimal,
              onTap: _pickTime,
            ),
            if (!_intervalMode && _everyMinutes > 0) ...[
              const SizedBox(height: 20),
              Text(context.l10n.repeat_until,
                  style: sheetBodyStyle(context, size: 13)),
              const SizedBox(height: 8),
              _TimeField(
                label: _until?.format(context) ?? context.l10n.end_of_day,
                minimal: minimal,
                onTap: _pickUntil,
              ),
            ],
            const SizedBox(height: 20),
            Text(context.l10n.snooze_duration,
                style: sheetBodyStyle(context, size: 13)),
            const SizedBox(height: 8),
            Wrap(
              spacing: minimal ? 7 : 8,
              runSpacing: minimal ? 7 : 8,
              children: [
                for (final minutes in Reminder.snoozeChoices)
                  minimal
                      ? CompactPill(
                          label: context.l10n.minutes_short('$minutes'),
                          selected: _snooze == minutes,
                          onTap: () => setState(() => _snooze = minutes),
                        )
                      : _SnoozeChip(
                          label: context.l10n.minutes_short('$minutes'),
                          selected: _snooze == minutes,
                          onTap: () => setState(() => _snooze = minutes),
                        ),
                if (minimal)
                  CompactPill(
                    label: _customSnooze
                        ? context.l10n.minutes_short('$_snooze')
                        : context.l10n.snooze_custom,
                    selected: _customSnooze,
                    onTap: _pickCustomSnooze,
                  )
                else
                  _SnoozeChip(
                    label: _customSnooze
                        ? context.l10n.minutes_short('$_snooze')
                        : context.l10n.snooze_custom,
                    selected: _customSnooze,
                    onTap: _pickCustomSnooze,
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Text(context.l10n.reminder_message,
                style: sheetBodyStyle(context, size: 13)),
            const SizedBox(height: 8),
            AppTextField(
              controller: _message,
              hint: _afterMiss
                  ? context.l10n.reminder_after_miss_hint
                  : context.l10n.reminder_message_hint,
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: minimal ? 48 : 54,
              child: FilledButton(
                onPressed: (_needsDays && _days.isEmpty) ? null : _save,
                style: FilledButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(minimal ? 13 : 16),
                  ),
                ),
                child: Text(
                  context.l10n.save_reminder,
                  style: sheetActionStyle(context, size: minimal ? 15 : 16),
                ),
              ),
            ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

class _AfterMissRow extends StatelessWidget {
  const _AfterMissRow({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final express = context.watch<SettingsController>().isExpressStyle;
    return Semantics(
      toggled: value,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: Row(
          children: [
            Icon(LucideIcons.sprout, size: 20, color: context.tokens.muted),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.l10n.reminder_after_miss,
                      style: sheetHeadingStyle(context)),
                  const SizedBox(height: 2),
                  Text(context.l10n.reminder_after_miss_desc,
                      style: sheetBodyStyle(context, size: 12.5)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (express)
              ExpressSwitch(value: value, onChanged: onChanged)
            else
              Switch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

class _HabitDaysNote extends StatelessWidget {
  const _HabitDaysNote({required this.minimal});

  final bool minimal;

  @override
  Widget build(BuildContext context) {
    final accent = context.colors.primary;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(minimal ? 13 : 16),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.calendarCheck, size: 18, color: accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              context.l10n.reminder_habit_days_hint,
              style: sheetBodyStyle(context, size: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeToggle extends StatelessWidget {
  const _ModeToggle({required this.intervalMode, required this.onChanged});

  final bool intervalMode;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    Widget seg(String label, bool interval) {
      final active = interval == intervalMode;
      return Expanded(
        child: Semantics(
          button: true,
          selected: active,
          child: GestureDetector(
            onTap: () => onChanged(interval),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: active ? scheme.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: sheetLabelStyle(
                    context,
                    color: active ? scheme.onPrimary : context.tokens.muted,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          seg(context.l10n.repeat_weekly, false),
          seg(context.l10n.repeat_interval, true),
        ],
      ),
    );
  }
}

class _IntervalStepper extends StatelessWidget {
  const _IntervalStepper({
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    Widget btn(IconData icon, VoidCallback? onTap) => IconButton(
          onPressed: onTap,
          icon: Icon(icon,
              size: 20,
              color: onTap == null ? context.tokens.muted : scheme.primary),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              context.l10n.every_n_days(value),
              style: sheetOptionStyle(context, size: 14, selected: true),
            ),
          ),
          btn(LucideIcons.minus, value > min ? () => onChanged(value - 1) : null),
          btn(LucideIcons.plus, value < max ? () => onChanged(value + 1) : null),
        ],
      ),
    );
  }
}

class _SnoozeChip extends StatelessWidget {
  const _SnoozeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? scheme.primary.withValues(alpha: 0.18)
                : scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),

            border: Border.all(
              color: selected ? scheme.primary : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Text(
            label,
            style: sheetLabelStyle(
              context,
              color: selected ? scheme.primary : context.tokens.muted,
            ),
          ),
        ),
      ),
    );
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: context.colors.primary.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            label,
            style: sheetLabelStyle(
              context,
              size: 12,
              color: context.colors.primary,
            ),
          ),
        ),
      ),
    );
  }
}

class _TimeField extends StatelessWidget {
  const _TimeField({
    required this.label,
    required this.minimal,
    required this.onTap,
  });

  final String label;
  final bool minimal;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(minimal ? 13 : 16),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: minimal ? 14 : 16,
            vertical: minimal ? 13 : 16,
          ),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(minimal ? 13 : 16),
          ),
          child: Row(
            children: [
              Icon(
                LucideIcons.clock,
                color: minimal ? context.tokens.muted : scheme.primary,
                size: minimal ? 17 : 20,
              ),
              SizedBox(width: minimal ? 11 : 12),
              Text(label, style: sheetOptionStyle(context, selected: true)),
            ],
          ),
        ),
      ),
    );
  }
}
