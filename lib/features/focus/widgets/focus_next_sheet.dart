import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/extensions/color_extensions.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:streak/core/widgets/entrance.dart';
import 'package:streak/core/widgets/sheet_type.dart';
import 'package:streak/features/focus/pages/focus_page.dart';
import 'package:streak/features/focus/state/focus_controller.dart';
import 'package:streak/features/focus/widgets/focus_habit_card.dart';
import 'package:streak/features/focus/widgets/focus_pill.dart';
import 'package:streak/features/focus/widgets/focus_setup_parts.dart';
import 'package:streak/features/habits/data/day_plan.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/state/habits_controller.dart';
import 'package:streak/features/settings/state/settings_controller.dart';

List<Habit> focusNextHabits(List<Habit> habits, {String except = ''}) {
  final today = AppClock.today();
  return [
    for (final habit in habits)
      if (habit.id != except &&
          !habit.tracking &&
          (habit.isTimeAmount || habit.needsFocusSession) &&
          DayPlan.isDueOn(habit, today) &&
          !habit.isCompletedOn(today) &&
          !habit.isCoveredOn(today))
        habit,
  ];
}

bool _offering = false;

Future<bool> offerNextFocus(Habit done, DateTime day) async {
  final host = AppNavigator.key.currentContext;
  if (host == null || _offering || !day.isSameDay(AppClock.today())) return false;
  if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return false;
  if (!host.read<SettingsController>().focusEnabled) return false;
  final next = focusNextHabits(
    host.read<HabitsController>().habits,
    except: done.id,
  );
  if (next.isEmpty) return false;
  _offering = true;
  _present(done, next);
  return true;
}

Future<void> _present(Habit done, List<Habit> next) async {
  try {
    await Future<void>.delayed(const Duration(milliseconds: 420));
    final host = AppNavigator.key.currentContext;
    if (host == null || !host.mounted) return;
    HapticFeedback.mediumImpact();
    final picked = await showModalBottomSheet<Habit>(
      context: host,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => FocusNextSheet(done: done, next: next),
    );
    if (picked == null || !host.mounted) return;
    startNextFocus(host, picked);
  } finally {
    _offering = false;
  }
}

void startNextFocus(BuildContext context, Habit habit) {
  final focus = context.read<FocusController>();
  if (!focus.isActive || !focus.isBreak) {
    pushFocus(
      context,
      FocusPage(
        startHabitId: habit.id,
        startMinutes: habit.focusMinutes,
        breakMinutes: habit.focusBreakMinutes,
      ),
    );
    return;
  }
  focus
    ..skipBreak()
    ..start(
      habitId: habit.id,
      targetMinutes: habit.focusMinutes,
      breakMinutes: habit.focusBreakMinutes,
    );
  if (!AppNavigator.isShowing(FocusPage.routeName)) {
    pushFocus(context, const FocusPage());
  }
}

class FocusNextSheet extends StatelessWidget {
  const FocusNextSheet({super.key, required this.done, required this.next});

  final Habit done;
  final List<Habit> next;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 4),
            Center(child: _DoneBadge(habit: done)),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(
                children: [
                  Text(
                    context.l10n.focus_goal_reached(done.name),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: sheetTitleStyle(context),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    context.l10n.focus_next_sub,
                    textAlign: TextAlign.center,
                    style: sheetBodyStyle(context, size: 14),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: next.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, i) => Entrance(
                  index: i,
                  delay: const Duration(milliseconds: 220),
                  child: _NextTile(
                    habit: next[i],
                    onTap: () => Navigator.of(context).pop(next[i]),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  context.l10n.focus_next_later,
                  style: sheetActionStyle(context, color: context.tokens.muted),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DoneBadge extends StatelessWidget {
  const _DoneBadge({required this.habit});

  final Habit habit;

  @override
  Widget build(BuildContext context) {
    final color = habit.color.shownIn(context);
    final still = MediaQuery.disableAnimationsOf(context);
    return ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: still ? 1 : 0, end: 1),
        duration: const Duration(milliseconds: 900),
        builder: (context, t, _) {
          final ring = Curves.easeInOutCubic.transform((t / 0.7).clamp(0.0, 1.0));
          final tick = Curves.easeOutBack.transform(((t - 0.6) / 0.4).clamp(0.0, 1.0));
          return SizedBox.square(
            dimension: 76,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.square(
                  dimension: 72,
                  child: CircularProgressIndicator(
                    value: ring,
                    strokeWidth: 4,
                    strokeCap: StrokeCap.round,
                    color: color,
                    backgroundColor: color.withValues(alpha: 0.16),
                  ),
                ),
                FocusHabitBadge(habit: habit, size: 46),
                PositionedDirectional(
                  end: 0,
                  bottom: 0,
                  child: Transform.scale(
                    scale: tick,
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: color,
                        border: Border.all(
                          color: Theme.of(context).bottomSheetTheme.modalBackgroundColor ??
                              Theme.of(context).bottomSheetTheme.backgroundColor ??
                              context.colors.surfaceContainerLow,
                          width: 3,
                        ),
                      ),
                      child: Icon(LucideIcons.check, size: 13, color: color.ink),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _NextTile extends StatelessWidget {
  const _NextTile({required this.habit, required this.onTap});

  final Habit habit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = habit.color.shownIn(context);
    final radius = BorderRadius.circular(switch (sheetStyle(context)) {
      1 => 14,
      2 => 26,
      _ => 20,
    });
    final meta = FocusHabitMeta(habit: habit);
    return Semantics(
      button: true,
      child: Material(
        color: color.withValues(alpha: 0.1),
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
            child: Row(
              children: [
                FocusHabitBadge(habit: habit, size: 44),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        habit.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: sheetHeadingStyle(context, size: 16),
                      ),
                      const SizedBox(height: 4),
                      if (meta.shows)
                        meta
                      else
                        Text(
                          FocusTimer(
                            habit.focusMinutes,
                            habit.focusBreakMinutes,
                          ).text(context),
                          style: sheetBodyStyle(context, size: 13),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: color),
                  child: Icon(LucideIcons.play, size: 17, color: color.ink),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
