import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/express/express_tabs.dart';
import 'package:streak/core/extensions/color_extensions.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/minimal/minimal_kit.dart';
import 'package:streak/core/utils/amount_format.dart';
import 'package:streak/core/widgets/app_text_field.dart';
import 'package:streak/core/widgets/hold_repeat_button.dart';
import 'package:streak/core/widgets/number_keypad_dialog.dart';
import 'package:streak/core/widgets/sheet_type.dart';
import 'package:streak/features/habits/data/category.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/data/substep.dart';
import 'package:streak/features/habits/widgets/flag_group.dart';
import 'package:streak/features/habits/widgets/habit_form_schedule.dart';
import 'package:streak/features/habits/widgets/minimal_form_fields.dart';
import 'package:streak/features/habits/widgets/quant_preset_grid.dart';
import 'package:streak/features/habits/widgets/saved_money.dart';
import 'package:streak/features/habits/widgets/substep_draft.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:streak/features/settings/widgets/minimal_settings_widgets.dart';
import 'package:streak/features/todos/state/todo_tags_controller.dart';

class KindSelector extends StatelessWidget {
  const KindSelector({
    super.key,
    required this.kind,
    required this.locked,
    required this.onChanged,
  });

  final HabitKind kind;
  final bool locked;
  final ValueChanged<HabitKind> onChanged;

  @override
  Widget build(BuildContext context) {
    final options = [
      (HabitKind.positive, context.l10n.kind_positive, LucideIcons.circleCheck),
      (HabitKind.negative, context.l10n.kind_negative, LucideIcons.ban),
      (HabitKind.quantitative, context.l10n.kind_quantitative, LucideIcons.gauge),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (var i = 0; i < options.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: _KindOption(
                  active: options[i].$1 == kind,
                  dimmed: locked && options[i].$1 != kind,
                  label: options[i].$2,
                  icon: options[i].$3,
                  onTap: locked ? null : () => onChanged(options[i].$1),
                ),
              ),
            ],
          ],
        ),
        if (locked) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              const SizedBox(width: 4),
              Icon(LucideIcons.lock, size: 13, color: context.tokens.muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  context.l10n.kind_locked_hint,
                  style: TextStyle(fontSize: 12, color: context.tokens.muted),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _KindOption extends StatelessWidget {
  const _KindOption({
    required this.active,
    required this.dimmed,
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final bool active;
  final bool dimmed;
  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    return Semantics(
      button: true,
      selected: active,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 180),
          opacity: dimmed ? 0.35 : 1,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              color: active ? scheme.primary : scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                Icon(icon,
                    size: 20, color: active ? scheme.onPrimary : context.tokens.muted),
                const SizedBox(height: 6),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: active ? scheme.onPrimary : context.tokens.muted,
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

class NegativeHint extends StatelessWidget {
  const NegativeHint({
    super.key,required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return FlagGroup(children: [
      FormInfoRow(
        icon: LucideIcons.shieldCheck,
        color: color,
        text: context.l10n.kind_negative_hint,
      ),
    ]);
  }
}

class FormInfoRow extends StatelessWidget {
  const FormInfoRow({
    super.key,
    required this.icon,
    required this.color,
    required this.text,
    this.title,
  });

  final IconData icon;
  final Color color;
  final String text;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final tone = color.shownIn(context);
    final minimal = sheetStyle(context) == 1;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(
        crossAxisAlignment: title == null
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: tone.withValues(alpha: 0.16),
            ),
            child: Icon(icon, size: 17, color: tone),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null) ...[
                  Text(title!, style: sheetHeadingStyle(context, size: minimal ? 13.5 : 14.5)),
                  const SizedBox(height: 2),
                ],
                Text(
                  text,
                  style: sheetBodyStyle(context, size: minimal ? 11.5 : 12.5).copyWith(height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class CostField extends StatelessWidget {
  const CostField({super.key, required this.controller, required this.color});

  final TextEditingController controller;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return FlagGroup(children: [
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FormInfoRow(
            icon: LucideIcons.wallet,
            color: color,
            title: context.l10n.cost_per_day,
            text: context.l10n.cost_note,
          ),
          FlagDetail(
            child: Row(
            children: [
              Expanded(
                child: AppTextField(
                  hint: '0',
                  controller: controller,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                ),
              ),
              const SizedBox(width: 10),
              CompactPill(
                label: context.watch<SettingsController>().currency,
                selected: true,
                color: color,
                onTap: () => showCurrencySheet(context),
              ),
            ],
          ),
          ),
        ],
      ),
    ]);
  }
}

const cleanGoalPresets = [7, 14, 30, 60, 90];

class AvoidExtras extends StatelessWidget {
  const AvoidExtras({
    super.key,
    required this.trackSpent,
    required this.cleanGoal,
    required this.color,
    required this.onTrackSpent,
    required this.onCleanGoal,
    this.compact = false,
  });

  final bool trackSpent;
  final int cleanGoal;
  final Color color;
  final ValueChanged<bool> onTrackSpent;
  final ValueChanged<int> onCleanGoal;
  final bool compact;

  Future<void> _pickGoal(BuildContext context) async {
    final value = await showNumberKeypadDialog(
      context,
      title: context.l10n.clean_goal,
      value: (cleanGoal > 0 ? cleanGoal : 30).toDouble(),
      unit: context.l10n.days.toLowerCase(),
      min: 1,
      accent: color,
    );
    if (value != null) onCleanGoal(value.round().clamp(1, 3650));
  }

  @override
  Widget build(BuildContext context) {
    return FlagGroup(
      children: [
        HabitFlagToggle(
          icon: LucideIcons.wallet,
          title: context.l10n.avoid_track_spent,
          hint: context.l10n.avoid_track_spent_sub,
          value: trackSpent,
          color: color,
          onChanged: onTrackSpent,
          compact: compact,
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
        HabitFlagToggle(
          icon: LucideIcons.flag,
          title: context.l10n.clean_goal,
          hint: cleanGoal > 0
              ? context.l10n.count_days(cleanGoal)
              : context.l10n.clean_goal_sub,
          value: cleanGoal > 0,
          color: color,
          onChanged: (on) => onCleanGoal(on ? 30 : 0),
          compact: compact,
        ),
        if (cleanGoal > 0)
          FlagDetail(
            child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final days in cleanGoalPresets)
                ChoiceChip(
                  label: Text(context.l10n.count_days(days)),
                  selected: days == cleanGoal,
                  showCheckmark: false,
                  selectedColor: color.withValues(alpha: 0.22),
                  onSelected: (_) => onCleanGoal(days),
                ),
              if (!cleanGoalPresets.contains(cleanGoal))
                ChoiceChip(
                  label: Text(context.l10n.count_days(cleanGoal)),
                  selected: true,
                  showCheckmark: false,
                  selectedColor: color.withValues(alpha: 0.22),
                  onSelected: (_) => _pickGoal(context),
                ),
              ActionChip(
                avatar: Icon(LucideIcons.pencil, size: 15, color: color),
                label: Text(context.l10n.custom),
                onPressed: () => _pickGoal(context),
              ),
            ],
          ),
          ),
          ],
        ),
      ],
    );
  }
}

class TotalGoalField extends StatelessWidget {
  const TotalGoalField({
    super.key,
    required this.goal,
    required this.unit,
    required this.label,
    required this.color,
    required this.onChanged,
    this.compact = false,
  });

  final double goal;
  final String unit;
  final String Function(double value) label;
  final Color color;
  final ValueChanged<double> onChanged;
  final bool compact;

  Future<void> _pick(BuildContext context) async {
    final value = await showNumberKeypadDialog(
      context,
      title: context.l10n.total_goal,
      value: goal > 0 ? goal : 100,
      unit: unit,
      min: 1,
      accent: color,
    );
    if (value != null) onChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    return FlagGroup(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
        HabitFlagToggle(
          icon: LucideIcons.target,
          title: context.l10n.total_goal,
          hint: context.l10n.total_goal_sub,
          value: goal > 0,
          color: color,
          onChanged: (on) => on ? _pick(context) : onChanged(0),
          compact: compact,
        ),
        if (goal > 0)
          FlagDetail(
            child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: ActionChip(
              avatar: Icon(LucideIcons.pencil, size: 15, color: color),
              label: Text(label(goal)),
              onPressed: () => _pick(context),
            ),
          ),
          ),
          ],
        ),
      ],
    );
  }
}

class BookPagesField extends StatelessWidget {
  const BookPagesField({
    super.key,
    required this.pages,
    required this.unit,
    required this.color,
    required this.onChanged,
    this.compact = false,
  });

  final double pages;
  final String unit;
  final Color color;
  final ValueChanged<double> onChanged;
  final bool compact;

  Future<void> _pick(BuildContext context) async {
    final value = await pickBookPages(context, pages: pages, unit: unit, color: color);
    if (value != null) onChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    return FlagGroup(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
        HabitFlagToggle(
          icon: LucideIcons.bookOpen,
          title: context.l10n.book_pages,
          hint: context.l10n.book_pages_sub,
          value: pages > 0,
          color: color,
          onChanged: (on) => on ? _pick(context) : onChanged(0),
          compact: compact,
        ),
        if (pages > 0)
          FlagDetail(
            child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: ActionChip(
              avatar: Icon(LucideIcons.pencil, size: 15, color: color),
              label: Text('${formatAmount(pages)} $unit'.trim()),
              onPressed: () => _pick(context),
            ),
          ),
          ),
          ],
        ),
      ],
    );
  }
}

Future<double?> pickBookPages(
  BuildContext context, {
  required double pages,
  required String unit,
  required Color color,
  String? title,
}) =>
    showNumberKeypadDialog(
      context,
      title: title ?? context.l10n.book_pages,
      value: pages > 0 ? pages : 300,
      unit: unit,
      min: 1,
      accent: color,
    );

class TodoLinkField extends StatelessWidget {
  const TodoLinkField({
    super.key,
    required this.link,
    required this.color,
    required this.onChanged,
    this.compact = false,
  });

  final String link;
  final Color color;
  final ValueChanged<String> onChanged;
  final bool compact;

  List<String> get _ids => link.isEmpty ? const [] : link.split(',');

  Future<void> _pick(BuildContext context) {
    final picked = _ids;
    final tags = context
        .read<TodoTagsController>()
        .tags
        .where((tag) => !picked.contains(tag.id))
        .toList();
    if (tags.isEmpty) return Future.value();
    return showOptionSheet(
      context,
      title: context.l10n.todo_link,
      options: [for (final tag in tags) tag.name],
      icons: [for (final tag in tags) CategoryIcons.resolve(tag.icon)],
      index: -1,
      onSelected: (index) => onChanged([...picked, tags[index].id].join(',')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<TodoTagsController>();
    final linked = [
      for (final id in _ids)
        if (controller.byId(id) case final tag?) tag,
    ];
    final more = controller.tags.length > linked.length;
    return FlagGroup(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HabitFlagToggle(
              icon: LucideIcons.listChecks,
              title: context.l10n.todo_link,
              hint: context.l10n.todo_link_sub,
              value: linked.isNotEmpty,
              color: color,
              onChanged: (on) => on ? _pick(context) : onChanged(''),
              compact: compact,
            ),
            if (linked.isNotEmpty)
              FlagDetail(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final tag in linked)
                        InputChip(
                          avatar: Icon(
                            CategoryIcons.resolve(tag.icon),
                            size: 15,
                            color: tag.color,
                          ),
                          label: Text(tag.name),
                          deleteIcon: const Icon(LucideIcons.x, size: 15),
                          onDeleted: () => onChanged(
                            [for (final t in linked) if (t.id != tag.id) t.id].join(','),
                          ),
                        ),
                      if (more)
                        ActionChip(
                          avatar: const Icon(LucideIcons.plus, size: 15),
                          label: Text(context.l10n.todo_link_more),
                          onPressed: () => _pick(context),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class FocusOnlyToggle extends StatelessWidget {
  const FocusOnlyToggle({
    super.key,
    required this.value,
    required this.color,
    required this.onChanged,
    this.compact = false,
  });

  final bool value;
  final Color color;
  final ValueChanged<bool> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) => HabitFlagToggle(
        icon: LucideIcons.timer,
        title: context.l10n.focus_only,
        hint: context.l10n.focus_only_hint,
        value: value,
        color: color,
        onChanged: onChanged,
        compact: compact,
      );
}

class TrackingToggle extends StatelessWidget {
  const TrackingToggle({
    super.key,
    required this.value,
    required this.color,
    required this.onChanged,
    this.compact = false,
  });

  final bool value;
  final Color color;
  final ValueChanged<bool> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) => HabitFlagToggle(
        icon: LucideIcons.activity,
        title: context.l10n.just_tracking,
        hint: context.l10n.just_tracking_sub,
        value: value,
        color: color,
        onChanged: onChanged,
        compact: compact,
      );
}

class NoGoalToggle extends StatelessWidget {
  const NoGoalToggle({
    super.key,
    required this.value,
    required this.color,
    required this.onChanged,
    this.compact = false,
  });

  final bool value;
  final Color color;
  final ValueChanged<bool> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) => HabitFlagToggle(
        icon: LucideIcons.chartLine,
        title: context.l10n.no_goal,
        hint: context.l10n.no_goal_sub,
        value: value,
        color: color,
        onChanged: onChanged,
        compact: compact,
      );
}

class AtMostToggle extends StatelessWidget {
  const AtMostToggle({
    super.key,
    required this.value,
    required this.color,
    required this.onChanged,
    this.compact = false,
  });

  final bool value;
  final Color color;
  final ValueChanged<bool> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) => HabitFlagToggle(
        icon: LucideIcons.gauge,
        title: context.l10n.at_most,
        hint: context.l10n.at_most_sub,
        value: value,
        color: color,
        onChanged: onChanged,
        compact: compact,
      );
}

class EmptyIsZeroToggle extends StatelessWidget {
  const EmptyIsZeroToggle({
    super.key,
    required this.value,
    required this.color,
    required this.onChanged,
    this.compact = false,
  });

  final bool value;
  final Color color;
  final ValueChanged<bool> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) => HabitFlagToggle(
        icon: LucideIcons.calendarCheck,
        title: context.l10n.empty_is_zero,
        hint: context.l10n.empty_is_zero_sub,
        value: value,
        color: color,
        onChanged: onChanged,
        compact: compact,
      );
}

class AnyAmountToggle extends StatelessWidget {
  const AnyAmountToggle({
    super.key,
    required this.value,
    required this.color,
    required this.onChanged,
    this.compact = false,
  });

  final bool value;
  final Color color;
  final ValueChanged<bool> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) => HabitFlagToggle(
        icon: LucideIcons.circleCheck,
        title: context.l10n.any_amount,
        hint: context.l10n.any_amount_sub,
        value: value,
        color: color,
        onChanged: onChanged,
        compact: compact,
      );
}

class AnyStepsToggle extends StatelessWidget {
  const AnyStepsToggle({
    super.key,
    required this.value,
    required this.color,
    required this.onChanged,
    required this.needed,
    required this.total,
    required this.onNeeded,
    this.compact = false,
  });

  final bool value;
  final Color color;
  final ValueChanged<bool> onChanged;
  final int needed;
  final int total;
  final ValueChanged<int> onNeeded;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final shown = needed.clamp(1, total < 1 ? 1 : total);
    return FlagGroup(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
        HabitFlagToggle(
          icon: LucideIcons.listChecks,
          title: context.l10n.any_step,
          hint: value && total > 1
              ? context.l10n.steps_needed_sub(shown, total)
              : context.l10n.any_step_sub,
          value: value,
          color: color,
          onChanged: onChanged,
          compact: compact,
        ),
        if (value && total > 2)
          FlagDetail(
            child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var n = 1; n < total; n++)
                ChoiceChip(
                  label: Text('$n'),
                  selected: n == shown,
                  showCheckmark: false,
                  selectedColor: color.withValues(alpha: 0.22),
                  onSelected: (_) => onNeeded(n),
                ),
            ],
          ),
          ),
          ],
        ),
      ],
    );
  }
}

class FromLastDoneToggle extends StatelessWidget {
  const FromLastDoneToggle({
    super.key,
    required this.value,
    required this.color,
    required this.onChanged,
    this.compact = false,
  });

  final bool value;
  final Color color;
  final ValueChanged<bool> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) => HabitFlagToggle(
        icon: LucideIcons.history,
        title: context.l10n.from_last_done,
        hint: context.l10n.from_last_done_sub,
        value: value,
        color: color,
        onChanged: onChanged,
        compact: compact,
      );
}

class MonthWeekdayToggle extends StatelessWidget {
  const MonthWeekdayToggle({
    super.key,
    required this.value,
    required this.start,
    required this.color,
    required this.onChanged,
    this.compact = false,
  });

  final bool value;
  final DateTime start;
  final Color color;
  final ValueChanged<bool> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) => HabitFlagToggle(
        icon: LucideIcons.calendarDays,
        title: context.l10n.month_weekday,
        hint: context.l10n.month_weekday_sub(monthWeekdayLabel(context, start)),
        value: value,
        color: color,
        onChanged: onChanged,
        compact: compact,
      );
}

class DifficultyPicker extends StatelessWidget {
  const DifficultyPicker({
    super.key,
    required this.value,
    required this.color,
    required this.onChanged,
    this.compact = false,
  });

  final int value;
  final Color color;
  final ValueChanged<int> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final options = [
      (context.l10n.difficulty_easy, LucideIcons.feather),
      (context.l10n.difficulty_medium, LucideIcons.gauge),
      (context.l10n.difficulty_hard, LucideIcons.mountain),
    ];
    final labels = [for (final option in options) option.$1];

    return FlagGroup(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
        HabitFlagToggle(
          icon: LucideIcons.mountain,
          title: context.l10n.difficulty,
          hint: context.l10n.difficulty_hint,
          value: value > 0,
          color: color,
          compact: compact,
          onChanged: (on) => onChanged(on ? 2 : 0),
        ),
        if (value > 0)
          FlagDetail(
            child: settings.isMinimalStyle
                ? MinimalSegmented(
              expand: true,
              index: value - 1,
              options: labels,
              onChanged: (i) => onChanged(i + 1),
            )
          : settings.isExpressStyle
            ? ExpressTabs(
              labels: labels,
              index: value - 1,
              onChanged: (i) => onChanged(i + 1),
            )
          : Row(
              children: [
                for (var i = 0; i < options.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: _KindOption(
                      active: value == i + 1,
                      dimmed: false,
                      label: options[i].$1,
                      icon: options[i].$2,
                      onTap: () => onChanged(i + 1),
                    ),
                  ),
                ],
              ],
            ),
          ),
          ],
        ),
      ],
    );
  }
}

class SubstepsEditor extends StatefulWidget {
  const SubstepsEditor({
    super.key,
    required this.substeps,
    required this.color,
    required this.onChanged,
  });

  final List<Substep> substeps;
  final Color color;
  final ValueChanged<List<Substep>> onChanged;

  @override
  State<SubstepsEditor> createState() => _SubstepsEditorState();
}

class _SubstepsEditorState extends State<SubstepsEditor> {
  late List<SubstepDraft> _steps;

  @override
  void initState() {
    super.initState();
    _steps = widget.substeps
        .map((s) => SubstepDraft(s.id, TextEditingController(text: s.title)))
        .toList();
  }

  @override
  void dispose() {
    for (final step in _steps) {
      step.controller.dispose();
    }
    _focus.dispose();
    super.dispose();
  }

  void _emit() => widget.onChanged(
        _steps
            .map((s) => Substep(id: s.id, title: s.controller.text.trim()))
            .toList(),
      );

  String? _fresh;
  final _focus = FocusNode();

  void _add() {
    setState(() {
      _fresh = DateTime.now().microsecondsSinceEpoch.toString();
      _steps.add(SubstepDraft(_fresh!, TextEditingController()));
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
    _emit();
  }

  void _remove(int index) {
    final removed = _steps[index];
    setState(() => _steps.removeAt(index));

    WidgetsBinding.instance
        .addPostFrameCallback((_) => removed.controller.dispose());
    _emit();
  }

  void _move(int from, int to) {
    setState(() => _steps.insert(to > from ? to - 1 : to, _steps.removeAt(from)));
    _emit();
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      semanticContainer: false,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(LucideIcons.listChecks, size: 17, color: widget.color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.l10n.checklist_hint,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: context.tokens.muted,
                    ),
                  ),
                ),
              ],
            ),
            if (_steps.isNotEmpty) const SizedBox(height: 14),
            ReorderableListView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              padding: EdgeInsets.zero,
              onReorder: _move,
              proxyDecorator: (child, _, __) =>
                  Material(type: MaterialType.transparency, child: child),
              children: [
            for (var i = 0; i < _steps.length; i++)
              Padding(
                key: ValueKey(_steps[i].id),
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    ReorderableDragStartListener(
                      index: i,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(0, 10, 8, 10),
                        child: Icon(LucideIcons.gripVertical,
                            size: 17, color: context.tokens.muted),
                      ),
                    ),
                    Expanded(
                      child: AppTextField(
                        hint: context.l10n.step_hint,
                        controller: _steps[i].controller,
                        focusNode: _steps[i].id == _fresh ? _focus : null,
                        onChanged: (_) => _emit(),
                      ),
                    ),
                    IconButton(
                      onPressed: () => _remove(i),
                      icon: Icon(
                        LucideIcons.x,
                        size: 20,
                        color: context.tokens.muted,
                      ),
                    ),
                  ],
                ),
              ),
              ],
            ),
            SizedBox(
              height: _steps.isEmpty &&
                      context.watch<SettingsController>().isExpressStyle
                  ? 14
                  : 4,
            ),
            Semantics(
              button: true,
              child: GestureDetector(
                onTap: _add,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    color: context.colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(LucideIcons.plus, size: 18, color: widget.color),
                      const SizedBox(width: 8),
                      Text(
                        context.l10n.add_step,
                        style: TextStyle(
                          color: widget.color,
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ],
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

class QuantitativeFields extends StatelessWidget {
  const QuantitativeFields({
    super.key,
    required this.quantKind,
    required this.unitController,
    required this.target,
    required this.increment,
    required this.steps,
    required this.color,
    required this.onPresetSelected,
    required this.onSteps,
    required this.onUnitChanged,
    required this.onTargetChanged,
    required this.onIncrementChanged,
    this.showGoal = true,
    this.step,
    this.unitFocus,
  });

  final QuantKind quantKind;
  final TextEditingController unitController;
  final FocusNode? unitFocus;
  final double target;
  final double increment;
  final bool steps;
  final Color color;
  final ValueChanged<QuantKind> onPresetSelected;
  final VoidCallback onSteps;
  final VoidCallback onUnitChanged;
  final ValueChanged<double> onTargetChanged;
  final ValueChanged<double> onIncrementChanged;
  final bool showGoal;
  final double? step;

  double get _step => switch (quantKind) {
        QuantKind.water => 50,
        QuantKind.time => 5,
        QuantKind.reading || QuantKind.generic || QuantKind.scale => 1,
      };

  @override
  Widget build(BuildContext context) {
    final time = quantKind == QuantKind.time;
    final scale = quantKind == QuantKind.scale;
    final unit =
        time ? context.l10n.unit_min_short : unitController.text.trim();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            QuantPresetGrid(
              quantKind: quantKind,
              steps: steps,
              color: color,
              onSelected: onPresetSelected,
              onSteps: onSteps,
            ),
            if (!time && !scale) ...[
              const SizedBox(height: 16),
              AppTextField(
                hint: context.l10n.quant_unit_hint,
                controller: unitController,
                focusNode: unitFocus,
                onChanged: (_) => onUnitChanged(),
              ),
            ],
            if (showGoal && !scale) const SizedBox(height: 12),
            if (showGoal && !scale) _QuantityStepperRow(
              label: context.l10n.quant_daily_goal,
              value: target,
              unit: unit,
              step: step ?? _step,
              min: 0.01,
              clock: time,
              onChanged: onTargetChanged,
            ),
            if (!scale) const SizedBox(height: 8),
            if (!scale) _QuantityStepperRow(
              label: context.l10n.quant_tap_amount,
              value: increment,
              unit: unit,
              step: step ?? _step,
              min: 0.01,
              clock: time,
              onChanged: onIncrementChanged,
            ),
          ],
        ),
      ),
    );
  }
}

class _QuantityStepperRow extends StatelessWidget {
  const _QuantityStepperRow({
    required this.label,
    required this.value,
    required this.unit,
    required this.step,
    required this.min,
    required this.clock,
    required this.onChanged,
  });

  final String label;
  final double value;
  final String unit;
  final double step;
  final double min;
  final bool clock;
  final ValueChanged<double> onChanged;

  Future<void> _promptValue(BuildContext context) async {
    final result = await showNumberKeypadDialog(
      context,
      title: label,
      value: value,
      unit: unit,
      min: min,
      decimals: true,
      clock: clock,
    );
    if (result != null) onChanged(result);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: scheme.onSurface, fontWeight: FontWeight.w600),
            ),
          ),
          HoldRepeatButton(
            icon: LucideIcons.minus,
label: context.l10n.a11y_decrease,
            onTap: value - step >= min ? () => onChanged(value - step) : null,
          ),
          Semantics(
            button: true,
            child: InkWell(
              onTap: () => _promptValue(context),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                constraints: const BoxConstraints(minWidth: 60),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                alignment: Alignment.center,
                child: Text(
                  clock
                      ? formatMinutes(value)
                      : unit.isEmpty
                          ? formatAmount(value)
                          : '${formatAmount(value)} $unit',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    decoration: TextDecoration.underline,
                    decorationStyle: TextDecorationStyle.dotted,
                    decorationColor: scheme.primary.withValues(alpha: 0.6),
                  ),
                ),
              ),
            ),
          ),
          HoldRepeatButton(
            icon: LucideIcons.plus,
label: context.l10n.a11y_increase,
            onTap: () => onChanged(value + step),
          ),
        ],
      ),
    );
  }
}
