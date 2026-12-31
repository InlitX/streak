import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:streak/core/shortcuts/app_shortcuts.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_theme.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/express/express_motion.dart';
import 'package:streak/core/express/express_switch.dart';
import 'package:streak/core/express/express_surface.dart';
import 'package:streak/core/extensions/color_extensions.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/widgets/sheet_type.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:streak/core/utils/app_snackbar.dart';
import 'package:streak/core/widgets/app_confirm_dialog.dart';
import 'package:streak/core/utils/cover_storage.dart';
import 'package:streak/core/utils/app_dirs.dart';
import 'package:streak/core/utils/responsive.dart';
import 'package:streak/core/widgets/delete_sheet.dart';
import 'package:streak/features/focus/data/focus_session.dart';
import 'package:streak/features/focus/state/focus_audio.dart';
import 'package:streak/features/focus/state/focus_actions.dart';
import 'package:streak/features/focus/state/focus_controller.dart';
import 'package:streak/core/widgets/celebration_overlay.dart';
import 'package:streak/features/focus/widgets/focus_backgrounds.dart';
import 'package:streak/features/focus/widgets/focus_end_dialog.dart';
import 'package:streak/features/focus/widgets/focus_habit_card.dart';
import 'package:streak/features/focus/widgets/focus_insights.dart';
import 'package:streak/features/focus/widgets/focus_next_sheet.dart';
import 'package:streak/features/focus/widgets/focus_retime_sheet.dart';
import 'package:streak/features/focus/widgets/focus_task_lists.dart';
import 'package:streak/features/focus/widgets/focus_video_scene.dart';
import 'package:streak/features/focus/widgets/music_sheet.dart';
import 'package:streak/features/focus/widgets/timer_clocks.dart';
import 'package:streak/core/widgets/morph_menu.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/state/habits_controller.dart';
import 'package:streak/features/todos/state/todos_controller.dart';
import 'package:streak/features/settings/settings_actions.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:streak/services/desktop_window.dart';
import 'package:streak/services/notification_service.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

class FocusPage extends StatefulWidget implements FullWidthPage {
  const FocusPage({
    super.key,
    this.startHabitId,
    this.startMinutes,
    this.breakMinutes,
    this.startLabel = '',
    this.startTodoId = '',
  });

  final String? startHabitId;
  final int? startMinutes;
  final int? breakMinutes;
  final String startLabel;
  final String startTodoId;

  static const routeName = 'focus';

  @override
  State<FocusPage> createState() => _FocusPageState();
}

class _FocusPageState extends State<FocusPage> with ShortcutHost {
  @override
  Map<AppShortcut, VoidCallback> get shortcuts => {AppShortcut.toggle: _toggleRunning};

  bool _leaving = false;
  final _confetti = ValueNotifier(0);
  late final FocusController _focus = context.read<FocusController>();

  Timer? _lead;
  int _leadValue = 0;
  bool _immersive = false;
  bool _turned = false;
  bool _big = false;
  bool _tip = false;
  Timer? _tipTimer;
  DateTime _tapsFrom = DateTime(0);

  @override
  void initState() {
    super.initState();
    _focus.completedTick.addListener(_celebrate);
    if (context.read<SettingsController>().focusKeepAwake) {
      WakelockPlus.enable();
    }
    if (!isMobile &&
        context.read<SettingsController>().focusFullscreen) {
      _immersive = true;
      DesktopWindow.setFullscreen(true);
    }
    if (context.read<SettingsController>().focusSimple) {
      _big = true;
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
    if (widget.startMinutes != null) {
      _leadValue = 3;
      _begin();
    }
  }

  Future<void> _begin() async {
    await NotificationService().requestNotifications();
    if (!mounted) return;
    _tapsFrom = DateTime.now().add(const Duration(milliseconds: 800));
    _runLead(() {
      _focus.start(
        habitId: widget.startHabitId ?? '',
        targetMinutes: widget.startMinutes!,
        breakMinutes: widget.breakMinutes ?? 0,
        label: widget.startLabel,
        todoId: widget.startTodoId,
      );
      unawaited(_startSavedTrack());
    });
  }

  Future<void> _startSavedTrack() async {
    if (FocusAudio.playing.value) return;
    final settings = context.read<SettingsController>();
    final saved = settings.focusTrack;
    if (saved.isEmpty) return;

    final tracks = focusTracksOf(context, settings);
    final index = tracks.indexWhere((track) => track.id == saved);
    if (index == -1) return;
    try {
      await FocusAudio.playQueue(
        tracks,
        shuffle: settings.focusShuffle,
        repeatOne: settings.focusRepeatOne,
        from: tracks[index],
      );
    } catch (e) {
      debugPrint('Could not start the saved track: $e');
    }
  }

  void _runLead(VoidCallback then) {
    _lead?.cancel();
    if (!context.read<SettingsController>().focusLeadIn) {
      setState(() => _leadValue = 0);
      then();
      return;
    }
    setState(() => _leadValue = 3);
    _lead = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() => _leadValue--);
      if (_leadValue > 0) return;
      timer.cancel();
      then();
    });
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    if (_turned) SystemChrome.setPreferredOrientations(const []);
    if (_immersive) DesktopWindow.setFullscreen(false);
    WakelockPlus.disable();
    _lead?.cancel();
    _tipTimer?.cancel();
    _confetti.dispose();
    _focus.completedTick.removeListener(_celebrate);
    super.dispose();
  }

  Future<void> _restart() async {
    if (_focus.elapsedSeconds > 0) {
      final confirmed = await showAppConfirmDialog(
        context,
        title: context.l10n.focus_restart_title,
        message: context.l10n.focus_restart_body,
        confirmLabel: context.l10n.focus_restart,
        icon: LucideIcons.rotateCcw,
      );
      if (confirmed != true || !mounted) return;
    }
    _runLead(() {
      _focus.reset();
      if (!_focus.isRunning) _focus.resume();
    });
  }

  void _toggleRunning() {
    if (!_focus.isActive || _leadValue > 0) return;
    if (DateTime.now().isBefore(_tapsFrom)) return;
    if (_focus.isFinished) {
      _confirmStop();
      return;
    }
    if (_focus.isAwaiting || _focus.switchIn > 0) {
      _focus.continueNow();
      return;
    }
    HapticFeedback.selectionClick();
    _focus.isRunning ? _focus.pause() : _focus.resume();
  }

  void _toggleBig() {
    _tipTimer?.cancel();
    setState(() {
      _big = !_big;
      _tip = false;
    });
    context.read<SettingsController>().setFocusSimple(_big);
    SystemChrome.setEnabledSystemUIMode(
      _big || _immersive ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
  }

  void _openSimple() {
    _toggleBig();
    setState(() => _tip = true);
    _tipTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _tip = false);
    });
  }

  double _clockSize(BoxConstraints box, bool landscape) {
    if (_big) return landscape ? box.maxHeight : box.maxWidth * 0.94;
    if (landscape) return (box.maxHeight * 0.62).clamp(140.0, 300.0);
    return (box.maxWidth * 0.66).clamp(160.0, 320.0);
  }

  void _rotate() {
    _turned = true;
    final upright = MediaQuery.orientationOf(context) == Orientation.portrait;
    SystemChrome.setPreferredOrientations(
      upright
          ? const [
              DeviceOrientation.landscapeLeft,
              DeviceOrientation.landscapeRight,
            ]
          : const [DeviceOrientation.portraitUp],
    );
  }

  void _toggleImmersive() {
    setState(() => _immersive = !_immersive);
    DesktopWindow.setFullscreen(_immersive);
    context.read<SettingsController>().setFocusFullscreen(_immersive);
    SystemChrome.setEnabledSystemUIMode(
      _immersive || _big ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
  }

  void _celebrate() {
    if (!mounted) return;
    _confetti.value++;
  }

  Future<void> _confirmStop() async {
    final focus = context.read<FocusController>();
    if (focus.isPomodoro && focus.isBreak) {
      setState(() => _leaving = true);
      await focus.stop(completed: true);
      if (mounted) AppNavigator.close(context);
      return;
    }
    final habits = context.read<HabitsController>();
    final settings = context.read<SettingsController>();
    final habit = focus.habitId.isEmpty ? null : habits.byId(focus.habitId);
    final reached = focus.reachedTarget || focus.isFlow;
    final checked =
        habit?.completions[AppClock.now().dayKey]?.steps ?? const <String>{};
    final pending = habit == null || habit.kind != HabitKind.positive
        ? focus.pendingTasks
        : habit.substeps.where((step) => !checked.contains(step.id)).length;
    final draft = focus.draft;

    final lines = <String>[
      if (focus.isFlow)
        context.l10n.focus_end_flow(formatHoursShort(focus.elapsedSeconds))
      else if (reached)
        habit == null || pending > 0
            ? context.l10n.focus_end_reached_free
            : context.l10n.focus_end_reached
      else
        context.l10n.focus_end_short(formatHoursShort(focus.remainingSeconds)),
      if (reached && draft.measured)
        '${focusSessionLine(context, draft)}  ·  '
            '${context.l10n.focus_pause_count(draft.pauses)}',
      if (pending > 0) context.l10n.focus_end_tasks(pending),
      if (!reached && focus.isPomodoro && !focus.isBreak && settings.focusWholeRounds)
        context.l10n.focus_end_drop,
    ];

    final before = habit?.isCompletedOn(AppClock.now()) ?? true;
    final result = await showDialog<String>(
      context: context,
      builder: (dialog) => FocusEndDialog(
        reached: reached,
        addsTime: habit?.isTimeAmount ?? false,
        lines: lines,
        accent: habit?.color.shownIn(dialog) ?? Theme.of(dialog).colorScheme.primary,
      ),
    );
    if (result == null || !mounted) return;

    setState(() => _leaving = true);
    final habitId = focus.habitId;
    final todoId = focus.todoId;
    final completed = reached || result == 'done';
    final session = await focus.stop(completed: completed);
    if (!mounted) return;
    await creditFocusTodo(context.read<TodosController>(), todoId, session);
    if (!mounted) return;

    final target = habitId.isEmpty ? null : habits.byId(habitId);
    final today = session?.countedOn ?? AppClock.now();
    if (target != null && target.isTimeAmount) {
      if (session != null) await countFocusTime(habits, focus, session);
    } else if (completed &&
        target != null &&
        target.kind == HabitKind.positive &&
        (!target.hasSubsteps || result == 'done') &&
        !target.isCompletedOn(today)) {
      await habits.toggle(target.id, today, fromFocus: true);
    }
    if (!mounted) return;

    final reachedNow = !before && (habits.byId(habitId)?.isCompletedOn(today) ?? false);
    final offered = target != null && reachedNow && await offerNextFocus(target, today);
    if (!mounted) return;

    final todos = context.read<TodosController>();
    if (result == 'done' && !(todos.byId(todoId)?.done ?? true)) {
      await todos.toggle(todoId, fromFocus: true);
      if (!mounted) return;
    }
    final todo = todos.byId(todoId);
    if (session != null && completed && todo != null && !todo.done) {
      AppSnackbar.action(
        context,
        '${context.l10n.focus_saved(formatHoursShort(session.seconds))} · ${todo.title}',
        label: context.l10n.todo_mark_done,
        duration: const Duration(seconds: 8),
        onPressed: () => todos.toggle(todoId),
      );
    } else if (session != null && !offered) {
      AppSnackbar.success(
        context,
        context.l10n.focus_saved(formatHoursShort(session.seconds)),
      );
    }
    AppNavigator.close(context);
  }

  Future<void> _switchHabit(HabitsController habits) async {
    final id = await showFocusHabitPicker(
      context,
      habits: focusOrder(habits.habits),
      selectedId: _focus.habitId,
    );
    if (id == null || !mounted) return;
    _focus.switchHabit(id);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final focus = _focus;
    final habits = context.watch<HabitsController>();
    final leading = _leadValue > 0;
    final starting = leading && !focus.isActive;
    final habitId = starting ? (widget.startHabitId ?? '') : focus.habitId;
    final habit = habitId.isEmpty ? null : habits.byId(habitId);
    final tag = starting ? widget.startLabel : focus.label;
    final title = tag.isEmpty
        ? (habit?.name ?? context.l10n.focus)
        : habit == null
        ? tag
        : '${habit.name} · $tag';
    final leadMinutes =
        starting ? (widget.startMinutes ?? focus.targetMinutes) : focus.targetMinutes;
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    final active = context.select<FocusController, bool>((f) => f.isActive);

    if (!active && !_leaving && _leadValue == 0) {
      _leaving = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final route = ModalRoute.of(this.context);
        if (route == null || !route.isActive) return;
        Navigator.of(this.context).popUntil((other) => other == route);
        AppNavigator.pop();
      });
    }

    final style = ClockStyle
        .values[settings.focusClockStyle.clamp(0, ClockStyle.values.length - 1)];
    final onBreak = context.select<FocusController, bool>((f) => f.isBreak);
    final longBreak = context.select<FocusController, bool>((f) => f.isLongBreak);
    final switchIn = context.select<FocusController, int>((f) => f.switchIn);
    final label = switchIn > 0
        ? (onBreak ? context.l10n.focus_back_in : context.l10n.focus_break_in)(
            '$switchIn',
          )
        : onBreak
        ? (longBreak ? context.l10n.focus_long_break : context.l10n.focus_break)
        : title;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.systemBars(Brightness.dark),
      child: Scaffold(
        backgroundColor: Colors.black,
        resizeToAvoidBottomInset: false,
        body: Stack(
          children: [
        FocusBackground(
          scene: settings.focusScene,
          imagePath: settings.focusImage,
          child: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onDoubleTap: _toggleBig,
                ),
              ),
              SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final landscape = constraints.maxWidth > constraints.maxHeight;
                final typing = inset > 0;

                final listHeight = typing
                    ? (constraints.maxHeight * 0.32).clamp(110.0, 240.0)
                    : isMobile
                    ? 156.0
                    : 232.0;
                final tasks = habit == null || habit.kind != HabitKind.positive
                    ? FocusFreeTaskList(focus: focus, maxHeight: listHeight)
                    : FocusTaskList(habit: habit, maxHeight: listHeight);

                final header = AnimatedBuilder(
                  animation: focus,
                  builder: (context, _) => _TopBar(
                    immersive: _immersive,
                    onImmersive: _toggleImmersive,
                    onRotate: _rotate,
                    onBig: _openSimple,
                    onTarget: leading || !focus.isActive || focus.isBreak
                        ? null
                        : () => showFocusRetimeSheet(context),
                    onHabit: leading || !focus.isActive || !focus.isBreak
                        ? null
                        : () => _switchHabit(habits),
                    title: title,
                    target: (leading ? leadMinutes : focus.targetMinutes) <= 0
                        ? context.l10n.focus_flowtime
                        : focus.isPomodoro && !leading
                            ? '${context.l10n.minutes_short('${focus.targetMinutes}')}  ·  ${context.l10n.focus_round(focus.round)}'
                            : context.l10n.minutes_short(
                                '${leading ? leadMinutes : focus.targetMinutes}',
                              ),
                  ),
                );

                final dial = AnimatedBuilder(
                  animation: focus,
                  builder: (context, _) {
                    final paused = !leading && focus.isActive && !focus.isRunning;
                    final accent = habit?.color.shownIn(context) ?? context.colors.primary;
                    return AnimatedOpacity(
                      opacity: paused ? (style == ClockStyle.ring ? 0.7 : 0.55) : 1,
                      duration: const Duration(milliseconds: 300),
                      child: TweenAnimationBuilder<Color?>(
                        tween: ColorTween(
                          end: paused ? const Color(0xFF8A8A92) : accent,
                        ),
                        duration: const Duration(milliseconds: 300),
                        builder: (context, color, _) => FocusClock(
                          style: style,
                          row: landscape,
                          seconds: leading
                              ? (leadMinutes <= 0 ? 0 : leadMinutes * 60)
                              : focus.displaySeconds,
                          progress: leading ? 0 : focus.progress,
                          color: color ?? accent,
                          label: paused ? context.l10n.focus_paused : label,
                          size: _clockSize(constraints, landscape),
                          paused: paused,
                          resting: onBreak && switchIn == 0 && !leading,
                        ),
                      ),
                    );
                  },
                );

                final clock = GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _toggleRunning,
                  onDoubleTap: _toggleBig,
                  child: dial,
                );

                final controls = AnimatedBuilder(
                  animation: focus,
                  builder: (context, _) => _Controls(
                    running: focus.isRunning,
                    onReset: _restart,
                    awaiting: focus.isAwaiting || focus.switchIn > 0,
                    finished: focus.isFinished,
                    onSkip: focus.isBreak && !focus.isAwaiting && focus.switchIn == 0 ? focus.skipBreak : null,
                    onAddMinute: focus.isFlow ? null : focus.addMinute,
                    onToggle: _toggleRunning,
                    onStop: _confirmStop,
                  ),
                );

                if (_big) {
                  final face = Column(
                    children: [
                      SizedBox(
                        width: double.infinity,
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 400),
                          child: _tip
                              ? const _ZenTip()
                              : AnimatedBuilder(
                                  animation: focus,
                                  builder: (context, _) => _ZenLabel(
                                    text: title,
                                    color: habit?.color.shownIn(context) ?? context.colors.primary,
                                    onTap: leading || !focus.isActive || !focus.isBreak
                                        ? null
                                        : () => _switchHabit(habits),
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: FractionallySizedBox(
                          widthFactor: 0.92,
                          heightFactor: 0.92,
                          child: FittedBox(fit: BoxFit.contain, child: clock),
                        ),
                      ),
                    ],
                  );
                  final rail = AnimatedBuilder(
                    animation: focus,
                    builder: (context, _) => _ZenControls(
                      vertical: landscape,
                      running: focus.isRunning,
                      awaiting: focus.isAwaiting || focus.switchIn > 0,
                      finished: focus.isFinished,
                      onToggle: _toggleRunning,
                      onSkip: focus.isBreak && !focus.isAwaiting && focus.switchIn == 0 ? focus.skipBreak : null,
                      onAddMinute: focus.isFlow ? null : focus.addMinute,
                      onStop: _confirmStop,
                    ),
                  );
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                    child: landscape
                        ? Row(
                            children: [
                              Expanded(child: face),
                              const SizedBox(width: 16),
                              rail,
                            ],
                          )
                        : Column(
                            children: [
                              Expanded(child: face),
                              const SizedBox(height: 20),
                              rail,
                            ],
                          ),
                  );
                }

                if (landscape) {
                  return Column(
                    children: [
                      header,
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(20, 8, 12, 18),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Flexible(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: clock,
                                      ),
                                    ),
                                    if (!typing) ...[
                                      const SizedBox(height: 24),
                                      controls,
                                    ],
                                  ],
                                ),
                              ),
                            ),
                            Expanded(
                              key: const ValueKey('focus-tasks'),
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.fromLTRB(8, 8, 20, 20),
                                child: Align(
                                  alignment: Alignment.topCenter,
                                  child: ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(maxWidth: 420),
                                    child: tasks,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: inset),
                    ],
                  );
                }

                return Column(
                  children: [
                    header,
                    Expanded(
                      child: Center(
                        child: FittedBox(fit: BoxFit.scaleDown, child: clock),
                      ),
                    ),
                    if (!typing) ...[
                      KeyedSubtree(
                        key: const ValueKey('focus-controls'),
                        child: controls,
                      ),
                      const SizedBox(height: 22),
                    ],
                    Padding(
                      key: const ValueKey('focus-tasks'),
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                      child: tasks,
                    ),
                    SizedBox(height: inset),
                  ],
                );
              },
            ),
          ),
            ],
          ),
        ),
            Positioned.fill(
              child: RepaintBoundary(
                child: ValueListenableBuilder<int>(
                  valueListenable: _confetti,
                  builder: (context, trigger, _) =>
                      IgnorePointer(child: CelebrationOverlay(trigger: trigger)),
                ),
              ),
            ),
            if (_leadValue > 0 && settings.focusLeadIn)
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onDoubleTap: _toggleBig,
                  child: _LeadIn(value: _leadValue),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.title,
    required this.target,
    required this.immersive,
    required this.onImmersive,
    required this.onRotate,
    required this.onBig,
    this.onTarget,
    this.onHabit,
  });

  final String title;
  final String target;
  final bool immersive;
  final VoidCallback onImmersive;
  final VoidCallback onRotate;
  final VoidCallback onBig;
  final VoidCallback? onTarget;
  final VoidCallback? onHabit;

  Future<void> _pickStyle(BuildContext context) async {
    final labels = [
      context.l10n.focus_style_digital,
      context.l10n.focus_style_flip,
      context.l10n.focus_style_dots,
      context.l10n.focus_style_plain,
    ];
    await _sheet(
      context,
      title: context.l10n.focus_style,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Consumer<SettingsController>(
            builder: (_, s, __) => LiveSeconds(
              builder: (context, seconds) => Column(
                children: [
                  for (var row = 0; row < labels.length; row += 2) ...[
                    if (row > 0) const SizedBox(height: 14),
                    Row(
                      children: [
                        for (var i = row; i < row + 2 && i < labels.length; i++) ...[
                          if (i > row) const SizedBox(width: 12),
                          Expanded(
                            child: ClockPreview(
                              style: ClockStyle.values[i],
                              label: labels[i],
                              color: context.colors.primary,
                              selected: s.focusClockStyle == i,
                              seconds: seconds,
                              onTap: () => s.setFocusClockStyle(i),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Consumer<SettingsController>(
            builder: (_, s, __) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
              decoration: BoxDecoration(
                color: context.colors.surfaceContainerHighest
                    .withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(20),
              ),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(context.l10n.focus_countdown),
                onTap: () => s.setFocusLeadIn(!s.focusLeadIn),
                trailing: s.isExpressStyle
                    ? ExpressSwitch(
                        value: s.focusLeadIn,
                        onChanged: s.setFocusLeadIn,
                      )
                    : Switch(value: s.focusLeadIn, onChanged: s.setFocusLeadIn),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickScene(BuildContext context) async {
    final settings = context.read<SettingsController>();

    Future<void> pickImage() async {
      if (settings.focusImages.length >= 10) {
        AppSnackbar.warning(context, context.l10n.focus_images_limit);
        return;
      }
      final dest = await CoverStorage.store(
        folder: 'focus',
        extensions: [
          ...CoverStorage.imageExtensions,
          if (hasVideoScenes) ...focusVideoExtensions,
        ],
      );
      if (dest == null) return;
      await settings.addFocusImage(dest);
      await settings.setFocusImage(dest);
      await settings.setFocusScene(kCustomScene);
    }

    await _sheet(
      context,
      title: context.l10n.app_background,
      maxWidth: hasVideoScenes ? 1000 : phoneWidth,
      child: Consumer<SettingsController>(
        builder: (sheetContext, s, __) => LayoutBuilder(
          builder: (_, box) {
            final columns = ((box.maxWidth + 12) / 172).floor().clamp(3, 5);
            final tile = hasVideoScenes
                ? ((box.maxWidth - 12 * (columns - 1)) / columns).floorToDouble()
                : 124.0;
            final tiles = <Widget>[
            SizedBox(
              width: tile,
              child: FocusScenePreview(
                scene: 0,
                imagePath: '',
                selected: s.focusScene == 0 && s.focusImage.isEmpty,
                onTap: () {
                  s.setFocusScene(0);
                  s.setFocusImage('');
                },
              ),
            ),
            for (var i = 1; i < focusSceneCount; i++)
              if (!s.isSceneHidden(i) && !hasVideoScenes)
                SizedBox(
                  width: tile,
                  child: FocusScenePreview(
                    scene: i,
                    imagePath: '',
                    selected: s.focusScene == i && s.focusImage.isEmpty,
                    onTap: () {
                      s.setFocusScene(i);
                      s.setFocusImage('');
                    },
                    onLongPress: () async {
                            if (await showDeleteSheet(sheetContext)) {
                              await s.hideScene(i);
                            }
                          },
                  ),
                ),
            if (hasVideoScenes)
              for (var i = 0; i < focusVideoScenes.length; i++)
                if (!s.isSceneHidden(kFirstVideoScene + i))
                  SizedBox(
                    width: tile,
                    child: FocusScenePreview(
                      scene: kFirstVideoScene + i,
                      imagePath: '',
                      selected: s.focusScene == kFirstVideoScene + i &&
                          s.focusImage.isEmpty,
                      onTap: () {
                        s.setFocusScene(kFirstVideoScene + i);
                        s.setFocusImage('');
                      },
                      onLongPress: () async {
                        if (await showDeleteSheet(sheetContext)) {
                          await s.hideScene(kFirstVideoScene + i);
                        }
                      },
                    ),
                  ),
            for (final path in s.focusImages)
              SizedBox(
                width: tile,
                child: AspectRatio(
                  aspectRatio: 0.78,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: Semantics(
                          button: true,
                          label: sheetContext.l10n.app_background,
                          child: GestureDetector(
                            onTap: () {
                              s.setFocusImage(path);
                              s.setFocusScene(kCustomScene);
                            },
                            onLongPress: () async {
                              if (await showDeleteSheet(sheetContext)) {
                                await s.removeFocusImage(path);
                              }
                            },
                            child: AnimatedScale(
                              scale: s.focusImage == path ? 1 : 0.94,
                              duration: const Duration(milliseconds: 320),
                              curve: Curves.easeOutBack,
                              child: Container(
                              padding: EdgeInsets.all(
                                s.focusImage == path ? 2.5 : 0,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                border: s.focusImage == path
                                    ? Border.all(
                                        color: sheetContext.colors.primary,
                                        width: 2.5,
                                      )
                                    : null,
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(
                                  s.focusImage == path ? 12 : 14,
                                ),
                                child: isFocusVideo(path)
                                    ? const FocusVideoTile()
                                    : File(path).existsSync()
                                    ? Image.file(
                                        File(path),
                                        fit: BoxFit.cover,
                                        cacheWidth: 400,
                                      )
                                    : ColoredBox(
                                        color: sheetContext
                                            .colors.surfaceContainerHighest,
                                        child: const SizedBox.expand(),
                                      ),
                              ),
                            ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            SizedBox(
              width: tile,
              child: AspectRatio(
                aspectRatio: 0.78,
                child: Semantics(
                  button: true,
                  label: sheetContext.l10n.add_image,
                  child: GestureDetector(
                    onTap: pickImage,
                    child: Container(
                      margin: EdgeInsets.symmetric(
                        horizontal: tile * 0.03,
                        vertical: tile / 0.78 * 0.03,
                      ),
                      decoration: BoxDecoration(
                        color: sheetContext.colors.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        LucideIcons.imagePlus,
                        size: 20,
                        color: sheetContext.tokens.muted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            ];
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasVideoScenes)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Wrap(spacing: 12, runSpacing: 12, children: tiles),
                  )
                else
                SizedBox(
                  height: tile / 0.78 + 12,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    clipBehavior: Clip.none,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    itemCount: tiles.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 12),
                    itemBuilder: (_, index) => tiles[index],
                  ),
                ),
                if (s.hiddenScenes.isNotEmpty)
                  TextButton(
                    onPressed: s.restoreScenes,
                    child: Text(sheetContext.l10n.restore),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  static Future<void> _sheet(
    BuildContext context, {
    required String title,
    required Widget child,
    double maxWidth = phoneWidth,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxWidth: maxWidth,
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      builder: (sheet) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: sheetTitleStyle(sheet)),
              const SizedBox(height: 16),
              Flexible(child: SingleChildScrollView(child: child)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(LucideIcons.chevronLeft, color: Colors.white),
            onPressed: () => AppNavigator.pop(),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 1),
                Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          target,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Colors.white.withValues(alpha: 0.75),
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: MorphMenu(
              icon: LucideIcons.slidersHorizontal,
              tooltip: context.l10n.focus_options,
              style: MorphMenuStyle.glass(),
              items: [
                if (onTarget case final retime?)
                  (
                    icon: LucideIcons.timerReset,
                    label: context.l10n.focus_change_timer,
                    onTap: retime,
                  ),
                if (onHabit case final change?)
                  (
                    icon: LucideIcons.arrowLeftRight,
                    label: context.l10n.focus_change_habit,
                    onTap: change,
                  ),
                (
                  icon: LucideIcons.music,
                  label: context.l10n.focus_sound,
                  onTap: () => showMusicSheet(context),
                ),
                (
                  icon: LucideIcons.image,
                  label: context.l10n.app_background,
                  onTap: () => _pickScene(context),
                ),
                (
                  icon: LucideIcons.layoutPanelTop,
                  label: context.l10n.focus_style,
                  onTap: () => _pickStyle(context),
                ),
                if (isMobile)
                  (
                    icon: LucideIcons.rotateCw,
                    label: context.l10n.focus_rotate,
                    onTap: onRotate,
                  ),
                if (!isMobile)
                  (
                    icon: immersive ? LucideIcons.minimize2 : LucideIcons.maximize2,
                    label: immersive
                        ? context.l10n.focus_exit_fullscreen
                        : context.l10n.focus_fullscreen,
                    onTap: onImmersive,
                  ),
                (
                  icon: LucideIcons.scan,
                  label: context.l10n.focus_simple_view,
                  onTap: onBig,
                ),
                (
                  icon: LucideIcons.circleHelp,
                  label: context.l10n.focus_resources,
                  onTap: () => SettingsActions.openUrl(context, '$kSiteUrl/resources/'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

IconData _toggleIcon({
  required bool running,
  required bool awaiting,
  required bool finished,
}) {
  if (finished) return LucideIcons.check;
  return running && !awaiting ? LucideIcons.pause : LucideIcons.play;
}

String _toggleLabel(
  BuildContext context, {
  required bool running,
  required bool awaiting,
  required bool finished,
}) {
  if (finished) return context.l10n.focus_end;
  if (awaiting) return context.l10n.focus_continue;
  return running ? context.l10n.focus_pause : context.l10n.focus_resume;
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.running,
    required this.awaiting,
    required this.finished,
    required this.onReset,
    required this.onSkip,
    required this.onAddMinute,
    required this.onToggle,
    required this.onStop,
  });

  final bool running;
  final bool awaiting;
  final bool finished;
  final VoidCallback onReset;
  final VoidCallback? onSkip;
  final VoidCallback? onAddMinute;
  final VoidCallback onToggle;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final skip = onSkip;
    final icon = _toggleIcon(running: running, awaiting: awaiting, finished: finished);
    final buttons = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _RoundButton(
          icon: skip == null ? LucideIcons.rotateCcw : LucideIcons.skipForward,
          onTap: () {
            (skip ?? onReset)();
          },
        ),
        const SizedBox(width: 18),
        Semantics(
          button: true,
          child: ExpressSquish(
            scale: 0.93,
            onTap: onToggle,
            child: AnimatedContainer(
              duration: Express.normal,
              curve: Express.bouncy,
              padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 16),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: running ? 0.16 : 0.24),
                borderRadius: BorderRadius.circular(running ? 20 : 30),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedSwitcher(
                    duration: Express.quick,
                    transitionBuilder: (child, animation) => ScaleTransition(
                      scale: animation,
                      child: FadeTransition(opacity: animation, child: child),
                    ),
                    child: Icon(
                      icon,
                      key: ValueKey(icon),
                      size: 18,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    _toggleLabel(context, running: running, awaiting: awaiting, finished: finished),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 18),
        _RoundButton(icon: LucideIcons.square, onTap: onStop),
      ],
    );

    final addMinute = onAddMinute;
    if (addMinute == null) return buttons;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExpressSquish(
          scale: 0.9,
          onTap: addMinute,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '+${context.l10n.minutes_short('1')}',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        buttons,
      ],
    );
  }
}

class _ZenLabel extends StatelessWidget {
  const _ZenLabel({required this.text, required this.color, this.onTap});

  final String text;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final label = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Colors.white.withValues(alpha: 0.72),
            ),
          ),
        ),
        if (onTap != null) ...[
          const SizedBox(width: 4),
          Icon(
            LucideIcons.chevronDown,
            size: 16,
            color: Colors.white.withValues(alpha: 0.5),
          ),
        ],
      ],
    );
    if (onTap == null) return label;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: label,
      ),
    );
  }
}

class _ZenTip extends StatefulWidget {
  const _ZenTip();

  @override
  State<_ZenTip> createState() => _ZenTipState();
}

class _ZenTipState extends State<_ZenTip> with SingleTickerProviderStateMixin {
  late final _blink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  late final _opacity = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.45), weight: 1),
    TweenSequenceItem(tween: Tween(begin: 0.45, end: 1.0), weight: 1),
  ]).animate(CurvedAnimation(parent: _blink, curve: Curves.easeInOut));

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 500), () {
      if (mounted) _blink.repeat(count: 2);
    });
  }

  @override
  void dispose() {
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.pointer, size: 16, color: Colors.white),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                context.l10n.focus_double_tap_tip,
                maxLines: 2,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ZenControls extends StatelessWidget {
  const _ZenControls({
    required this.vertical,
    required this.running,
    required this.awaiting,
    required this.finished,
    required this.onToggle,
    required this.onSkip,
    required this.onAddMinute,
    required this.onStop,
  });

  final bool vertical;
  final bool running;
  final bool awaiting;
  final bool finished;
  final VoidCallback onToggle;
  final VoidCallback? onSkip;
  final VoidCallback? onAddMinute;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final skip = onSkip;
    final minute = onAddMinute;
    final items = <Widget>[
      _ZenButton(
        icon: _toggleIcon(running: running, awaiting: awaiting, finished: finished),
        label: _toggleLabel(context, running: running, awaiting: awaiting, finished: finished),
        onTap: onToggle,
        big: true,
      ),
      if (skip != null)
        _ZenButton(
          icon: LucideIcons.skipForward,
          label: context.l10n.focus_skip_break,
          onTap: skip,
        )
      else if (minute != null)
        _ZenButton(
          icon: LucideIcons.plus,
          label: '+${context.l10n.minutes_short('1')}',
          onTap: minute,
        ),
      _ZenButton(
        icon: LucideIcons.square,
        label: context.l10n.focus_end,
        onTap: onStop,
      ),
    ];

    final spaced = <Widget>[
      for (final (index, item) in items.indexed) ...[
        if (index > 0)
          SizedBox(width: vertical ? 0 : 14, height: vertical ? 14 : 0),
        item,
      ],
    ];

    return vertical
        ? Column(mainAxisSize: MainAxisSize.min, children: spaced)
        : Row(mainAxisSize: MainAxisSize.min, children: spaced);
  }
}

class _ZenButton extends StatelessWidget {
  const _ZenButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.big = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool big;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: ExpressSquish(
        scale: 0.9,
        onTap: onTap,
        child: Container(
          width: big ? 60 : 52,
          height: big ? 60 : 52,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: big ? 0.14 : 0.08),
            borderRadius: BorderRadius.circular(big ? 21 : 18),
          ),
          child: Icon(icon, size: big ? 24 : 20, color: Colors.white),
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: context.l10n.focus_end,
      child: ExpressSquish(
        scale: 0.88,
        onTap: onTap,
        child: Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: 0.13),
          ),
          child: Icon(icon, size: 19, color: Colors.white),
        ),
      ),
    );
  }
}

class _LeadIn extends StatelessWidget {
  const _LeadIn({required this.value});

  final int value;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black.withValues(alpha: 0.72),
      child: Center(
        child: TweenAnimationBuilder<double>(
          key: ValueKey(value),
          tween: Tween(begin: 0.5, end: 1),
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutBack,
          builder: (context, scale, child) => Transform.scale(
            scale: scale,
            child: Opacity(opacity: scale.clamp(0.0, 1.0), child: child),
          ),
          child: Text(
            '$value',
            style: const TextStyle(
              fontSize: 128,
              height: 1,
              fontWeight: FontWeight.w800,
              letterSpacing: -6,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}
