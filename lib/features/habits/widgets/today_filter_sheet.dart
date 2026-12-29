import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/express/express_switch.dart';
import 'package:streak/core/express/express_tabs.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/minimal/minimal_kit.dart';
import 'package:streak/core/widgets/app_text_field.dart';
import 'package:streak/core/widgets/sheet_type.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/state/habits_controller.dart';
import 'package:streak/features/habits/widgets/habit_heatmap.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:streak/features/settings/widgets/settings_rows.dart';

bool todayFiltered(SettingsController settings) =>
    settings.todayOnly ||
    settings.hideTracking ||
    settings.hideClean;

Future<void> showTodayFilterSheet(
  BuildContext context, {
  HeatmapMode? mode,
  ValueChanged<HeatmapMode>? onMode,
  String query = '',
  ValueChanged<String>? onQuery,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _TodayFilterSheet(
      mode: mode,
      onMode: onMode,
      query: query,
      onQuery: onQuery,
    ),
  );
}

class _TodayFilterSheet extends StatefulWidget {
  const _TodayFilterSheet({
    this.mode,
    this.onMode,
    this.query = '',
    this.onQuery,
  });

  final HeatmapMode? mode;
  final ValueChanged<HeatmapMode>? onMode;
  final String query;
  final ValueChanged<String>? onQuery;

  @override
  State<_TodayFilterSheet> createState() => _TodayFilterSheetState();
}

class _TodayFilterSheetState extends State<_TodayFilterSheet> {
  late HeatmapMode? _mode = widget.mode;
  late final _query = TextEditingController(text: widget.query);

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _pick(int index) {
    final mode = HeatmapMode.values[index];
    setState(() => _mode = mode);
    widget.onMode?.call(mode);
  }

  @override
  Widget build(BuildContext context) {
    final mode = _mode;
    final modes = [context.l10n.week, context.l10n.month, context.l10n.year];
    final settings = context.watch<SettingsController>();
    final tracked = context.select<HabitsController, bool>(
      (habits) => habits.habits.any((habit) => habit.tracking && !habit.isScale),
    );
    final avoids = context.select<HabitsController, bool>(
      (habits) => habits.habits.any((habit) => habit.kind == HabitKind.negative),
    );
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l10n.today_filter,
              style: sheetTitleStyle(context, size: 18),
            ),
            const SizedBox(height: 18),
            if (widget.onQuery != null) ...[
              AppTextField(
                hint: context.l10n.habits_search,
                controller: _query,
                autofocus: true,
                onChanged: widget.onQuery,
              ),
              const SizedBox(height: 18),
            ],
            if (mode != null) ...[
              if (settings.isExpressStyle)
                ExpressTabs(
                  labels: modes,
                  index: mode.index.clamp(0, 2),
                  onChanged: _pick,
                )
              else
                Row(
                  children: [
                    Icon(
                      LucideIcons.calendarRange,
                      size: 20,
                      color: context.tokens.muted,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        context.l10n.today_view,
                        style: sheetHeadingStyle(context),
                      ),
                    ),
                    if (settings.isMinimalStyle)
                      MinimalSegmented(
                        options: modes,
                        index: mode.index.clamp(0, 2),
                        onChanged: _pick,
                      )
                    else
                    Segmented(
                      options: modes,
                      index: mode.index.clamp(0, 2),
                      onChanged: _pick,
                    ),
                  ],
                ),
              const SizedBox(height: 18),
            ],
            _FilterRow(
              icon: LucideIcons.calendarCheck,
              title: context.l10n.today_only,
              subtitle: context.l10n.today_only_sub,
              value: settings.todayOnly,
              onChanged: settings.setTodayOnly,
            ),
            const SizedBox(height: 18),
            _FilterRow(
              icon: LucideIcons.listChecks,
              title: context.l10n.hide_done,
              subtitle: context.l10n.hide_done_sub,
              value: settings.hideDone,
              onChanged: settings.setHideDone,
            ),
            if (tracked || settings.hideTracking) ...[
              const SizedBox(height: 18),
              _FilterRow(
                icon: LucideIcons.eyeOff,
                title: context.l10n.tracking_hide,
                subtitle: context.l10n.tracking_hide_sub,
                value: settings.hideTracking,
                onChanged: settings.setHideTracking,
              ),
            ],
            if (avoids || settings.hideClean) ...[
              const SizedBox(height: 18),
              _FilterRow(
                icon: LucideIcons.shieldCheck,
                title: context.l10n.hide_clean,
                subtitle: context.l10n.hide_clean_sub,
                value: settings.hideClean,
                onChanged: settings.setHideClean,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FilterRow extends StatelessWidget {
  const _FilterRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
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
            Icon(icon, size: 20, color: context.tokens.muted),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: sheetHeadingStyle(context)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: sheetBodyStyle(context, size: 12.5)),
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

class TodayAllDone extends StatelessWidget {
  const TodayAllDone({super.key, this.noMatch = false});

  final bool noMatch;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(
            noMatch ? LucideIcons.searchX : LucideIcons.circleCheckBig,
            size: 36,
            color: context.tokens.muted,
          ),
          const SizedBox(height: 12),
          Text(
            noMatch ? context.l10n.todo_search_empty : context.l10n.all_done_today,
            textAlign: TextAlign.center,
            style: sheetHeadingStyle(context, size: 16),
          ),
        ],
      ),
    );
  }
}
