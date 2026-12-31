import 'dart:async';

import 'package:flutter/material.dart';
import 'package:streak/core/widgets/top_fade.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/extensions/inset_extensions.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/widgets/cover_image.dart';
import 'package:streak/core/icons/habit_glyph.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:streak/core/utils/app_snackbar.dart';
import 'package:streak/core/widgets/app_confirm_dialog.dart';
import 'package:streak/core/widgets/number_keypad_dialog.dart';
import 'package:streak/core/widgets/section_label.dart';
import 'package:streak/features/focus/data/focus_session.dart';
import 'package:streak/features/focus/pages/focus_stats_page.dart';
import 'package:streak/features/focus/widgets/focus_daily_bars.dart';
import 'package:streak/features/focus/widgets/focus_setup_parts.dart';
import 'package:streak/features/focus/pages/focus_page.dart';
import 'package:streak/features/focus/widgets/focus_pill.dart';
import 'package:streak/features/focus/state/focus_actions.dart';
import 'package:streak/features/focus/state/focus_controller.dart';
import 'package:streak/features/focus/widgets/focus_defaults_sheet.dart';
import 'package:streak/features/focus/widgets/focus_habit_sheet.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/pages/habit_form_page.dart';
import 'package:streak/features/habits/pages/journey_page.dart';
import 'package:streak/features/habits/pages/quant_stats_page.dart';
import 'package:streak/features/habits/state/habits_controller.dart';
import 'package:streak/features/habits/state/notes_controller.dart';
import 'package:streak/features/habits/widgets/scale_faces.dart';
import 'package:streak/features/habits/widgets/activity_calendar.dart';
import 'package:streak/features/habits/widgets/day_actions_sheet.dart';
import 'package:streak/features/habits/widgets/miss_reasons.dart';
import 'package:streak/features/habits/widgets/past_check_notice.dart';
import 'package:streak/core/minimal/minimal_kit.dart';
import 'package:streak/features/habits/widgets/minimal_detail_parts.dart';
import 'package:streak/features/habits/widgets/note_widgets.dart';
import 'package:streak/features/habits/widgets/check_history.dart';
import 'package:streak/features/habits/widgets/frequency_chip.dart';
import 'package:streak/features/habits/widgets/habit_checklist.dart';
import 'package:streak/features/habits/widgets/habit_heatmap.dart';
import 'package:streak/core/express/express_button.dart';
import 'package:streak/core/express/express_month.dart';
import 'package:streak/core/express/express_motion.dart';
import 'package:streak/core/express/express_type.dart';
import 'package:streak/features/statistics/widgets/year_heatmap.dart';
import 'package:streak/core/express/express_shapes.dart';
import 'package:streak/core/express/express_streak_row.dart';
import 'package:streak/core/express/express_tabs.dart';
import 'package:streak/core/express/express_surface.dart';
import 'package:streak/core/widgets/glass.dart';
import 'package:streak/features/habits/widgets/quant_daily_bars.dart';
import 'package:streak/features/habits/widgets/quantitative_progress.dart';
import 'package:streak/features/habits/pages/habit_stats_page.dart';
import 'package:streak/features/habits/widgets/saved_money.dart';
import 'package:streak/features/habits/widgets/share_card.dart';
import 'package:streak/features/habits/widgets/second_chances.dart';
import 'package:streak/features/habits/widgets/streak_summary.dart';
import 'package:streak/features/habits/widgets/focus_only_dialog.dart';
import 'package:streak/features/habits/widgets/unscheduled_day_dialog.dart';
import 'package:streak/features/habits/widgets/vacation_sheet.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:streak/core/extensions/color_extensions.dart';

class HabitDetailsPage extends StatefulWidget {
  const HabitDetailsPage({super.key, required this.habitId});

  final String habitId;

  @override
  State<HabitDetailsPage> createState() => _HabitDetailsPageState();
}

class _HabitDetailsPageState extends State<HabitDetailsPage> {
  late HeatmapMode _mode;
  DateTime? _month;

  @override
  void initState() {
    super.initState();
    final saved = context.read<SettingsController>().heatmapMode;
    _mode = HeatmapMode.values[saved.clamp(0, 2)];
  }

  @override
  void dispose() {
    if (AppNavigator.paneItem.value == widget.habitId) {
      AppNavigator.paneItem.value = null;
    }
    super.dispose();
  }

  void _changeMode(HeatmapMode mode) {
    setState(() {
      _mode = mode;
      _month = null;
    });
    context.read<SettingsController>().setHeatmapMode(mode.index);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<HabitsController>(
      builder: (context, controller, _) {
        final habit = controller.byId(widget.habitId);
        if (habit == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            AppNavigator.pop();
          });
          return const SizedBox.shrink();
        }

        Future<void> editAmount(DateTime date) async {
          if (habit.isScale) return logScale(context, habit, date: date);
          final allowed =
              await confirmUnscheduledDay(context, habit: habit, date: date);
          if (!allowed || !context.mounted) return;

          final current = habit.completions[date.dayKey]?.count ?? 0;
          final value = await showNumberKeypadDialog(
            context,
            title: DateFormat.yMMMMd(
              Localizations.localeOf(context).toString(),
            ).format(date),
            value: current,
            unit: habit.unitLabel,
            target: habit.hasGoal ? habit.perDayTarget : null,
            decimals: true,
            clock: habit.isTimeAmount,
            accent: habit.color.shownIn(context),
          );
          if (value != null && value != current) {
            await controller.setProgress(habit.id, date, value);
          }
        }

        Future<void> toggleDay(DateTime date) async {
          if (!await allowManualCheck(context, habit: habit, date: date)) return;
          if (!context.mounted) return;
          final allowed =
              await confirmUnscheduledDay(context, habit: habit, date: date);
          if (!allowed) return;
          final wasDone = habit.isCompletedOn(date);
          await controller.toggle(habit.id, date);
          if (!context.mounted) return;
          announcePastCheck(context, controller, habit, date, wasDone);
        }

        void toggle(DateTime date) {
          final prefs = context.read<SettingsController>();
          if (prefs.pastFirst && date.atMidnight.isBefore(AppClock.today())) {
            showDayActionsSheet(
              context,
              habit: habit,
              date: date,
              notesEnabled: prefs.notesEnabled,
            );
            return;
          }
          switch (habit.kind) {
            case HabitKind.positive:
              unawaited(toggleDay(date));
              break;
            case HabitKind.negative:
              final relapsed = habit.completions.containsKey(date.dayKey);
              relapsed
                  ? controller.clearRelapse(habit.id, date)
                  : controller.logRelapse(habit.id, date);
              break;
            case HabitKind.quantitative:
              unawaited(editAmount(date));
              break;
          }
        }

        final settings = context.watch<SettingsController>();
        final minimal = settings.isMinimalStyle;
        final express = settings.isExpressStyle;
        final notesOn = settings.notesEnabled;

        void openDay(DateTime date) => showDayActionsSheet(
              context,
              habit: habit,
              date: date,
              notesEnabled: notesOn,
            );

        return Scaffold(
          appBar: AppBar(
            toolbarHeight: minimal || express ? 52 : null,
            title: minimal || express
                ? null
                : Row(
              children: [
                HabitGlyph(glyph: habit.icon, photo: habit.iconPhoto, fill: 30, color: habit.color.shownIn(context), size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: _ClassicTitle(habit.name),
                ),
              ],
            ),
            leadingWidth: minimal || express ? null : 64,
            leading: minimal || express
                ? IconButton(
                    icon: const Icon(LucideIcons.x),
                    onPressed: () => AppNavigator.pop(),
                  )
                : Center(
                    child: GlassIconButton(
                      icon: LucideIcons.x,
                      size: 38,
                      tooltip: MaterialLocalizations.of(context)
                          .closeButtonTooltip,
                      onTap: () => AppNavigator.pop(),
                    ),
                  ),
            actions: minimal || express
                ? [
                    IconButton(
                      icon: const Icon(LucideIcons.share2),
                      tooltip: context.l10n.share_progress,
                      onPressed: () => showShareCard(context, habit),
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.pencil),
                      onPressed: () => AppNavigator.push(
                        HabitFormPage(habit: habit),
                        fullscreenDialog: true,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ]
                : [
                    GlassIconButton(
                      icon: LucideIcons.share2,
                      size: 38,
                      tooltip: context.l10n.share_progress,
                      onTap: () => showShareCard(context, habit),
                    ),
                    const SizedBox(width: 8),
                    GlassIconButton(
                      icon: LucideIcons.pencil,
                      size: 38,
                      tooltip: context.l10n.edit,
                      onTap: () => AppNavigator.push(
                        HabitFormPage(habit: habit),
                        fullscreenDialog: true,
                      ),
                    ),
                    const SizedBox(width: 16),
                  ],
          ),
          body: _SolidNavBar(child: _ExpressCards(on: express, child: _DetailBackground(
            coverPath: habit.coverPath,
            clarity: habit.coverClarity,
            spot: habit.coverSpot,
            child: ScrollTopFade(child: ListView(
              padding: context.pagePadding(16, 16, 16, 16),
              children: [
                if (minimal) MinimalDetailHeader(habit: habit),
                if (express) _ExpressHeader(habit: habit),
                if (!minimal) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FrequencyChip(habit: habit),
                  ),
                  const SizedBox(height: 14),
                ],
                if (habit.description.isNotEmpty) ...[
                  Text(
                    habit.description,
                    style: TextStyle(
                      fontSize: 15,
                      color: context.tokens.muted,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
                if (settings.focusEnabled && habit.needsFocusSession) ...[
                  if (minimal)
                    MinimalFocusRow(habit: habit)
                  else
                    _FocusTile(habit: habit),
                  const SizedBox(height: 20),
                ],
                if (habit.kind == HabitKind.quantitative) ...[
                  QuantitativeProgress(habit: habit),
                  const SizedBox(height: 20),
                  _Heading(
                    habit.isScale
                        ? context.l10n.scale_per_day
                        : context.l10n.quant_per_day,
                    trailing: QuantStatsLink(habit: habit),
                  ),
                  QuantDailyBars(habit: habit),
                  const SizedBox(height: 20),
                ],
                if (habit.hasSubsteps) ...[
                  _Heading(context.l10n.todays_checklist),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: HabitChecklist(habit: habit, header: true),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
                if (settings.focusEnabled &&
                    !habit.needsFocusSession &&
                    !habit.isScale) ...[
                  if (minimal)
                    MinimalFocusRow(habit: habit)
                  else
                    _FocusTile(habit: habit),
                  const SizedBox(height: 20),
                ],
                if (minimal) ...[
                  MinimalSection(
                    title: context.l10n.streaks,
                    gap: habit.usesChances ? 10 : 26,
                    trailing: habit.kind != HabitKind.quantitative &&
                            hasHabitStats(habit)
                        ? QuantStatsLink(habit: habit)
                        : null,
                    child: MinimalStreakTiles(habit: habit, mode: _mode, month: _month),
                  ),
                  if (habit.usesChances) ...[
                    SecondChancesCard(habit: habit),
                    const SizedBox(height: 20),
                  ],
                  if (habit.hasCost)
                    MinimalSection(
                      title: context.l10n.money_saved,
                      child: MinimalMoneyTiles(habit: habit),
                    ),
                ] else ...[
                  SectionLabel(
                    context.l10n.streaks,
                    trailing: habit.kind != HabitKind.quantitative &&
                            hasHabitStats(habit)
                        ? QuantStatsLink(habit: habit)
                        : null,
                  ),
                  StreakSummary(habit: habit, mode: _mode, month: _month),
                  if (habit.usesChances) ...[
                    SizedBox(height: express ? 10 : 12),
                    SecondChancesCard(habit: habit),
                  ],
                  if (habit.hasCost) ...[
                    const SizedBox(height: 12),
                    SavedMoneyCard(habit: habit),
                  ],
                  const SizedBox(height: 20),
                ],
                if (minimal)
                  MinimalHeading(
                    title: context.l10n.activity,
                    trailing: MinimalSegmented(
                      options: [
                        context.l10n.week,
                        context.l10n.month,
                        context.l10n.year,
                      ],
                      index: _mode.index.clamp(0, 2),
                      onChanged: (i) => _changeMode(HeatmapMode.values[i]),
                    ),
                  )
                else
                  SectionLabel(
                    context.l10n.activity,
                    trailing: express
                        ? null
                        : _ModeToggle(mode: _mode, onChanged: _changeMode),
                  ),
                if (express) ...[
                  ExpressTabs(
                    labels: [
                      context.l10n.week,
                      context.l10n.month,
                      context.l10n.year,
                    ],
                    index: _mode.index.clamp(0, 2),
                    onChanged: (i) => _changeMode(HeatmapMode.values[i]),
                  ),
                  const SizedBox(height: 12),
                ],
                _ActivityView(
                  habit: habit,
                  mode: _mode,
                  onToggle: toggle,
                  onLongPress: openDay,
                  onMonth: (month) => setState(() => _month = month),
                  showNotes: notesOn,
                  express: express,
                ),
                if (notesOn && _mode != HeatmapMode.year) const NoteLegend(),
                if (notesOn) _JourneyStrip(habit: habit),
                const SizedBox(height: 20),
                CheckHistoryTile(habit: habit),
                const SizedBox(height: 12),
                MissReasonsTile(habit: habit),
                if (minimal)
                  MinimalVacationRow(habit: habit)
                else
                  _VacationTile(habit: habit),
              ],
            )),
          ))),
        );
      },
    );
  }
}

class _SolidNavBar extends StatelessWidget {
  const _SolidNavBar({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: MediaQuery.removeViewPadding(
            context: context,
            removeBottom: true,
            child: child,
          ),
        ),
        ColoredBox(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: SizedBox(width: double.infinity, height: context.bottomInset),
        ),
      ],
    );
  }
}

class _ExpressCards extends StatelessWidget {
  const _ExpressCards({required this.on, required this.child});

  final bool on;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!on) return child;
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        cardTheme: theme.cardTheme.copyWith(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Express.cardRadius),
            side: BorderSide(color: expressHairlineColor(context)),
          ),
        ),
      ),
      child: child,
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, {this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) =>
      context.watch<SettingsController>().isMinimalStyle
          ? MinimalHeading(title: text, trailing: trailing)
          : SectionLabel(text, trailing: trailing);
}

class _JourneyStrip extends StatelessWidget {
  const _JourneyStrip({required this.habit});

  final Habit habit;

  @override
  Widget build(BuildContext context) {
    final shots = journeyShots(context.watch<NotesController>(), habit.id);
    if (shots.isEmpty) return const SizedBox.shrink();

    final preview = shots.take(8).toList();

    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Heading(
            context.l10n.journey,
            trailing: Semantics(
              button: true,
              child: GestureDetector(
                onTap: () => AppNavigator.push(
                  JourneyPage(habitId: habit.id, accent: habit.color.shownIn(context)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        context.l10n.journey_sub(shots.length),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: context.tokens.muted,
                        ),
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      LucideIcons.chevronRight,
                      size: 16,
                      color: context.tokens.muted,
                    ),
                  ],
                ),
              ),
            ),
          ),
          SizedBox(
            height: 92,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: preview.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, index) => Semantics(
                button: true,
                label: context.l10n.journey,
                child: GestureDetector(
                  onTap: () => showJourneyViewer(context, shots, index),
                  child: Container(
                    width: 92,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: context.colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: CoverImage.exists(preview[index].path)
                        ? CoverImage(path: preview[index].path)
                        : null,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailBackground extends StatelessWidget {
  const _DetailBackground({
    required this.coverPath,
    required this.clarity,
    required this.spot,
    required this.child,
  });

  final String coverPath;
  final int clarity;
  final Alignment spot;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final hasCover = CoverImage.exists(coverPath);
    if (!hasCover) return child;
    return Stack(
      children: [
        Positioned.fill(
          child: CoverImage(path: coverPath, clarity: clarity, spot: spot),
        ),
        Positioned.fill(
          child: ColoredBox(color: Colors.black.withValues(alpha: 0.78)),
        ),
        child,
      ],
    );
  }
}

class _ActivityView extends StatelessWidget {
  const _ActivityView({
    required this.habit,
    required this.mode,
    required this.onToggle,
    required this.onLongPress,
    required this.onMonth,
    required this.showNotes,
    required this.express,
  });

  final Habit habit;
  final HeatmapMode mode;
  final void Function(DateTime date) onToggle;
  final void Function(DateTime date)? onLongPress;
  final ValueChanged<DateTime> onMonth;
  final bool showNotes;
  final bool express;

  @override
  Widget build(BuildContext context) {
    if (express && mode == HeatmapMode.year) {
      return ExpressCard(
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
        child: YearHeatmap(
          year: AppClock.now().year,
          color: habit.color.shownIn(context),
          habit: habit,
          express: true,
        ),
      );
    }
    if (express && mode == HeatmapMode.month) {
      return ExpressMonthCalendar(
        habit: habit,
        onMonth: onMonth,
        onToggle: onToggle,
        onLongPress: onLongPress,
        showNotes: showNotes,
      );
    }
    if (express && mode == HeatmapMode.week) {
      return ExpressCard(
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
        child: ExpressStreakRow(
          habit: habit,
          height: 60,
          onToggle: onToggle,
          onLongPress: onLongPress,
          showNotes: showNotes,
        ),
      );
    }
    if (mode == HeatmapMode.month) {
      return ActivityCalendar(
        habit: habit,
        onMonth: onMonth,
        onToggle: onToggle,
        onLongPress: onLongPress,
        showNotes: showNotes,
      );
    }
    final dots = showNotes && mode == HeatmapMode.week;
    return Card(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, dots ? 8 : 16),
        child: HabitHeatmap(
          habit: habit,
          mode: mode,
          onToggle: mode == HeatmapMode.week ? onToggle : null,
          onLongPress: onLongPress,
          showNotes: showNotes && mode == HeatmapMode.week,
        ),
      ),
    );
  }
}

class _ExpressHeader extends StatelessWidget {
  const _ExpressHeader({required this.habit});

  final Habit habit;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Row(
        children: [
          ExpressBlob(
            size: 58,
            color: habit.color.shownIn(context).withValues(alpha: 0.18),
            shape: ExpressShape.cookie,
            child: HabitGlyph(
              glyph: habit.icon,
              photo: habit.iconPhoto,
              fill: 58,
              frame: const ExpressBorder(shape: ExpressShape.squircle),
              color: habit.color.shownIn(context),
              size: 27,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              habit.name,
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w900,
                height: 1.1,
                letterSpacing: -1.1,
                color: context.colors.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _VacationTile extends StatelessWidget {
  const _VacationTile({required this.habit});

  final Habit habit;

  @override
  Widget build(BuildContext context) {
    final color = context.tokens.info;
    final summary = vacationSummary(context, habit);
    final express = context.watch<SettingsController>().isExpressStyle;

    if (express) {
      return ExpressTile(
        icon: LucideIcons.palmtree,
        title: context.l10n.vacation_mode,
        value: summary,
        tint: color,
        onTap: () => showVacationSheet(context, habit: habit),
      );
    }

    return Card(
      child: ListTile(
        onTap: () => showVacationSheet(context, habit: habit),
        leading: Icon(LucideIcons.palmtree, size: 22, color: color),
        title: Text(
          context.l10n.vacation_mode,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: context.colors.onSurface,
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              summary,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: habit.isOnVacation ? color : context.tokens.muted,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              LucideIcons.chevronRight,
              size: 18,
              color: context.tokens.muted,
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeToggle extends StatelessWidget {
  const _ModeToggle({required this.mode, required this.onChanged});

  final HeatmapMode mode;
  final ValueChanged<HeatmapMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final options = [
      (HeatmapMode.week, context.l10n.week),
      (HeatmapMode.month, context.l10n.month),
      (HeatmapMode.year, context.l10n.year),
    ];
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (value, label) in options)
              Flexible(
                child: Semantics(
                  button: true,
                  selected: value == mode,
                  child: GestureDetector(
                    onTap: () => onChanged(value),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: value == mode
                            ? scheme.primary
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: value == mode
                              ? scheme.onPrimary
                              : context.tokens.muted,
                        ),
                      ),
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

String _focusLine(BuildContext context, int total, int week, int today) {
  final parts = [
    formatHoursShort(total),
    if (week > 0) '${context.l10n.week} ${formatHoursShort(week)}',
    if (today > 0) '${context.l10n.today} ${formatHoursShort(today)}',
  ];
  return parts.join('  ·  ');
}

class _FocusTile extends StatelessWidget {
  const _FocusTile({required this.habit});

  final Habit habit;

  Future<void> _openActions(BuildContext context) async {
    final action = await showFocusHabitSheet(context, habit: habit);
    if (action == null || !context.mounted) return;
    switch (action) {
      case FocusHabitAction.defaults:
        await showFocusDefaultsSheet(context, habit: habit);
      case FocusHabitAction.clearToday:
        await _clearToday(context);
    }
  }

  Future<void> _clearToday(BuildContext context) async {
    final focus = context.read<FocusController>();
    final ids = focus
        .sessionsForHabitOnDay(habit.id, AppClock.now())
        .map((s) => s.id)
        .toSet();
    if (ids.isEmpty) return;

    final confirmed = await showAppConfirmDialog(
      context,
      title: context.l10n.focus_delete_sessions,
      message: context.l10n.focus_delete_sessions_body(ids.length),
      confirmLabel: context.l10n.delete,
    );
    if (confirmed != true || !context.mounted) return;

    final habits = context.read<HabitsController>();
    for (final session in focus.sessions.where((s) => ids.contains(s.id))) {
      await countFocusTime(habits, focus, session, undo: true);
    }
    await focus.removeSessions(ids);
    if (!context.mounted) return;
    AppSnackbar.success(context, context.l10n.focus_sessions_deleted(ids.length));
  }

  @override
  Widget build(BuildContext context) {
    context.select<FocusController, int>((f) => f.revision);
    final focus = context.read<FocusController>();
    final seconds = focus.secondsForHabit(habit.id);
    final today = focus.secondsForHabitOnDay(habit.id, AppClock.now());
    final week = focus.secondsForHabitSince(
      habit.id,
      AppClock.now().startOfWeek(context.watch<SettingsController>().weekStart),
    );

    final express = context.watch<SettingsController>().isExpressStyle;

    return Card(
      child: Column(
        children: [
          InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () => AppNavigator.push(FocusStatsPage(habitId: habit.id)),
        onLongPress: () {
          unawaited(_openActions(context));
        },
        child: Padding(
          padding: express
              ? const EdgeInsets.fromLTRB(16, 14, 14, 14)
              : const EdgeInsets.fromLTRB(16, 12, 10, 12),
          child: Row(
            children: [
              if (express)
                ExpressBlob(
                  size: 44,
                  color: habit.color.shownIn(context).withValues(alpha: 0.18),
                  shape: ExpressShape.cookie,
                  child: Icon(LucideIcons.timer, size: 20, color: habit.color.shownIn(context)),
                )
              else
                Icon(LucideIcons.timer, size: 22, color: habit.color.shownIn(context)),
              SizedBox(width: express ? 14 : 18),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 150),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.focus_total,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: express
                          ? ExpressType.headline.at(
                              16,
                              weight: 800,
                              color: context.colors.onSurface,
                            )
                          : TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: context.colors.onSurface,
                            ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _focusLine(context, seconds, week, today),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: express
                          ? ExpressType.body.at(
                              12.5,
                              weight: 600,
                              color: context.tokens.muted,
                            )
                          : TextStyle(
                              fontSize: 12.5,
                              color: context.tokens.muted,
                            ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FocusQuickTimers(habit: habit),
                ),
              ),
              const SizedBox(width: 6),
              if (express)
                ExpressIconButton(
                  icon: LucideIcons.play,
                  tooltip: context.l10n.focus_start,
                  size: 46,
                  tint: habit.color.shownIn(context).computeLuminance() > 0.55
                      ? Colors.black
                      : Colors.white,
                  background: habit.color.shownIn(context),
                  resting: ExpressShape.cookie,
                  pressed: ExpressShape.flower,
                  onPressed: () => pushFocus(
                    context,
                    FocusPage(
                      startHabitId: habit.id,
                      startMinutes: habit.focusMinutes,
                      breakMinutes: habit.focusBreakMinutes,
                    ),
                  ),
                )
              else
                IconButton(
                  tooltip: context.l10n.focus_start,
                  icon: Icon(LucideIcons.circlePlay, color: habit.color.shownIn(context)),
                  onPressed: () => pushFocus(
                    context,
                    FocusPage(
                      startHabitId: habit.id,
                      startMinutes: habit.focusMinutes,
                      breakMinutes: habit.focusBreakMinutes,
                    ),
                  ),
                ),
            ],
          ),
        ),
          ),
          if (seconds > 0)
            Padding(
              padding: EdgeInsets.fromLTRB(14, 0, 14, express ? 2 : 12),
              child: FocusDailyBars(habit: habit),
            ),
        ],
      ),
    );
  }
}

class _ClassicTitle extends StatelessWidget {
  const _ClassicTitle(this.name);

  final String name;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final painter = TextPainter(
          text: TextSpan(text: name, style: DefaultTextStyle.of(context).style),
          maxLines: 1,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: box.maxWidth);
        final fits = !painter.didExceedMaxLines;
        painter.dispose();
        if (fits) return Text(name, maxLines: 1);
        return Text(
          name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 18, height: 1.15),
        );
      },
    );
  }
}
