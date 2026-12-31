import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/express/express_motion.dart';
import 'package:streak/core/express/express_page.dart';
import 'package:streak/core/express/express_shapes.dart';
import 'package:streak/core/express/express_surface.dart';
import 'package:streak/core/express/express_type.dart';
import 'package:streak/core/express/express_tabs.dart';
import 'package:streak/core/express/express_wave.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/extensions/inset_extensions.dart';
import 'package:streak/core/i18n/date_labels.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:streak/core/utils/responsive.dart';
import 'package:streak/core/widgets/app_empty_state.dart';
import 'package:streak/core/widgets/section_label.dart';
import 'package:streak/core/widgets/stat_columns.dart';
import 'package:streak/features/focus/data/focus_session.dart';
import 'package:streak/features/focus/pages/focus_stats_page.dart';
import 'package:streak/features/focus/state/focus_controller.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/pages/quant_stats_page.dart';
import 'package:streak/features/habits/state/habits_controller.dart';
import 'package:streak/features/room/widgets/room_entry.dart';
import 'package:streak/features/habits/widgets/saved_money.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:streak/features/statistics/data/habit_stats.dart';
import 'package:streak/features/statistics/widgets/consistency_period.dart';
import 'package:streak/features/statistics/widgets/period_totals.dart';
import 'package:streak/features/statistics/widgets/express_line_chart.dart';
import 'package:streak/features/statistics/widgets/express_stat_kit.dart';
import 'package:streak/features/statistics/widgets/stat_charts.dart';
import 'package:streak/features/statistics/widgets/stat_line_charts.dart';
import 'package:streak/features/statistics/widgets/year_heatmap.dart';
import 'package:streak/core/extensions/color_extensions.dart';

class ExpressStatisticsPage extends StatefulWidget {
  const ExpressStatisticsPage({super.key});

  @override
  State<ExpressStatisticsPage> createState() => _ExpressStatisticsPageState();
}

class _ExpressStatisticsPageState extends State<ExpressStatisticsPage> {
  int _tab = 0;
  int _year = AppClock.now().year;
  String? _habitId;

  ({List<Habit> habits, String? id, int year, bool weigh})? _statsKey;
  HabitStats _stats = HabitStats.empty;

  int get _lastMonth =>
      _year >= AppClock.now().year ? AppClock.now().month - 1 : 11;

  HabitStats _statsFor(List<Habit> scoped, List<Habit> all) {
    if (!TickerMode.valuesOf(context).enabled) return _stats;
    final key = (
      habits: all,
      id: _habitId,
      year: _year,
      weigh: Habit.weighDifficulty,
    );
    if (_statsKey != key) {
      _statsKey = key;
      if (HabitStats.isLight(scoped)) {
        _stats = HabitStats.compute(scoped, _year);
      } else {
        HabitStats.inBackground(scoped, _year).then((stats) {
          if (mounted && _statsKey == key) setState(() => _stats = stats);
        });
      }
    }
    return _stats;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text(
          context.l10n.statistics,
          style: ExpressType.display.at(
            24,
            spacing: -0.2,
            color: context.colors.onSurface,
          ),
        ),
      ),
      body: Consumer<HabitsController>(
        builder: (context, controller, _) {
          final all = controller.habits;
          if (all.isEmpty) {
            return AppEmptyState(
              icon: LucideIcons.chartColumn,
              title: context.l10n.no_data_yet,
              message: context.l10n.stats_empty,
            );
          }

          if (_habitId != null && controller.byId(_habitId!) == null) {
            _habitId = null;
          }
          final scoped = _habitId == null
              ? HabitStats.counted(all)
              : [controller.byId(_habitId!)!];
          final accent = _habitId == null
              ? context.colors.primary
              : scoped.first.color.shownIn(context);
          final stats = _statsFor(scoped, all);

          final wide = isWideLayout(context);

          return Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 1080 : 760),
              child: ListView(
                padding: context.pagePadding(16, 4, 16, 128),
                children: [
                  _Header(
                    wide: wide,
                    child: ExpressTabs(
                      labels: [context.l10n.overview, context.l10n.activity],
                      index: _tab,
                      onChanged: (i) => setState(() => _tab = i),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const RoomEntry(),
                  _HabitScope(
                    habits: all,
                    selected: _habitId,
                    onSelected: (id) => setState(() => _habitId = id),
                  ),
                  const SizedBox(height: 14),
                  _Header(
                    wide: wide,
                    child: ExpressYearNav(
                      year: _year,
                      canGoForward: _year < AppClock.now().year,
                      onChanged: (delta) => setState(() => _year += delta),
                    ),
                  ),
                  const SizedBox(height: 20),
                  AnimatedSwitcher(
                    duration: Express.quick,
                    switchInCurve: Express.emphasized,
                    switchOutCurve: Express.emphasized,
                    layoutBuilder: (current, previous) => Stack(
                      alignment: Alignment.topCenter,
                      children: [
                        for (final child in previous)
                          Positioned(left: 0, right: 0, child: child),
                        if (current != null) current,
                      ],
                    ),
                    transitionBuilder: (child, animation) {
                      final incoming = child.key == ValueKey(_tab);
                      final shift =
                          (_tab == 0 ? -1.0 : 1.0) * (incoming ? 1 : -1);
                      return FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position:
                              Tween(
                                begin: Offset(0.08 * shift, 0),
                                end: Offset.zero,
                              ).animate(
                                CurvedAnimation(
                                  parent: animation,
                                  curve: Express.emphasized,
                                ),
                              ),
                          child: child,
                        ),
                      );
                    },
                    child: Builder(
                      key: ValueKey(_tab),
                      builder: (context) {
                        final items = _tab == 0
                            ? _overview(context, stats, scoped, all, accent)
                            : _activity(context, stats, scoped, accent);
                        if (wide) {
                          return ExpressReveal(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: spanned(context, items),
                            ),
                          );
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < items.length; i++)
                              ExpressReveal(index: i ~/ 2, child: items[i]),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  List<Widget> _overview(
    BuildContext context,
    HabitStats stats,
    List<Habit> scoped,
    List<Habit> all,
    Color accent,
  ) {
    context.select<FocusController, int>((f) => f.revision);
    final focus = context.read<FocusController>();
    final settings = context.watch<SettingsController>();

    final ranked = [
      for (final habit in all)
        (
          name: habit.name,
          color: habit.color.shownIn(context),
          count: stats.perHabit[habit.id] ?? 0,
        ),
    ]..sort((a, b) => b.count.compareTo(a.count));
    final entries = ranked.where((e) => e.count > 0).toList();
    final sessions = _habitId == null
        ? focus.sessionCount
        : focus.sessions.where((s) => s.habitId == _habitId).length;

    return [
      _ConsistencyHero(stats: stats, accent: accent),
      const SizedBox(height: 24),
      const SpanEnd(),
      SectionLabel(context.l10n.times_completed),
      ExpressGroup(
        children: [
          for (final row in periodRows(context, stats, _year))
            ExpressStatRow(
              icon: LucideIcons.circleCheckBig,
              label: row.label,
              value: '${row.value}',
              tint: accent,
              shape: ExpressShape.cookie,
            ),
        ],
      ),
      const SizedBox(height: 24),
      SectionLabel(context.l10n.streaks),
      ExpressGroup(
        children: [
          ExpressStatRow(
            icon: LucideIcons.flame,
            label: context.l10n.current_streak,
            value: '${stats.currentStreak}',
            tint: context.tokens.warning,
          ),
          ExpressStatRow(
            icon: LucideIcons.trophy,
            label: context.l10n.best_streak,
            value: '${stats.bestStreak}',
            tint: context.tokens.success,
            shape: ExpressShape.gem,
          ),
          ExpressStatRow(
            icon: LucideIcons.sparkles,
            label: context.l10n.perfect_streak,
            value: '${stats.perfectStreak}',
            tint: context.tokens.info,
            shape: ExpressShape.clover,
          ),
        ],
      ),
      const SizedBox(height: 24),
      SectionLabel(context.l10n.completions),
      ExpressGroup(
        children: [
          ExpressStatRow(
            icon: LucideIcons.hash,
            label: context.l10n.completions,
            value: '${stats.total}',
            tint: accent,
            shape: ExpressShape.sunny,
          ),
          ExpressStatRow(
            icon: LucideIcons.repeat2,
            label: context.l10n.per_week,
            value: stats.perWeek.toStringAsFixed(1),
            tint: accent,
            shape: ExpressShape.pebble,
          ),
          ExpressStatRow(
            icon: LucideIcons.calendarCheck,
            label: context.l10n.perfect_days,
            value: '${stats.perfectDays}',
            tint: context.tokens.success,
            shape: ExpressShape.flower,
          ),
          ExpressStatRow(
            icon: LucideIcons.calendarDays,
            label: context.l10n.active_days,
            value: '${stats.activeDays}',
            tint: accent,
            shape: ExpressShape.gem,
          ),
          ExpressStatRow(
            icon: LucideIcons.percent,
            label: context.l10n.completion_rate,
            value: '${stats.monthRate}%',
            tint: context.tokens.info,
            shape: ExpressShape.clover,
          ),
          ExpressStatRow(
            icon: LucideIcons.calendarRange,
            label: context.l10n.best_month,
            value: stats.total == 0 ? '—' : _months(context)[stats.bestMonth],
            tint: context.tokens.warning,
            shape: ExpressShape.burst,
          ),
        ],
      ),
      if (scoped.length == 1 && showsMoney(scoped.first)) ...[
        const SizedBox(height: 24),
        SavedMoneyStats(habit: scoped.first),
      ],
      if (scoped.length == 1 &&
          scoped.first.kind == HabitKind.quantitative) ...[
        const SizedBox(height: 24),
        QuantStatsRow(habit: scoped.first),
      ],
      if (settings.focusEnabled && focus.sessionCount > 0) ...[
        const SizedBox(height: 24),
        SectionLabel(context.l10n.focus),
        ExpressGroup(
          children: [
            ExpressStatRow(
              icon: LucideIcons.timer,
              label: context.l10n.focus_total,
              value: formatHoursShort(
                _habitId == null
                    ? focus.totalSeconds
                    : focus.secondsForHabit(_habitId!),
              ),
              tint: accent,
              onTap: () => AppNavigator.push(FocusStatsPage(habitId: _habitId)),
            ),
            ExpressStatRow(
              icon: LucideIcons.circlePlay,
              label: context.l10n.focus_sessions,
              value: '$sessions',
              tint: context.tokens.info,
              shape: ExpressShape.burst,
              onTap: () => AppNavigator.push(FocusStatsPage(habitId: _habitId)),
            ),
          ],
        ),
      ],
      if (entries.length > 1) ...[
        const SameColumn(),
        const SizedBox(height: 24),
        SectionLabel(context.l10n.ranking),
        ExpressCard(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
          child: ExpressRanking(entries: entries),
        ),
      ],
    ];
  }

  List<Widget> _activity(
    BuildContext context,
    HabitStats stats,
    List<Habit> scoped,
    Color accent,
  ) {
    return [
      ExpressStatPanel(
        title: context.l10n.activity,
        icon: LucideIcons.grid2x2,
        tint: accent,
        shape: ExpressShape.gem,
        child: YearHeatmap(
          year: _year,
          dailyCounts: stats.dailyCounts,
          maxCount: scoped.length,
          color: accent,
          habit: _habitId == null ? null : scoped.first,
          express: true,
        ),
      ),
      const SpanEnd(),
      const SizedBox(height: 12),
      ExpressStatPanel(
        title: context.l10n.completions_per_month,
        icon: LucideIcons.chartSpline,
        tint: accent,
        shape: ExpressShape.sunny,
        child: stats.total > 0
            ? ExpressLineChart(
                key: ValueKey('express-monthly-$_year-$_habitId'),
                values: [
                  for (var i = 0; i <= _lastMonth; i++)
                    stats.monthly[i].toDouble(),
                ],
                color: accent,
                label: (index) => _months(context)[index],
                height: 200,
              )
            : _Placeholder(text: context.l10n.not_enough_data),
      ),
      const SizedBox(height: 12),
      ExpressStatPanel(
        title: context.l10n.when_best,
        icon: LucideIcons.calendarDays,
        tint: accent,
        shape: ExpressShape.clover,
        child: WeekdayBars(values: stats.weekday, color: accent, height: 170),
      ),
      const SizedBox(height: 12),
      ExpressStatPanel(
        title: context.l10n.streak_evolution,
        icon: LucideIcons.trendingUp,
        tint: accent,
        shape: ExpressShape.pebble,
        child: TrendChart(
          key: const ValueKey('express-streak'),
          values: stats.streakSeries,
          color: accent,
          startDate: AppClock.today().addDays(1 - HabitStats.window),
        ),
      ),
      const SizedBox(height: 12),
      ExpressStatPanel(
        title: context.l10n.completion_time,
        icon: LucideIcons.clock,
        tint: accent,
        shape: ExpressShape.cookie,
        child: stats.hourSamples >= 5
            ? HourArea(values: stats.hours, color: accent)
            : _Placeholder(text: context.l10n.not_enough_data),
      ),
    ];
  }
}

List<String> _months(BuildContext context) =>
    MonthLabels.short(Localizations.localeOf(context).toString());

class _Header extends StatelessWidget {
  const _Header({required this.wide, required this.child});

  final bool wide;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!wide) return child;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: child,
      ),
    );
  }
}

class _HabitScope extends StatelessWidget {
  const _HabitScope({
    required this.habits,
    required this.selected,
    required this.onSelected,
  });

  final List<Habit> habits;
  final String? selected;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    return ExpressChipBar(
      children: [
        ExpressChip(
          label: context.l10n.all,
          icon: LucideIcons.layers,
          active: selected == null,
          onTap: () => onSelected(null),
        ),
        for (final habit in habits)
          ExpressChip(
            label: habit.name,
            glyph: habit.icon,
            photo: habit.iconPhoto,
            active: selected == habit.id,
            tint: habit.color.shownIn(context),
            onTap: () => onSelected(habit.id),
          ),
      ],
    );
  }
}

class _ConsistencyHero extends StatelessWidget {
  const _ConsistencyHero({required this.stats, required this.accent});

  final HabitStats stats;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final period = consistencyPeriodOf(context);
    final value = stats.consistencyOver(period);
    final percent = value.now;
    final change = consistencyChange(context, value);
    return ExpressCard(
      onTap: () => pickConsistencyPeriod(context),
      radius: 30,
      padding: const EdgeInsets.symmetric(vertical: 22),
      child: Column(
        children: [
          ExpressWaveRing(
            value: percent / 100,
            color: accent,
            track: context.colors.surfaceContainerHighest,
            size: 168,
            stroke: 18,
            waves: 10,
            amplitude: 2.8,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$percent%',
                  style: ExpressType.display.at(
                    38,
                    height: 1,
                    spacing: -1,
                    color: context.colors.onSurface,
                    tabular: true,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  context.l10n.completion_rate_short,
                  style: ExpressType.body.at(
                    12.5,
                    weight: 700,
                    color: context.tokens.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                consistencyCaption(context, period),
                style: ExpressType.body.at(
                  13,
                  weight: 700,
                  color: context.tokens.muted,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                LucideIcons.chevronDown,
                size: 15,
                color: context.tokens.muted,
              ),
            ],
          ),
          if (change != null) ...[
            const SizedBox(height: 4),
            Text(
              change,
              style: ExpressType.body.at(12.5, weight: 600, color: accent),
            ),
          ],
        ],
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 110),
      child: AppEmptyState(
        icon: LucideIcons.sparkles,
        title: text,
        compact: true,
      ),
    );
  }
}
