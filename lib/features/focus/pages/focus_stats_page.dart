import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/extensions/color_extensions.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/extensions/inset_extensions.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:streak/core/widgets/app_empty_state.dart';
import 'package:streak/features/focus/data/focus_session.dart';
import 'package:streak/features/focus/data/focus_stats.dart';
import 'package:streak/features/focus/pages/express_focus_stats_page.dart';
import 'package:streak/features/focus/pages/focus_history_page.dart';
import 'package:streak/features/focus/pages/minimal_focus_stats_page.dart';
import 'package:streak/features/focus/state/focus_controller.dart';
import 'package:streak/features/focus/widgets/focus_insights.dart';
import 'package:streak/core/widgets/period_nav.dart';
import 'package:streak/features/focus/widgets/focus_period_bar.dart';
import 'package:streak/features/focus/widgets/focus_range_bars.dart';
import 'package:streak/features/habits/state/habits_controller.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:streak/features/settings/widgets/settings_rows.dart';
import 'package:streak/features/statistics/widgets/stat_charts.dart';
import 'package:streak/features/statistics/widgets/stat_kit.dart';

class FocusStatsPage extends StatefulWidget {
  const FocusStatsPage({super.key, this.habitId});

  final String? habitId;

  @override
  State<FocusStatsPage> createState() => _FocusStatsPageState();
}

class _FocusStatsPageState extends State<FocusStatsPage> {
  FocusRange _range = FocusRange.week;
  int _offset = 0;

  List<({String name, Color color, int count})> _ranking(
    FocusStats stats,
    HabitsController habits,
    Color accent,
  ) {
    final entries = [
      for (final entry in stats.perHabit.entries)
        (
          name: habits.byId(entry.key)?.name ?? context.l10n.focus_free_session,
          color: habits.byId(entry.key)?.color.shownIn(context) ?? context.tokens.muted,
          count: entry.value,
        ),
    ]..sort((a, b) => b.count.compareTo(a.count));
    return entries.take(8).toList();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    if (settings.isExpressStyle) {
      return ExpressFocusStatsPage(habitId: widget.habitId);
    }
    if (settings.isMinimalStyle) {
      return MinimalFocusStatsPage(habitId: widget.habitId);
    }

    context.select<FocusController, int>((f) => f.revision);
    final focus = context.read<FocusController>();
    final habits = context.watch<HabitsController>();
    final habit = widget.habitId == null ? null : habits.byId(widget.habitId!);
    final accent = habit?.color.shownIn(context) ?? context.colors.primary;

    FocusStats statsAt(int offset) => FocusStats.compute(
      sessions: focus.sessions,
      range: _range,
      now: AppClock.now(),
      weekStart: settings.weekStart,
      habitId: widget.habitId,
      offset: offset,
    );
    final stats = statsAt(_offset);

    final title = habit?.name ?? context.l10n.focus_stats;
    final body = stats.sessionCount == 0
          ? AppEmptyState(
              icon: LucideIcons.timer,
              title: context.l10n.no_data_yet,
              message: context.l10n.focus_history_empty_sub,
            )
          : ListView(
              padding: context.pagePadding(16, 8, 16, 28),
              children: [
                StatReveal(
                  child: StatPair(
                    left: MiniStat(
                      icon: LucideIcons.sun,
                      color: accent,
                      value: formatHoursShort(stats.todaySeconds),
                      label: context.l10n.today,
                    ),
                    right: MiniStat(
                      icon: LucideIcons.calendarDays,
                      color: context.tokens.info,
                      value: formatHoursShort(stats.weekSeconds),
                      label: context.l10n.week,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                StatReveal(
                  child: StatPair(
                    left: MiniStat(
                      icon: LucideIcons.calendarRange,
                      color: context.tokens.warning,
                      value: formatHoursShort(stats.monthSeconds),
                      label: context.l10n.month,
                    ),
                    right: MiniStat(
                      icon: LucideIcons.timer,
                      color: context.tokens.success,
                      value: formatHoursShort(stats.totalSeconds),
                      label: context.l10n.total,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                StatReveal(
                  child: StatPair(
                    left: MiniStat(
                      icon: LucideIcons.circlePlay,
                      color: accent,
                      value: '${stats.sessionCount}',
                      label: context.l10n.focus_sessions,
                    ),
                    right: MiniStat(
                      icon: LucideIcons.activity,
                      color: context.tokens.info,
                      value: formatHoursShort(stats.averageSeconds),
                      label: context.l10n.focus_average,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                StatReveal(
                  child: MiniStat(
                    icon: LucideIcons.flame,
                    color: context.tokens.warning,
                    value: context.l10n.count_days(stats.streak),
                    label: context.l10n.focus_streak,
                    wide: true,
                  ),
                ),
                const SizedBox(height: 16),
                StatReveal(
                  child: StatCard(
                    title: context.l10n.focus_total,
                    icon: LucideIcons.chartColumn,
                    color: accent,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Segmented(
                            options: [
                              context.l10n.week,
                              context.l10n.month,
                              context.l10n.year,
                            ],
                            index: FocusRange.values.indexOf(_range),
                            onChanged: (index) => setState(() {
                              _range = FocusRange.values[index];
                              _offset = 0;
                            }),
                          ),
                        ),
                        const SizedBox(height: 12),
                        FocusPeriodBar(
                          range: _range,
                          offset: _offset,
                          stats: stats,
                          accent: accent,
                          onOffset: (value) => setState(() => _offset = value),
                        ),
                        const SizedBox(height: 14),
                        PeriodSwipe(
                          key: ValueKey(_range),
                          offset: _offset,
                          onOffset: (value) => setState(() => _offset = value),
                          builder: (offset) {
                            final shown = offset == _offset ? stats : statsAt(offset);
                            return FocusRangeBars(
                              stats: shown,
                              range: _range,
                              color: accent,
                              stacks: widget.habitId == null
                                  ? focusStacks(context, shown, accent)
                                  : null,
                            );
                          },
                        ),
                        if (focusChangeLine(context, stats) case final change?) ...[
                          const SizedBox(height: 10),
                          Text(change, style: statLabel(context)),
                        ],
                      ],
                    ),
                  ),
                ),
                if (stats.measured > 0) ...[
                  const SizedBox(height: 16),
                  StatReveal(
                    child: StatCard(
                      title: context.l10n.focus_plan_vs_real,
                      icon: LucideIcons.scale,
                      color: accent,
                      child: FocusPlanFacts(
                        stats: stats,
                        headline: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: context.colors.onSurface,
                        ),
                        body: statLabel(context),
                      ),
                    ),
                  ),
                ],
                if (stats.rangeSeconds > 0) ...[
                  const SizedBox(height: 16),
                  StatReveal(
                    child: StatCard(
                      title: context.l10n.focus_by_hour,
                      icon: LucideIcons.clock,
                      color: accent,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.l10n.focus_busiest(
                              focusHour(context, stats.busiestHour),
                            ),
                            style: statLabel(context),
                          ),
                          const SizedBox(height: 12),
                          FocusHourBars(stats: stats, color: accent),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  StatReveal(
                    child: StatCard(
                      title: context.l10n.focus_by_weekday,
                      icon: LucideIcons.calendarDays,
                      color: accent,
                      child: FocusWeekdayBars(stats: stats, color: accent),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                StatReveal(
                  child: StatCard(
                    title: context.l10n.focus_heatmap,
                    icon: LucideIcons.grid2x2,
                    color: accent,
                    child: FocusHeat(stats: stats, color: accent),
                  ),
                ),
                if (widget.habitId == null && stats.perHabit.length > 1) ...[
                  const SizedBox(height: 16),
                  StatReveal(
                    child: StatCard(
                      title: context.l10n.by_habit,
                      icon: LucideIcons.listOrdered,
                      color: accent,
                      child: HabitRanking(
                        entries: _ranking(stats, habits, accent),
                        format: formatHoursShort,
                      ),
                    ),
                  ),
                ],
                if (stats.perLabel.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  StatReveal(
                    child: StatCard(
                      title: context.l10n.by_label,
                      icon: LucideIcons.tag,
                      color: accent,
                      child: HabitRanking(
                        entries: [
                          for (final entry in stats.labelRanking)
                            (name: entry.key, color: accent, count: entry.value),
                        ],
                        format: formatHoursShort,
                      ),
                    ),
                  ),
                ],
              ],
            );

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft),
          onPressed: () => AppNavigator.pop(),
        ),
        title: Text(title),
        actions: [
          IconButton(
            tooltip: context.l10n.focus_history,
            icon: const Icon(LucideIcons.history),
            onPressed: () => AppNavigator.push(
              FocusHistoryPage(habitId: widget.habitId),
            ),
          ),
        ],
      ),
      body: body,
    );
  }
}
