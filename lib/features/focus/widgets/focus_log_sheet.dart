import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/express/express_button.dart';
import 'package:streak/core/express/express_shapes.dart';
import 'package:streak/core/express/express_surface.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/utils/app_snackbar.dart';
import 'package:streak/core/widgets/app_confirm_dialog.dart';
import 'package:streak/core/widgets/sheet_type.dart';
import 'package:streak/core/widgets/section_label.dart';
import 'package:streak/core/widgets/time_picker.dart';
import 'package:streak/features/focus/data/focus_session.dart';
import 'package:streak/features/focus/state/focus_actions.dart';
import 'package:streak/features/focus/state/focus_controller.dart';
import 'package:streak/features/focus/widgets/focus_duration_fields.dart';
import 'package:streak/features/habits/state/habits_controller.dart';
import 'package:streak/features/settings/state/settings_controller.dart';

Future<bool?> showFocusLogSheet(
  BuildContext context, {
  String? habitId,
  FocusSession? editing,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _FocusLog(
      habitId: editing?.habitId ?? habitId ?? '',
      editing: editing,
    ),
  );
}

class _FocusLog extends StatefulWidget {
  const _FocusLog({required this.habitId, this.editing});

  final String habitId;
  final FocusSession? editing;

  @override
  State<_FocusLog> createState() => _FocusLogState();
}

class _FocusLogState extends State<_FocusLog> {
  late String _habitId = widget.habitId;
  late DateTime _day = (widget.editing?.startedAt ?? AppClock.wallNow()).atMidnight;
  late TimeOfDay _time =
      TimeOfDay.fromDateTime(widget.editing?.startedAt ?? AppClock.wallNow());
  late int _minutes = widget.editing == null
      ? 25
      : (widget.editing!.seconds / 60).round().clamp(1, 24 * 60);
  final _selectedChip = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chip = _selectedChip.currentContext;
      if (chip != null) Scrollable.ensureVisible(chip, alignment: 0.5);
    });
  }

  Future<void> _delete() async {
    final old = widget.editing!;
    final confirmed = await showAppConfirmDialog(
      context,
      title: context.l10n.focus_delete_sessions,
      message: context.l10n.focus_delete_sessions_body(1),
      confirmLabel: context.l10n.delete,
    );
    if (confirmed != true || !mounted || _saving) return;
    _saving = true;
    final focus = context.read<FocusController>();
    final habits = context.read<HabitsController>();
    await countFocusTime(habits, focus, old, undo: true);
    await focus.removeSessions({old.id});
    if (!mounted) return;
    AppSnackbar.success(context, context.l10n.focus_sessions_deleted(1));
    AppNavigator.close(context, false);
  }

  Future<void> _pickDay() async {
    final today = AppClock.wallNow();
    final first = today.subtract(const Duration(days: 730));
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: _day.isBefore(first) ? _day : first,
      lastDate: today,
    );
    if (picked != null && mounted) setState(() => _day = picked.atMidnight);
  }

  Future<void> _pickTime() async {
    final picked = await pickTime(context, _time);
    if (picked != null && mounted) setState(() => _time = picked);
  }

  bool _saving = false;

  Future<void> _save() async {
    if (_saving) return;
    _saving = true;
    final focus = context.read<FocusController>();
    final habits = context.read<HabitsController>();
    final old = widget.editing;
    if (old != null) {
      await countFocusTime(habits, focus, old, undo: true);
      await focus.removeSessions({old.id});
    }
    final session = await focus.addSession(
          habitId: _habitId,
          startedAt: DateTime(
            _day.year,
            _day.month,
            _day.day,
            _time.hour,
            _time.minute,
          ),
          minutes: _minutes,
          label: old?.label ?? '',
          completed: old?.completed ?? true,
        );
    await creditFocusRound(habits, focus, session, on: session.countedOn);
    if (mounted) AppNavigator.close(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final habits = context.watch<HabitsController>().habits;
    final locale = Localizations.localeOf(context).toString();
    final express = context.watch<SettingsController>().isExpressStyle;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 2, bottom: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.editing == null
                          ? context.l10n.focus_log
                          : context.l10n.focus_edit_session,
                      style: sheetTitleStyle(context, size: 18),
                    ),
                  ),
                  if (widget.editing != null)
                    IconButton(
                      tooltip: context.l10n.delete,
                      onPressed: _delete,
                      icon: Icon(
                        LucideIcons.trash2,
                        color: context.tokens.danger,
                      ),
                    ),
                ],
              ),
            ),
            _Label(context.l10n.focus_log_habit),
            SizedBox(
              height: context.watch<SettingsController>().isMinimalStyle
                  ? 34
                  : 42,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  FocusChip(
                    key: _habitId.isEmpty ? _selectedChip : null,
                    label: context.l10n.focus_free_session,
                    icon: LucideIcons.timer,
                    selected: _habitId.isEmpty,
                    onTap: () => setState(() => _habitId = ''),
                  ),
                  for (final habit in habits) ...[
                    const SizedBox(width: 8),
                    FocusChip(
                      key: _habitId == habit.id ? _selectedChip : null,
                      label: habit.name,
                      selected: _habitId == habit.id,
                      onTap: () => setState(() => _habitId = habit.id),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: _PickField(
                    icon: LucideIcons.calendar,
                    label: context.l10n.focus_log_date,
                    value: DateFormat.yMMMd(locale).format(_day),
                    onTap: _pickDay,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _PickField(
                    icon: LucideIcons.clock,
                    label: context.l10n.time,
                    value: _time.format(context),
                    onTap: _pickTime,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            _Label(context.l10n.focus_duration),
            FocusDurationChips(
              minutes: _minutes,
              allowFlow: false,
              onChanged: (value) => setState(() => _minutes = value),
            ),
            const SizedBox(height: 20),
            if (express)
              ExpressButton(
                label: context.l10n.save,
                icon: LucideIcons.check,
                expand: true,
                onPressed: _save,
              )
            else
              SizedBox(
              height: 50,
              child: FilledButton(
                onPressed: _save,
                style: FilledButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Text(
                  context.l10n.save,
                  style: sheetActionStyle(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    if (context.watch<SettingsController>().isExpressStyle) {
      return SectionLabel(text);
    }
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 10),
      child: Text(text, style: sheetLabelStyle(context)),
    );
  }
}

class _PickField extends StatelessWidget {
  const _PickField({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final express = context.watch<SettingsController>().isExpressStyle;
    return Semantics(
      button: true,
      label: '$label $value',
      child: ExpressSquish(
        onTap: onTap,
        scale: express ? 0.965 : 1,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: express ? 12 : 14,
            vertical: 12,
          ),
          decoration: BoxDecoration(
            color: express
                ? expressSurface(context, level: 2)
                : context.colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(express ? 20 : 14),
          ),
          child: Row(
            children: [
              if (express)
                ExpressBlob(
                  size: 32,
                  color: context.colors.primary.withValues(alpha: 0.16),
                  shape: ExpressShape.cookie,
                  child: Icon(icon, size: 15, color: context.colors.primary),
                )
              else
                Icon(icon, size: 16, color: context.colors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: sheetLabelStyle(context, size: 11),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sheetHeadingStyle(context, size: 14),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
