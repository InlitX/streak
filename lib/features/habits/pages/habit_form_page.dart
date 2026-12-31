import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:streak/core/shortcuts/app_shortcuts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_palette.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/extensions/color_extensions.dart';
import 'package:streak/core/extensions/inset_extensions.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/icons/habit_icons.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:streak/core/utils/amount_format.dart';
import 'package:streak/core/utils/app_snackbar.dart';
import 'package:streak/core/utils/cover_storage.dart';
import 'package:streak/core/widgets/top_fade.dart';
import 'package:streak/core/widgets/app_confirm_dialog.dart';
import 'package:streak/core/widgets/app_text_field.dart';
import 'package:streak/core/widgets/section_label.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/data/reminder.dart';
import 'package:streak/features/habits/data/substep.dart';
import 'package:streak/features/habits/state/habits_controller.dart';
import 'package:streak/features/habits/widgets/color_picker.dart';
import 'package:streak/features/habits/widgets/habit_form_basics.dart';
import 'package:streak/features/focus/widgets/focus_duration_fields.dart';
import 'package:streak/features/habits/widgets/flag_group.dart';
import 'package:streak/features/habits/widgets/habit_form_kind.dart';
import 'package:streak/features/habits/widgets/habit_form_schedule.dart';
import 'package:streak/features/habits/widgets/habit_time_fields.dart';
import 'package:streak/features/habits/widgets/quant_preset_grid.dart';
import 'package:streak/core/express/express_button.dart';
import 'package:streak/core/express/express_motion.dart';
import 'package:streak/core/express/express_surface.dart';
import 'package:streak/features/habits/widgets/express_form_kit.dart';
import 'package:streak/core/minimal/minimal_kit.dart';
import 'package:streak/core/widgets/sheet_type.dart';
import 'package:streak/features/habits/widgets/minimal_form_fields.dart';
import 'package:streak/features/habits/widgets/minimal_pickers.dart';
import 'package:streak/features/habits/widgets/minimal_substeps.dart';
import 'package:streak/features/habits/widgets/avoid_stats.dart';
import 'package:streak/features/habits/widgets/reminder_editor_sheet.dart';
import 'package:streak/features/habits/widgets/reminder_sound_picker.dart';
import 'package:streak/features/habits/widgets/reminder_tile.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:streak/features/todos/state/todo_tags_controller.dart';
import 'package:streak/services/health_steps.dart';
import 'package:streak/services/notification_service.dart';
import 'package:streak/services/reminder_sounds.dart';

class HabitFormPage extends StatefulWidget {
  const HabitFormPage({super.key, this.habit, this.template});

  final Habit? habit;
  final Habit? template;

  bool get isEditing => habit != null;

  @override
  State<HabitFormPage> createState() => _HabitFormPageState();
}

class _HabitFormPageState extends State<HabitFormPage> with ShortcutHost {
  @override
  Map<AppShortcut, VoidCallback> get shortcuts => {
        AppShortcut.save: _save,
        AppShortcut.create: () {},
        AppShortcut.createFolder: () {},
        AppShortcut.find: () {},
      };

  late final TextEditingController _name;
  late final TextEditingController _description;
  late final TextEditingController _unitLabel;
  late final TextEditingController _dailyCost;
  final _scroll = ScrollController();
  final _nameFocus = FocusNode();
  final _unitFocus = FocusNode();
  final _noDaysKey = GlobalKey();
  final _lookAnchor = GlobalKey();

  String _icon = HabitIcons.defaultIcon;
  String _category = '';
  Color _color = AppPalette.brand;
  HabitInterval _interval = HabitInterval.daily;
  int _frequency = 1;
  List<int> _scheduleWeekdays = const [1, 3, 5];
  int _scheduleEvery = 2;
  DateTime? _scheduleStart;
  DateTime? _avoidSince;
  bool _fromLastDone = false;
  bool _monthWeekday = false;
  ScheduleUnit _scheduleUnit = ScheduleUnit.days;
  String _cover = '';
  int _coverClarity = 100;
  Alignment _coverSpot = Alignment.center;
  bool _bareIcon = false;
  String _iconPhoto = '';
  late List<Reminder> _reminders;
  ReminderSound _sound = defaultReminderSound;

  HabitKind _kind = HabitKind.positive;
  QuantKind _quantKind = QuantKind.generic;
  double _quantTarget = 8;
  bool _noGoal = false;
  double _quantIncrement = 1;
  String _bookCover = '';
  double _bookPages = 0;
  bool _focusOnly = false;
  bool _tracking = false;
  bool _anyAmount = false;
  bool _atMost = false;
  bool _emptyIsZero = false;
  bool _healthSteps = false;
  String _todoLink = '';
  bool _keepReminding = false;
  bool _trackSpent = false;
  int _cleanGoal = 0;
  double _totalGoal = 0;
  bool _anySteps = false;
  int _stepsNeeded = 1;
  int _difficulty = 0;
  int _focusMinutes = 25;
  bool _pomodoro = false;
  int _breakMinutes = 5;
  int _startMinute = -1;
  int _durationMinutes = 0;
  List<(int, int)> _moreTimes = const [];
  late List<Substep> _substeps;
  late final String _opened;

  bool get _kindLocked => widget.isEditing;

  DateTime get _startShown =>
      (_scheduleStart ?? widget.habit?.createdAt ?? AppClock.today()).atMidnight;

  bool get _copying => widget.template != null;

  bool get _monthly =>
      _scheduleUnit == ScheduleUnit.months && !_fromLastDone;

  bool get _planning => context.watch<SettingsController>().planningEnabled;

  bool get _focusTimeHabit =>
      _kind == HabitKind.quantitative &&
      _quantKind == QuantKind.time &&
      context.watch<SettingsController>().focusEnabled;

  bool get _offersTracking =>
      _tracking || context.watch<SettingsController>().trackingOption;

  bool get _offersDifficulty =>
      _difficulty > 0 || context.watch<SettingsController>().difficultyOption;

  bool get _needsUnit =>
      _kind == HabitKind.quantitative &&
      _quantKind != QuantKind.time &&
      !_scale &&
      _unitLabel.text.trim().isEmpty;

  Future<void> _reveal(FocusNode node) async {
    if (node.context == null && _scroll.hasClients) {
      await _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
    node.requestFocus();
  }

  bool _saving = false;

  Future<void> _showNoDays() async {
    if (_noDaysKey.currentContext == null && _scroll.hasClients) {
      _scroll.jumpTo(0);
      await WidgetsBinding.instance.endOfFrame;
      while (mounted &&
          _noDaysKey.currentContext == null &&
          _scroll.position.extentAfter > 0) {
        _scroll.jumpTo(
          math.min(
            _scroll.offset + _scroll.position.viewportDimension,
            _scroll.position.maxScrollExtent,
          ),
        );
        await WidgetsBinding.instance.endOfFrame;
      }
    }
    final hint = _noDaysKey.currentContext;
    if (hint == null || !hint.mounted) return;
    await Scrollable.ensureVisible(
      hint,
      alignment: 0.5,
      duration: const Duration(milliseconds: 300),
    );
  }

  void _save() {
    if (_name.text.trim().isEmpty) {
      _reveal(_nameFocus);
    } else if (_needsUnit) {
      _reveal(_unitFocus);
    } else if (_noDays) {
      _showNoDays();
    } else if (!_saving) {
      _saving = true;
      _submit().whenComplete(() => _saving = false);
    }
  }

  bool get _noDays =>
      _kind != HabitKind.negative &&
      _interval == HabitInterval.weekdays &&
      _scheduleWeekdays.isEmpty;

  @override
  void initState() {
    super.initState();
    final habit = widget.habit ?? widget.template;
    if (habit == null) _color = context.read<SettingsController>().accentColor;
    _name = TextEditingController(text: habit?.name ?? '');
    _name.selection = TextSelection.collapsed(offset: _name.text.length);
    _description = TextEditingController(text: habit?.description ?? '');
    _unitLabel = TextEditingController(text: habit?.unitLabel ?? '');
    _dailyCost = TextEditingController(
      text: (habit?.dailyCost ?? 0) > 0 ? formatAmount(habit!.dailyCost) : '',
    );
    if (habit != null) {
      _icon = habit.icon;
      _category = habit.category;
      _color = habit.color;
      _interval = habit.interval;
      _frequency = habit.targetFrequency;
      if (habit.scheduleWeekdays.isNotEmpty) {
        _scheduleWeekdays = List.of(habit.scheduleWeekdays);
      }
      _scheduleEvery = habit.scheduleEvery;
      _scheduleStart = habit.scheduleStart;
      if (widget.isEditing && habit.kind == HabitKind.negative) {
        _avoidSince = habit.createdAt.atMidnight;
      }
      _fromLastDone = habit.fromLastDone;
      _monthWeekday = habit.monthWeekday;
      if (_copying && habit.interval == HabitInterval.everyXDays) {
        _scheduleStart ??= habit.createdAt.atMidnight;
      }
      _scheduleUnit = habit.scheduleUnit;
      _cover = habit.coverPath;
      _coverClarity = habit.coverClarity;
      _coverSpot = habit.coverSpot;
      _bareIcon = habit.bareIcon;
      _iconPhoto = habit.iconPhoto;
      _reminders = List.of(habit.reminders);
      _sound = ReminderSound(habit.soundName, habit.soundUri);
      _kind = habit.kind;
      _quantKind = habit.quantKind;
      _noGoal = habit.kind == HabitKind.quantitative && habit.perDayTarget <= 0;
      _quantTarget = habit.kind == HabitKind.quantitative && !_noGoal ? habit.perDayTarget : 8;
      _quantIncrement = habit.incrementAmount;
      _bookCover = habit.bookCoverPath;
      _bookPages = habit.bookPages;
      _focusOnly = habit.focusOnly;
      _tracking = habit.tracking;
      _anyAmount = habit.anyAmount;
      _atMost = habit.atMost;
      _emptyIsZero = habit.emptyIsZero;
      _healthSteps = habit.readsSteps;
      _todoLink = habit.todoLink;
      _keepReminding = habit.keepReminding;
      _trackSpent = habit.trackSpent;
      _cleanGoal = habit.cleanGoal;
      _totalGoal = habit.totalGoal;
      _anySteps = habit.anySteps;
      _stepsNeeded = habit.stepsNeeded;
      _difficulty = habit.difficulty;
      _focusMinutes = habit.focusMinutes;
      _pomodoro = habit.focusBreakMinutes > 0;
      if (_pomodoro) _breakMinutes = habit.focusBreakMinutes;
      _startMinute = habit.startMinute;
      _durationMinutes = habit.durationMinutes;
      _moreTimes = habit.moreTimes;
      _substeps = List.of(habit.substeps);
    } else {
      _reminders = [];
      _substeps = [];
    }
    _opened = _snapshot();
  }

  String _snapshot() => jsonEncode([
        _name.text,
        _description.text,
        _unitLabel.text,
        _dailyCost.text,
        _icon,
        _category,
        _color.toARGB32(),
        _interval.name,
        _frequency,
        _scheduleWeekdays,
        _scheduleEvery,
        _scheduleStart?.toIso8601String(),
        _avoidSince?.toIso8601String(),
        _fromLastDone,
        _monthWeekday,
        _scheduleUnit.name,
        _cover,
        _coverClarity,
        _coverSpot.x,
        _coverSpot.y,
        _bareIcon,
        _iconPhoto,
        [for (final reminder in _reminders) reminder.toMap()],
        _sound.uri,
        _kind.name,
        _quantKind.name,
        _quantTarget,
        _noGoal,
        _quantIncrement,
        _bookCover,
        _bookPages,
        _focusOnly,
        _tracking,
        _anyAmount,
        _atMost,
        _emptyIsZero,
        _healthSteps,
        _todoLink,
        _keepReminding,
        _trackSpent,
        _cleanGoal,
        _totalGoal,
        _anySteps,
        _stepsNeeded,
        _difficulty,
        _focusMinutes,
        _pomodoro,
        _breakMinutes,
        _startMinute,
        _durationMinutes,
        [for (final (start, minutes) in _moreTimes) '$start-$minutes'],
        [for (final step in _substeps) step.toMap()],
      ]);

  Future<void> _close() async {
    if (_snapshot() != _opened) {
      final discard = await showAppConfirmDialog(
        context,
        title: context.l10n.discard_changes,
        message: context.l10n.discard_changes_body,
        confirmLabel: context.l10n.discard,
        cancelLabel: context.l10n.keep_editing,
        icon: LucideIcons.undo2,
      );
      if (discard != true || !mounted) return;
    }
    AppNavigator.pop();
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _unitLabel.dispose();
    _dailyCost.dispose();
    _scroll.dispose();
    _nameFocus.dispose();
    _unitFocus.dispose();
    super.dispose();
  }

  void _pickUnit(ScheduleUnit unit) {
    setState(() {
      _scheduleUnit = unit;
      _scheduleEvery = _scheduleEvery.clamp(
        scheduleEveryMin(unit),
        scheduleEveryMax(unit),
      );
    });
  }

  bool _sheetOpen = false;

  bool get _remindersFollowHabit =>
      _kind != HabitKind.negative && _interval == HabitInterval.everyXDays;

  bool get _scale =>
      _kind == HabitKind.quantitative && _quantKind == QuantKind.scale;

  void _applyQuantPreset(QuantKind preset) {
    setState(() {
      if (_quantKind == QuantKind.scale && preset != QuantKind.scale) {
        _noGoal = false;
      }
      _quantKind = preset;
      _healthSteps = false;
      switch (preset) {
        case QuantKind.water:
          _unitLabel.text = context.l10n.quant_unit_ml;
          _quantTarget = 2000;
          _quantIncrement = 250;
          break;
        case QuantKind.reading:
          _unitLabel.text = context.l10n.quant_unit_pages;
          _quantTarget = 20;
          _quantIncrement = 1;
          break;
        case QuantKind.time:
          _unitLabel.text = context.l10n.unit_min_short;
          _quantTarget = 30;
          _quantIncrement = 5;
          break;
        case QuantKind.generic:
          break;
        case QuantKind.scale:
          _unitLabel.clear();
          _noGoal = true;
          _atMost = false;
          _anyAmount = false;
          _quantIncrement = 1;
          break;
      }
    });
  }

  void _pickSteps() {
    setState(() {
      _quantKind = QuantKind.generic;
      _healthSteps = true;
      _unitLabel.text = context.l10n.health_unit_steps;
      _quantTarget = 10000;
      _quantIncrement = 1000;
    });
  }

  Future<void> _submit() async {
    final controller = context.read<HabitsController>();
    final name = _name.text.trim();
    final description = _description.text.trim();
    final quantitative = _kind == HabitKind.quantitative;
    final negative = _kind == HabitKind.negative;
    final dailyCost = negative
        ? double.tryParse(_dailyCost.text.trim().replaceAll(',', '.')) ?? 0
        : 0.0;
    final interval = negative ? HabitInterval.daily : _interval;
    final frequency = negative ? 1 : _frequency;
    final fromLastDone =
        interval == HabitInterval.everyXDays && _fromLastDone;
    final monthWeekday = interval == HabitInterval.everyXDays &&
        _scheduleUnit == ScheduleUnit.months &&
        !fromLastDone &&
        _monthWeekday;
    final focusOnly = (_kind == HabitKind.positive ||
            quantitative && _quantKind == QuantKind.time) &&
        _focusOnly;
    final healthSteps =
        quantitative && _quantKind == QuantKind.generic && _healthSteps;
    final substeps = _kind == HabitKind.positive && !focusOnly
        ? _substeps.where((s) => s.title.trim().isNotEmpty).toList()
        : <Substep>[];

    if (widget.isEditing) {
      final habit = controller.byId(widget.habit!.id) ?? widget.habit!;
      await controller.update(
        habit.copyWith(
          name: name,
          icon: _icon,
          category: _category,
          description: description,
          color: _color,
          interval: interval,
          targetFrequency: frequency,
          scheduleWeekdays: negative ? const [] : _scheduleWeekdays,
          scheduleEvery: negative ? 2 : _scheduleEvery,
          scheduleUnit: negative ? ScheduleUnit.days : _scheduleUnit,
          scheduleStart: _scheduleStart,
          clearScheduleStart: _scheduleStart == null,
          fromLastDone: fromLastDone,
          monthWeekday: monthWeekday,
          reminders: _reminders,
          soundUri: _sound.uri,
          soundName: _sound.title,
          coverPath: _cover,
          coverClarity: _coverClarity,
          coverSpot: _coverSpot,
          bareIcon: _bareIcon,
          iconPhoto: _iconPhoto,
          dailyCost: dailyCost,
          trackSpent: negative && _trackSpent,
          cleanGoal: negative ? _cleanGoal : 0,
          totalGoal: negative ? 0 : _totalGoal,
          perDayTarget: quantitative ? (_noGoal ? 0 : _quantTarget) : habit.perDayTarget,
          unitLabel: quantitative ? _quantUnit : habit.unitLabel,
          incrementAmount:
              quantitative ? _quantIncrement : habit.incrementAmount,
          quantKind: quantitative ? _quantKind : habit.quantKind,
          bookCoverPath: quantitative ? _bookCover : habit.bookCoverPath,
          bookPages: _readsBook ? _bookPages : 0,
          focusOnly: focusOnly,
          tracking: _tracking || _scale,
          healthSteps: healthSteps,
          todoLink: _linksTodos ? _todoLink : '',
          keepReminding: _hasReminders && _keepReminding,
          anyAmount: quantitative && _anyAmount && !_atMost,
          atMost: quantitative && _atMost,
          emptyIsZero: quantitative && _atMost && _emptyIsZero,
          anySteps: substeps.isNotEmpty && _anySteps,
          stepsNeeded: _stepsNeeded.clamp(1, substeps.isEmpty ? 1 : substeps.length),
          difficulty: _difficulty,
          focusMinutes: _focusMinutes,
          focusBreakMinutes: _pomodoro ? _breakMinutes : 0,
          startMinute: negative ? -1 : _startMinute,
          durationMinutes: negative ? 0 : _durationMinutes,
          moreTimes: negative || _startMinute < 0 ? const [] : _moreTimes,
          substeps: substeps,
          createdAt: negative &&
                  _avoidSince != null &&
                  _avoidSince != habit.createdAt.atMidnight
              ? _avoidSince
              : null,
        ).rememberGoal(habit).keepBook(habit),
      );
    } else {
      final template = widget.template;
      final cover = template != null && _cover == template.coverPath
          ? await CoverStorage.clone(_cover)
          : _cover;
      final iconPhoto = template != null && _iconPhoto == template.iconPhoto
          ? await CoverStorage.clone(_iconPhoto)
          : _iconPhoto;
      final bookCover = template != null && _bookCover == template.bookCoverPath
          ? await CoverStorage.clone(_bookCover)
          : _bookCover;
      await controller.create(
        name: name,
        icon: _icon,
        category: _category,
        description: description,
        color: _color.toARGB32(),
        interval: interval,
        targetFrequency: frequency,
        scheduleWeekdays: negative ? const [] : _scheduleWeekdays,
        scheduleEvery: negative ? 2 : _scheduleEvery,
        scheduleUnit: negative ? ScheduleUnit.days : _scheduleUnit,
        scheduleStart: _scheduleStart,
        fromLastDone: fromLastDone,
        monthWeekday: monthWeekday,
        reminders: _reminders,
        soundUri: _sound.uri,
        soundName: _sound.title,
        coverPath: cover,
        coverClarity: _coverClarity,
        coverSpot: _coverSpot,
        bareIcon: _bareIcon,
        iconPhoto: iconPhoto,
        kind: _kind,
        dailyCost: dailyCost,
        trackSpent: negative && _trackSpent,
        cleanGoal: negative ? _cleanGoal : 0,
        totalGoal: negative ? 0 : _totalGoal,
        perDayTarget: quantitative ? (_noGoal ? 0 : _quantTarget) : 1,
        unitLabel: quantitative ? _quantUnit : '',
        incrementAmount: quantitative ? _quantIncrement : 1,
        quantKind: quantitative ? _quantKind : QuantKind.generic,
        bookCoverPath: quantitative ? bookCover : '',
        bookPages: _readsBook ? _bookPages : 0,
        focusOnly: focusOnly,
        tracking: _tracking || _scale,
        healthSteps: healthSteps,
        todoLink: _linksTodos ? _todoLink : '',
        keepReminding: _hasReminders && _keepReminding,
        anyAmount: quantitative && _anyAmount && !_atMost,
        atMost: quantitative && _atMost,
        emptyIsZero: quantitative && _atMost && _emptyIsZero,
        anySteps: substeps.isNotEmpty && _anySteps,
        stepsNeeded: _stepsNeeded.clamp(1, substeps.isEmpty ? 1 : substeps.length),
        difficulty: _difficulty,
        focusMinutes: _focusMinutes,
        focusBreakMinutes: _pomodoro ? _breakMinutes : 0,
        startMinute: negative ? -1 : _startMinute,
        durationMinutes: negative ? 0 : _durationMinutes,
        moreTimes: negative || _startMinute < 0 ? const [] : _moreTimes,
        substeps: substeps,
        restDays: template?.restDays ?? const [],
        createdAt: negative ? _avoidSince : null,
      );
    }
    if (healthSteps) unawaited(HealthSteps.sync(controller));
    if (mounted) AppNavigator.close(context);
  }

  Future<void> _pickCover() async {
    final dest = await CoverStorage.pick();
    if (dest == null || !mounted) return;
    setState(() {
      _cover = dest;
      _coverSpot = Alignment.center;
    });
  }

  Widget _bareIconToggle(BuildContext context) => HabitFlagToggle(
        icon: LucideIcons.squareDashed,
        title: context.l10n.bare_icon,
        hint: context.l10n.bare_icon_sub,
        value: _bareIcon,
        color: _color,
        onChanged: (value) => setState(() => _bareIcon = value),
        compact: context.read<SettingsController>().isMinimalStyle,
      );

  Future<void> _pickBookCover() async {
    final dest = await CoverStorage.pick();
    if (dest != null && mounted) setState(() => _bookCover = dest);
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: context.l10n.archive_habit,
      message: context.l10n.archive_habit_body(widget.habit!.name),
      confirmLabel: context.l10n.archive,
      icon: LucideIcons.archive,
    );
    if (confirmed == true && mounted) {
      await context.read<HabitsController>().archive(widget.habit!.id);
      if (mounted) AppNavigator.close(context, true);
    }
  }

  Future<void> _addReminder() async {
    final granted = await NotificationService().requestPermissions();
    if (!granted) {
      if (mounted) AppSnackbar.error(context, context.l10n.permission_required);
      return;
    }
    if (!mounted) return;
    final reminder = await _reminderSheet(null);
    if (reminder != null && mounted) setState(() => _reminders.add(reminder));
  }

  Future<Reminder?> _reminderSheet(Reminder? initial) async {
    setState(() => _sheetOpen = true);
    try {
      Reminder? draft;
      while (true) {
        if (!mounted) return null;
        Reminder? left;
        final saved = await showModalBottomSheet<Reminder>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (_) => ReminderEditorSheet(
            initial: initial,
            draft: draft,
            onLeave: (reminder) => left = reminder,
            followsHabit: _remindersFollowHabit,
            canFollowMisses:
                Habit.missFollowable(_kind, _interval, tracking: _tracking),
          ),
        );
        draft = left;
        if (saved != null || draft == null || !mounted) return saved;
        var keep = false;
        final savable = _remindersFollowHabit ||
            draft.isInterval ||
            draft.days.isNotEmpty;
        final discard = await showAppConfirmDialog(
          context,
          title: context.l10n.discard_changes,
          message: context.l10n.reminder_discard_body,
          confirmLabel: context.l10n.discard,
          cancelLabel: context.l10n.keep_editing,
          extraLabel: savable ? context.l10n.save : null,
          onExtra: () => keep = true,
          icon: LucideIcons.undo2,
        );
        if (keep) return draft;
        if (discard == true) return null;
      }
    } finally {
      if (mounted) setState(() => _sheetOpen = false);
    }
  }

  Future<void> _editReminder(Reminder reminder) async {
    final updated = await _reminderSheet(reminder);
    if (updated == null || !mounted) return;
    setState(() {
      final index = _reminders.indexWhere((r) => r.id == reminder.id);
      if (index == -1) {
        _reminders.add(updated);
      } else {
        _reminders[index] = updated;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final style = context.watch<SettingsController>();
    final form = GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      excludeFromSemantics: true,
      child: style.isMinimalStyle
          ? _buildMinimal(context)
          : style.isExpressStyle
              ? _buildExpress(context)
              : _buildClassic(context),
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: form,
    );
  }

  void _revealLook() {
    final target = _lookAnchor.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      duration: Express.normal,
      curve: Express.emphasized,
      alignment: 0.1,
    );
  }

  List<Widget> _soundRow({bool compact = false}) => [
        if (ReminderSounds.supported && _reminders.isNotEmpty) ...[
          SizedBox(height: compact ? 7 : 8),
          ReminderSoundRow(
            name: _sound.title,
            compact: compact,
            onTap: () => pickReminderSound(
              context,
              uri: _sound.uri,
              onChanged: (sound) => setState(() => _sound = sound),
            ),
          ),
        ],
      ];

  bool get _hasReminders =>
      _kind != HabitKind.negative && _reminders.isNotEmpty;

  bool get _keepsReminding =>
      _hasReminders &&
      context.read<SettingsController>().quietWhenDone;

  List<Widget> _keepRow({bool compact = false}) => [
        if (_keepsReminding) ...[
          SizedBox(height: compact ? 7 : 8),
          HabitFlagToggle(
            icon: LucideIcons.bellRing,
            title: context.l10n.keep_reminding,
            hint: context.l10n.keep_reminding_sub,
            value: _keepReminding,
            color: _color,
            compact: compact,
            onChanged: (v) => setState(() => _keepReminding = v),
          ),
        ],
      ];

  Widget _buildExpress(BuildContext context) {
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
      child: Scaffold(
      appBar: AppBar(
        toolbarHeight: 60,
        leadingWidth: 68,
        leading: Padding(
          padding: const EdgeInsets.only(left: 16),
          child: Center(child: ExpressIconButton(
            icon: LucideIcons.x,
            tooltip: context.l10n.cancel,
            onPressed: _close,
          )),
        ),
        actions: [
          if (widget.isEditing)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(child: ExpressIconButton(
                icon: LucideIcons.archive,
                tint: context.tokens.danger,
                background: context.tokens.danger.withValues(alpha: 0.14),
                onPressed: _confirmDelete,
              )),
            ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: _sheetOpen
          ? null
          : ExpressSaveBar(
              label: context.l10n.save,
              onPressed: _save,
            ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: TopFade(controller: _scroll, child: ListView(
            controller: _scroll,
            padding: context.pagePadding(18, 0, 18, 140),
            children: _expressFields(context),
          )),
        ),
      ),
      ),
    );
  }

  List<Widget> _expressFields(BuildContext context) {
    final title =
        widget.isEditing ? context.l10n.edit_habit : context.l10n.new_habit;

    return [
      ExpressHeadline(title: title),
      const SizedBox(height: 20),
      ExpressFormHero(
        icon: _icon,
        color: _color.shownIn(context),
        cover: _cover,
        clarity: _coverClarity,
        spot: _coverSpot,
        bareIcon: _bareIcon,
        photo: _iconPhoto,
        controller: _name,
        focusNode: _nameFocus,
        autofocus: _copying,
        onChanged: () => setState(() {}),
        onShuffleIcon: _revealLook,
      ),
      const SizedBox(height: 26),
      SectionLabel(context.l10n.description),
      AppTextField(
        hint: context.l10n.description_hint,
        controller: _description,
      ),
      const SizedBox(height: 26),
      SectionLabel(context.l10n.habit_kind),
      ExpressKindPills(
        kind: _kind,
        locked: _kindLocked,
        onChanged: (kind) => setState(() => _kind = kind),
      ),
      if (_kindLocked) ...[
        const SizedBox(height: 10),
        FlagGroup(children: [
          CompactNote(text: context.l10n.kind_locked_hint, color: _color),
        ]),
      ],
      if (_kind == HabitKind.quantitative) ...[
        const SizedBox(height: 12),
        QuantitativeFields(
          quantKind: _quantKind,
          unitController: _unitLabel,
          unitFocus: _unitFocus,
          target: _quantTarget,
          increment: _quantIncrement,
          steps: _healthSteps,
          color: _color,
          onPresetSelected: _applyQuantPreset,
          onSteps: _pickSteps,
          onUnitChanged: () => setState(() {}),
          onTargetChanged: (v) => setState(() => _quantTarget = v),
          onIncrementChanged: (v) => setState(() => _quantIncrement = v),
          showGoal: !_noGoal,
          step: _quantStep,
        ),
        if (!_scale) const SizedBox(height: 12),
        if (!_scale) FlagGroup(children: [
        NoGoalToggle(
          value: _noGoal,
          color: _color,
          onChanged: (v) => setState(() => _noGoal = v),
        ),
        if (!_noGoal) AtMostToggle(
          value: _atMost,
          color: _color,
          onChanged: (v) => setState(() => _atMost = v),
        ),
        if (!_noGoal && _atMost) EmptyIsZeroToggle(
          value: _emptyIsZero,
          color: _color,
          onChanged: (v) => setState(() => _emptyIsZero = v),
        ),
        if (!_noGoal && !_atMost) AnyAmountToggle(
          value: _anyAmount,
          color: _color,
          onChanged: (v) => setState(() => _anyAmount = v),
        ),
        ]),
        if (_quantKind == QuantKind.reading) ...[
          const SizedBox(height: 26),
          SectionLabel(context.l10n.book_cover),
          CoverPicker(
            path: _bookCover,
            color: _color,
            onPick: _pickBookCover,
            onRemove: () => setState(() => _bookCover = ''),
          ),
          const SizedBox(height: 12),
          _bookPagesField(),
        ],
      ],
      if (_kind == HabitKind.negative) ...[
        const SizedBox(height: 12),
        NegativeHint(color: _color),
        const SizedBox(height: 12),
        _avoidSinceRow(),
        const SizedBox(height: 12),
        CostField(controller: _dailyCost, color: _color),
        const SizedBox(height: 12),
        AvoidExtras(
          trackSpent: _trackSpent,
          cleanGoal: _cleanGoal,
          color: _color,
          onTrackSpent: (v) => setState(() => _trackSpent = v),
          onCleanGoal: (v) => setState(() => _cleanGoal = v),
        ),
      ],
      if (_kind != HabitKind.negative && !_scale) ...[
        const SizedBox(height: 12),
        FlagGroup(children: [
        _totalGoalField(),
        if (_kind == HabitKind.positive) FocusOnlyToggle(
          value: _focusOnly,
          color: _color,
          onChanged: (v) => setState(() => _focusOnly = v),
        ),
        if (_showsTodoLink) _todoLinkField(),
        ]),
      ],
      if (_kind == HabitKind.positive) ...[
        if (_focusOnly) ...[
          const SizedBox(height: 26),
          SectionLabel(context.l10n.focus_duration),
          FocusDurationChips(
            minutes: _focusMinutes,
            onChanged: (v) => setState(() => _focusMinutes = v),
          ),
          if (_focusMinutes > 0) ...[
            const SizedBox(height: 12),
            FocusPomodoroCard(
              enabled: _pomodoro,
              breakMinutes: _breakMinutes,
              onToggle: (v) => setState(() => _pomodoro = v),
              onBreakChanged: (v) => setState(() => _breakMinutes = v),
            ),
          ],
        ],
      ],
      if (_focusTimeHabit) ...[
        const SizedBox(height: 26),
        ..._focusTimerFields(),
      ],
      if (_kind != HabitKind.negative) ...[
        const SizedBox(height: 26),
        SectionLabel(context.l10n.frequency),
        IntervalSelector(
          interval: _interval,
          frequency: _frequency,
          weekdays: _scheduleWeekdays,
          every: _scheduleEvery,
          unit: _scheduleUnit,
          onIntervalChanged: (interval) => setState(() {
            _interval = interval;
            _frequency = switch (interval) {
              HabitInterval.weekly => 3,
              HabitInterval.monthly => 10,
              _ => 1,
            };
          }),
          onFrequencyChanged: (value) => setState(() => _frequency = value),
          onWeekdaysChanged: (days) => setState(() => _scheduleWeekdays = days),
          onEveryChanged: (v) => setState(() => _scheduleEvery = v),
          onUnitChanged: _pickUnit,
          start: _startShown,
          onStartChanged: (day) => setState(() => _scheduleStart = day),
        ),
        if (_interval == HabitInterval.everyXDays) ...[
          const SizedBox(height: 8),
          FlagGroup(children: [
          FromLastDoneToggle(
            value: _fromLastDone,
            color: _color,
            onChanged: (v) => setState(() => _fromLastDone = v),
          ),
          if (_monthly) MonthWeekdayToggle(
              value: _monthWeekday,
              start: _startShown,
              color: _color,
              onChanged: (v) => setState(() => _monthWeekday = v),
            ),
          ]),
        ],
        if (_noDays) _NoDaysHint(key: _noDaysKey),
      ],
      if (_kind != HabitKind.negative && _planning) ...[
        const SizedBox(height: 26),
        SectionLabel(context.l10n.habit_time),
        HabitTimeFields(
          startMinute: _startMinute,
          durationMinutes: _durationMinutes,
          color: _color.shownIn(context),
          onChanged: (start, duration) => setState(() {
            _startMinute = start;
            _durationMinutes = duration;
          }),
          more: _moreTimes,
          onMore: (times) => setState(() => _moreTimes = times),
        ),
      ],
      const SizedBox(height: 26),
      SectionLabel(context.l10n.reminders),
      for (final reminder in _reminders)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: ReminderTile(
            reminder: reminder,
            followsHabit: _remindersFollowHabit,
            onEdit: () => _editReminder(reminder),
            onDelete: () => setState(() => _reminders.remove(reminder)),
          ),
        ),
      AddReminderButton(onTap: _addReminder),
      ..._soundRow(),
      ..._keepRow(),
      if (_kind == HabitKind.positive && !_focusOnly) ...[
        const SizedBox(height: 26),
        SectionLabel(context.l10n.checklist),
        SubstepsEditor(
          substeps: _substeps,
          color: _color.shownIn(context),
          onChanged: (list) => setState(() => _substeps = list),
        ),
        const SizedBox(height: 12),
        AnyStepsToggle(
          value: _anySteps,
          color: _color,
          onChanged: (v) => setState(() => _anySteps = v),
          needed: _stepsNeeded,
          total: _substeps.length,
          onNeeded: (n) => setState(() => _stepsNeeded = n),
        ),
      ],
      if (_offersTracking || _offersDifficulty) ...[
        const SizedBox(height: 12),
        FlagGroup(children: [
        if (_offersTracking && !_scale) TrackingToggle(
          value: _tracking,
          color: _color,
          onChanged: (v) => setState(() => _tracking = v),
        ),
        if (_offersDifficulty) DifficultyPicker(
          value: _difficulty,
          color: _color,
          onChanged: (v) => setState(() => _difficulty = v),
        ),
        ]),
      ],
      const SizedBox(height: 26),
      SectionLabel(context.l10n.category),
      CategoryPicker(
        selected: _category,
        onSelected: (c) => setState(() => _category = c),
      ),
      const SizedBox(height: 26),
      SectionLabel(context.l10n.icon, key: _lookAnchor),
      IconPicker(
        selected: _icon,
        color: _color.shownIn(context),
        photo: _iconPhoto,
        onPhoto: (photo) => setState(() => _iconPhoto = photo),
        onSelected: (icon) => setState(() {
          _icon = icon;
          _iconPhoto = '';
        }),
      ),
      const SizedBox(height: 26),
      SectionLabel(context.l10n.color),
      ExpressCard(
        padding: const EdgeInsets.all(16),
        child: ColorPicker(
          selected: _color,
          onSelected: (c) => setState(() => _color = c),
        ),
      ),
      const SizedBox(height: 26),
      SectionLabel(context.l10n.cover_image),
      CoverPicker(
        path: _cover,
        color: _color,
        clarity: _coverClarity,
        spot: _coverSpot,
        onMoved: (spot) => setState(() => _coverSpot = spot),
        onPick: _pickCover,
        onRemove: () => setState(() => _cover = ''),
      ),
      if (_cover.isNotEmpty) ...[
        CoverClarity(
          value: _coverClarity,
          color: _color,
          onChanged: (value) => setState(() => _coverClarity = value),
        ),
        const SizedBox(height: 10),
        _bareIconToggle(context),
      ],
    ];
  }

  Widget _buildMinimal(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 52,
        leading: IconButton(
          icon: const Icon(LucideIcons.x),
          onPressed: _close,
        ),
        actions: [
          if (widget.isEditing)
            IconButton(
              icon: Icon(LucideIcons.archive, color: context.tokens.danger),
              onPressed: _confirmDelete,
            ),
          TextButton(
            onPressed: _save,
            child: Text(
              context.l10n.save,
              style: sheetActionStyle(context, size: 16),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: TopFade(controller: _scroll, child: ListView(
        controller: _scroll,
        padding: context.pagePadding(20, 0, 20, 32),
        children: [
          MinimalTitle(
            title: widget.isEditing
                ? context.l10n.edit_habit
                : context.l10n.new_habit,
          ),
          ..._minimalFields(context),
        ],
      )),
    );
  }

  List<Widget> _minimalFields(BuildContext context) {
    return [
      CompactPreview(icon: _icon, photo: _iconPhoto, color: _color, name: _name.text.trim()),
      const SizedBox(height: 18),
      SectionLabel(context.l10n.name),
      AppTextField(
        hint: context.l10n.name_hint,
        controller: _name,
        focusNode: _nameFocus,
        autofocus: _copying,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 16),
      SectionLabel(context.l10n.description),
      AppTextField(
        hint: context.l10n.description_hint,
        controller: _description,
      ),
      const SizedBox(height: 16),
      SectionLabel(context.l10n.habit_kind),
      MinimalSegmented(
        expand: true,
        enabled: !_kindLocked,
        index: HabitKind.values.indexOf(_kind),
        options: [
          context.l10n.kind_positive,
          context.l10n.kind_negative,
          context.l10n.kind_quantitative,
        ],
        onChanged: (i) => setState(() => _kind = HabitKind.values[i]),
      ),
      if (_kindLocked) ...[
        const SizedBox(height: 8),
        FlagGroup(children: [
          CompactNote(text: context.l10n.kind_locked_hint, color: _color),
        ]),
      ],
      if (_kind == HabitKind.quantitative) ...[
        const SizedBox(height: 10),
        CompactCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              QuantPresetGrid(
                quantKind: _quantKind,
                steps: _healthSteps,
                color: _color,
                plain: true,
                onSelected: _applyQuantPreset,
                onSteps: _pickSteps,
              ),
              if (_quantKind != QuantKind.time && !_scale) ...[
                const SizedBox(height: 14),
                AppTextField(
                  hint: context.l10n.quant_unit_hint,
                  controller: _unitLabel,
                  focusNode: _unitFocus,
                  onChanged: (_) => setState(() {}),
                ),
              ],
              if (!_noGoal && !_scale) const SizedBox(height: 10),
              if (!_noGoal && !_scale) CompactStepperRow(
                label: context.l10n.quant_daily_goal,
                value: _quantTarget,
                unit: _quantUnit,
                step: _quantStep,
                min: 0.01,
                editable: true,
                decimals: true,
                clock: _quantKind == QuantKind.time,
                onChanged: (v) => setState(() => _quantTarget = v),
              ),
              if (!_scale) const SizedBox(height: 8),
              if (!_scale) CompactStepperRow(
                label: context.l10n.quant_tap_amount,
                value: _quantIncrement,
                unit: _quantUnit,
                step: _quantStep,
                min: 0.01,
                editable: true,
                decimals: true,
                clock: _quantKind == QuantKind.time,
                onChanged: (v) => setState(() => _quantIncrement = v),
              ),
            ],
          ),
        ),
        if (!_scale) const SizedBox(height: 10),
        if (!_scale) FlagGroup(children: [
        NoGoalToggle(
          value: _noGoal,
          color: _color,
          compact: true,
          onChanged: (v) => setState(() => _noGoal = v),
        ),
        if (!_noGoal) AtMostToggle(
          value: _atMost,
          color: _color,
          compact: true,
          onChanged: (v) => setState(() => _atMost = v),
        ),
        if (!_noGoal && _atMost) EmptyIsZeroToggle(
          value: _emptyIsZero,
          color: _color,
          compact: true,
          onChanged: (v) => setState(() => _emptyIsZero = v),
        ),
        if (!_noGoal && !_atMost) AnyAmountToggle(
          value: _anyAmount,
          color: _color,
          compact: true,
          onChanged: (v) => setState(() => _anyAmount = v),
        ),
        ]),
        if (_quantKind == QuantKind.reading) ...[
          const SizedBox(height: 16),
          SectionLabel(context.l10n.book_cover),
          CompactCover(
            path: _bookCover,
            onPick: _pickBookCover,
            onRemove: () => setState(() => _bookCover = ''),
          ),
          const SizedBox(height: 10),
          _bookPagesField(compact: true),
        ],
      ],
      if (_kind == HabitKind.negative) ...[
        const SizedBox(height: 10),
        NegativeHint(color: _color),
        const SizedBox(height: 10),
        _avoidSinceRow(compact: true),
        const SizedBox(height: 10),
        CostField(controller: _dailyCost, color: _color),
        const SizedBox(height: 10),
        AvoidExtras(
          trackSpent: _trackSpent,
          cleanGoal: _cleanGoal,
          color: _color,
          compact: true,
          onTrackSpent: (v) => setState(() => _trackSpent = v),
          onCleanGoal: (v) => setState(() => _cleanGoal = v),
        ),
      ],
      if (_kind != HabitKind.negative && !_scale) ...[
        const SizedBox(height: 10),
        FlagGroup(children: [
        _totalGoalField(compact: true),
        if (_kind == HabitKind.positive) FocusOnlyToggle(
          value: _focusOnly,
          color: _color,
          compact: true,
          onChanged: (v) => setState(() => _focusOnly = v),
        ),
        if (_showsTodoLink) _todoLinkField(compact: true),
        ]),
      ],
      if (_kind == HabitKind.positive) ...[
        if (_focusOnly) ...[
          const SizedBox(height: 16),
          SectionLabel(context.l10n.focus_duration),
          FocusDurationChips(
            minutes: _focusMinutes,
            onChanged: (v) => setState(() => _focusMinutes = v),
          ),
          if (_focusMinutes > 0) ...[
            const SizedBox(height: 12),
            FocusPomodoroCard(
              enabled: _pomodoro,
              breakMinutes: _breakMinutes,
              onToggle: (v) => setState(() => _pomodoro = v),
              onBreakChanged: (v) => setState(() => _breakMinutes = v),
            ),
          ],
        ],
      ],
      if (_focusTimeHabit) ...[
        const SizedBox(height: 16),
        ..._focusTimerFields(),
      ],
      if (_kind != HabitKind.negative) ...[
        const SizedBox(height: 16),
        SectionLabel(context.l10n.frequency),
        Wrap(
          spacing: 7,
          runSpacing: 7,
          children: [
            for (final option in HabitInterval.values)
              CompactPill(
                label: _intervalLabel(context, option),
                selected: option == _interval,
                onTap: () => setState(() {
                  _interval = option;
                  _frequency = switch (option) {
                    HabitInterval.weekly => 3,
                    HabitInterval.monthly => 10,
                    _ => 1,
                  };
                }),
              ),
          ],
        ),
        if (_interval == HabitInterval.weekly ||
            _interval == HabitInterval.monthly) ...[
          const SizedBox(height: 10),
          CompactStepperRow(
            label: _interval == HabitInterval.weekly
                ? context.l10n.times_per_week('$_frequency')
                : context.l10n.times_per_month('$_frequency'),
            value: _frequency.toDouble(),
            min: 1,
            max: _interval == HabitInterval.weekly ? 6 : 25,
            onChanged: (v) => setState(() => _frequency = v.round()),
          ),
          if (_interval == HabitInterval.monthly) const MonthFixedDayHint(),
        ] else if (_interval == HabitInterval.everyXDays) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              for (final unit in ScheduleUnit.values) ...[
                if (unit != ScheduleUnit.days) const SizedBox(width: 7),
                Expanded(
                  child: CompactPill(
                    label: scheduleUnitLabel(context, unit),
                    selected: unit == _scheduleUnit,
                    expand: true,
                    onTap: () => _pickUnit(unit),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          CompactStepperRow(
            label: scheduleEveryLabel(context, _scheduleEvery, _scheduleUnit),
            value: _scheduleEvery.toDouble(),
            min: scheduleEveryMin(_scheduleUnit).toDouble(),
            max: scheduleEveryMax(_scheduleUnit).toDouble(),
            onChanged: (v) => setState(() => _scheduleEvery = v.round()),
          ),
          const SizedBox(height: 8),
          ScheduleStartRow(
            compact: true,
            start: _startShown,
            onChanged: (day) => setState(() => _scheduleStart = day),
          ),
          const SizedBox(height: 8),
          FlagGroup(children: [
          FromLastDoneToggle(
            value: _fromLastDone,
            color: _color,
            compact: true,
            onChanged: (v) => setState(() => _fromLastDone = v),
          ),
          if (_monthly) MonthWeekdayToggle(
              value: _monthWeekday,
              start: _startShown,
              color: _color,
              compact: true,
              onChanged: (v) => setState(() => _monthWeekday = v),
            ),
          ]),
        ] else if (_interval == HabitInterval.weekdays) ...[
          const SizedBox(height: 12),
          CompactWeekdays(
            selected: _scheduleWeekdays,
            onChanged: (days) => setState(() => _scheduleWeekdays = days),
          ),
          if (_noDays) _NoDaysHint(key: _noDaysKey),
        ],
      ],
      if (_kind != HabitKind.negative && _planning) ...[
        const SizedBox(height: 16),
        SectionLabel(context.l10n.habit_time),
        HabitTimeFields(
          startMinute: _startMinute,
          durationMinutes: _durationMinutes,
          color: _color.shownIn(context),
          compact: true,
          onChanged: (start, duration) => setState(() {
            _startMinute = start;
            _durationMinutes = duration;
          }),
          more: _moreTimes,
          onMore: (times) => setState(() => _moreTimes = times),
        ),
      ],
      const SizedBox(height: 16),
      SectionLabel(context.l10n.reminders),
      for (final reminder in _reminders)
        Padding(
          padding: const EdgeInsets.only(bottom: 7),
          child: CompactReminderRow(
            reminder: reminder,
            followsHabit: _remindersFollowHabit,
            onEdit: () => _editReminder(reminder),
            onDelete: () => setState(() => _reminders.remove(reminder)),
          ),
        ),
      CompactAddButton(label: context.l10n.add_reminder, onTap: _addReminder),
      ..._soundRow(compact: true),
      ..._keepRow(compact: true),
      if (_kind == HabitKind.positive && !_focusOnly) ...[
        const SizedBox(height: 16),
        SectionLabel(context.l10n.checklist),
        CompactSubstepsEditor(
          substeps: _substeps,
          color: _color,
          onChanged: (list) => setState(() => _substeps = list),
        ),
        const SizedBox(height: 10),
        AnyStepsToggle(
          value: _anySteps,
          color: _color,
          compact: true,
          onChanged: (v) => setState(() => _anySteps = v),
          needed: _stepsNeeded,
          total: _substeps.length,
          onNeeded: (n) => setState(() => _stepsNeeded = n),
        ),
      ],
      if (_offersTracking || _offersDifficulty) ...[
        const SizedBox(height: 10),
        FlagGroup(children: [
        if (_offersTracking && !_scale) TrackingToggle(
          value: _tracking,
          color: _color,
          compact: true,
          onChanged: (v) => setState(() => _tracking = v),
        ),
        if (_offersDifficulty) DifficultyPicker(
          value: _difficulty,
          color: _color,
          compact: true,
          onChanged: (v) => setState(() => _difficulty = v),
        ),
        ]),
      ],
      const SizedBox(height: 16),
      SectionLabel(context.l10n.category),
      CompactCategoryPicker(
        selected: _category,
        onSelected: (c) => setState(() => _category = c),
      ),
      const SizedBox(height: 16),
      SectionLabel(context.l10n.icon),
      CompactIconPicker(
        selected: _icon,
        color: _color.shownIn(context),
        photo: _iconPhoto,
        onPhoto: (photo) => setState(() => _iconPhoto = photo),
        onSelected: (icon) => setState(() {
          _icon = icon;
          _iconPhoto = '';
        }),
      ),
      const SizedBox(height: 16),
      SectionLabel(context.l10n.color),
      CompactColorPicker(
        selected: _color,
        onSelected: (c) => setState(() => _color = c),
      ),
      const SizedBox(height: 16),
      SectionLabel(context.l10n.cover_image),
      CompactCover(
        path: _cover,
        clarity: _coverClarity,
        spot: _coverSpot,
        onMoved: (spot) => setState(() => _coverSpot = spot),
        onPick: _pickCover,
        onRemove: () => setState(() => _cover = ''),
      ),
      if (_cover.isNotEmpty) ...[
        CoverClarity(
          value: _coverClarity,
          color: _color,
          onChanged: (value) => setState(() => _coverClarity = value),
        ),
        const SizedBox(height: 10),
        _bareIconToggle(context),
      ],
    ];
  }

  List<Widget> _focusTimerFields() => [
    SectionLabel(context.l10n.focus),
    FocusOnlyToggle(
      compact: context.read<SettingsController>().isMinimalStyle,
      value: _focusOnly,
      color: _color,
      onChanged: (v) => setState(() => _focusOnly = v),
    ),
    const SizedBox(height: 12),
    FocusDurationChips(
      minutes: _focusMinutes,
      onChanged: (v) => setState(() => _focusMinutes = v),
    ),
    if (_focusMinutes > 0) ...[
      const SizedBox(height: 12),
      FocusPomodoroCard(
        enabled: _pomodoro,
        breakMinutes: _breakMinutes,
        onToggle: (v) => setState(() => _pomodoro = v),
        onBreakChanged: (v) => setState(() => _breakMinutes = v),
      ),
    ],
    const SizedBox(height: 8),
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        context.l10n.focus_time_habit_hint,
        style: sheetBodyStyle(context, size: 12.5, color: context.tokens.muted),
      ),
    ),
  ];

  Widget _avoidSinceRow({bool compact = false}) => ScheduleStartRow(
        compact: compact,
        start: _avoidSince ?? AppClock.today(),
        since: true,
        onChanged: (day) => setState(() => _avoidSince = day),
      );

  bool get _linksTodos =>
      !_tracking &&
      switch (_kind) {
        HabitKind.positive => !_focusOnly,
        HabitKind.quantitative =>
          _quantKind != QuantKind.time &&
          _quantKind != QuantKind.scale &&
          !(_quantKind == QuantKind.generic && _healthSteps),
        HabitKind.negative => false,
      };

  bool get _showsTodoLink =>
      _linksTodos &&
      (_todoLink.isNotEmpty || !context.watch<TodoTagsController>().isEmpty);

  Widget _todoLinkField({bool compact = false}) => TodoLinkField(
        link: _todoLink,
        color: _color,
        compact: compact,
        onChanged: (value) => setState(() => _todoLink = value),
      );

  Widget _totalGoalField({bool compact = false}) => TotalGoalField(
        goal: _totalGoal,
        compact: compact,
        unit: _kind == HabitKind.quantitative ? _quantUnit : '',
        label: (value) => goalAmount(
          context,
          kind: _kind,
          time: _quantKind == QuantKind.time,
          unit: _quantUnit,
          value: value,
        ),
        color: _color,
        onChanged: (value) => setState(() => _totalGoal = value),
      );

  bool get _readsBook =>
      _kind == HabitKind.quantitative && _quantKind == QuantKind.reading;

  Widget _bookPagesField({bool compact = false}) => BookPagesField(
        pages: _bookPages,
        unit: _quantUnit,
        compact: compact,
        color: _color,
        onChanged: (value) => setState(() => _bookPages = value),
      );

  String get _quantUnit => _quantKind == QuantKind.time
      ? context.l10n.unit_min_short
      : _unitLabel.text.trim();

  double get _quantStep => switch (_quantKind) {
        QuantKind.water => 50,
        QuantKind.time => 5,
        QuantKind.generic when _healthSteps => 500,
        _ => 1,
      };

  String _intervalLabel(BuildContext context, HabitInterval option) =>
      switch (option) {
        HabitInterval.daily => context.l10n.daily,
        HabitInterval.weekly => context.l10n.weekly,
        HabitInterval.monthly => context.l10n.monthly,
        HabitInterval.weekdays => context.l10n.sched_days,
        HabitInterval.everyXDays => context.l10n.sched_interval,
      };

  Widget _buildClassic(BuildContext context) {
    final title =
        widget.isEditing ? context.l10n.edit_habit : context.l10n.new_habit;
    return Scaffold(
        appBar: AppBar(
          title: Text(title),
          leading: IconButton(
            icon: const Icon(LucideIcons.x),
            onPressed: _close,
          ),
          actions: [
            if (widget.isEditing)
              IconButton(
                icon: Icon(LucideIcons.archive, color: context.tokens.danger),
                onPressed: _confirmDelete,
              ),
            TextButton(
              onPressed: _save,
              child: Text(
                context.l10n.save,
                style:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
              ),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: TopFade(controller: _scroll, child: ListView(
          controller: _scroll,
          padding: context.pagePadding(16, 16, 16, 16),
          children: [
            HabitPreview(
              icon: _icon, photo: _iconPhoto,
              color: _color,
              name: _name.text.trim(),
            ),
            const SizedBox(height: 20),
            SectionLabel(context.l10n.name),
            AppTextField(
              hint: context.l10n.name_hint,
              controller: _name,
              focusNode: _nameFocus,
              autofocus: _copying,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 20),
            SectionLabel(context.l10n.description),
            AppTextField(
              hint: context.l10n.description_hint,
              controller: _description,
            ),
            const SizedBox(height: 20),
            SectionLabel(context.l10n.habit_kind),
            KindSelector(
              kind: _kind,
              locked: _kindLocked,
              onChanged: (kind) => setState(() => _kind = kind),
            ),
            if (_kind == HabitKind.quantitative) ...[
              const SizedBox(height: 12),
              QuantitativeFields(
                quantKind: _quantKind,
                unitController: _unitLabel,
                unitFocus: _unitFocus,
                target: _quantTarget,
                increment: _quantIncrement,
                steps: _healthSteps,
                color: _color,
                onPresetSelected: _applyQuantPreset,
                onSteps: _pickSteps,
                onUnitChanged: () => setState(() {}),
                onTargetChanged: (v) => setState(() => _quantTarget = v),
                onIncrementChanged: (v) => setState(() => _quantIncrement = v),
                showGoal: !_noGoal,
                step: _quantStep,
              ),
              if (!_scale) const SizedBox(height: 12),
              if (!_scale) FlagGroup(children: [
              NoGoalToggle(
                value: _noGoal,
                color: _color,
                onChanged: (v) => setState(() => _noGoal = v),
              ),
              if (!_noGoal) AtMostToggle(
                value: _atMost,
                color: _color,
                onChanged: (v) => setState(() => _atMost = v),
              ),
              if (!_noGoal && _atMost) EmptyIsZeroToggle(
                value: _emptyIsZero,
                color: _color,
                onChanged: (v) => setState(() => _emptyIsZero = v),
              ),
              if (!_noGoal && !_atMost) AnyAmountToggle(
                value: _anyAmount,
                color: _color,
                onChanged: (v) => setState(() => _anyAmount = v),
              ),
              ]),
              if (_quantKind == QuantKind.reading) ...[
                const SizedBox(height: 20),
                SectionLabel(context.l10n.book_cover),
                CoverPicker(
                  path: _bookCover,
                  color: _color,
                  onPick: _pickBookCover,
                  onRemove: () => setState(() => _bookCover = ''),
                ),
                const SizedBox(height: 12),
                _bookPagesField(),
              ],
            ],
            if (_kind == HabitKind.negative) ...[
              const SizedBox(height: 12),
              NegativeHint(color: _color),
              const SizedBox(height: 12),
              _avoidSinceRow(),
              const SizedBox(height: 12),
              CostField(controller: _dailyCost, color: _color),
              const SizedBox(height: 12),
              AvoidExtras(
                trackSpent: _trackSpent,
                cleanGoal: _cleanGoal,
                color: _color,
                onTrackSpent: (v) => setState(() => _trackSpent = v),
                onCleanGoal: (v) => setState(() => _cleanGoal = v),
              ),
            ],
            if (_kind != HabitKind.negative && !_scale) ...[
              const SizedBox(height: 12),
              FlagGroup(children: [
              _totalGoalField(),
              if (_kind == HabitKind.positive) FocusOnlyToggle(
                value: _focusOnly,
                color: _color,
                onChanged: (v) => setState(() => _focusOnly = v),
              ),
              if (_showsTodoLink) _todoLinkField(),
              ]),
            ],
            if (_kind == HabitKind.positive) ...[
              if (_focusOnly) ...[
                const SizedBox(height: 20),
                SectionLabel(context.l10n.focus_duration),
                FocusDurationChips(
                  minutes: _focusMinutes,
                  onChanged: (v) => setState(() => _focusMinutes = v),
                ),
                if (_focusMinutes > 0) ...[
                  const SizedBox(height: 12),
                  FocusPomodoroCard(
                    enabled: _pomodoro,
                    breakMinutes: _breakMinutes,
                    onToggle: (v) => setState(() => _pomodoro = v),
                    onBreakChanged: (v) => setState(() => _breakMinutes = v),
                  ),
                ],
              ],
            ],
            if (_focusTimeHabit) ...[
              const SizedBox(height: 20),
              ..._focusTimerFields(),
            ],
            if (_kind != HabitKind.negative) ...[
              const SizedBox(height: 20),
              SectionLabel(context.l10n.frequency),
              IntervalSelector(
                interval: _interval,
                frequency: _frequency,
                weekdays: _scheduleWeekdays,
                every: _scheduleEvery,
                unit: _scheduleUnit,
                onIntervalChanged: (interval) => setState(() {
                  _interval = interval;
                  _frequency = switch (interval) {
                    HabitInterval.weekly => 3,
                    HabitInterval.monthly => 10,
                    _ => 1,
                  };
                }),
                onFrequencyChanged: (value) =>
                    setState(() => _frequency = value),
                onWeekdaysChanged: (days) =>
                    setState(() => _scheduleWeekdays = days),
                onEveryChanged: (v) => setState(() => _scheduleEvery = v),
                onUnitChanged: _pickUnit,
                start: _startShown,
                onStartChanged: (day) => setState(() => _scheduleStart = day),
              ),
              if (_interval == HabitInterval.everyXDays) ...[
                const SizedBox(height: 8),
                FlagGroup(children: [
                FromLastDoneToggle(
                  value: _fromLastDone,
                  color: _color,
                  onChanged: (v) => setState(() => _fromLastDone = v),
                ),
                if (_monthly) MonthWeekdayToggle(
                    value: _monthWeekday,
                    start: _startShown,
                    color: _color,
                    onChanged: (v) => setState(() => _monthWeekday = v),
                  ),
                ]),
              ],
              if (_noDays) _NoDaysHint(key: _noDaysKey),
            ],
            if (_kind != HabitKind.negative && _planning) ...[
              const SizedBox(height: 20),
              SectionLabel(context.l10n.habit_time),
              HabitTimeFields(
                startMinute: _startMinute,
                durationMinutes: _durationMinutes,
                color: _color.shownIn(context),
                onChanged: (start, duration) => setState(() {
                  _startMinute = start;
                  _durationMinutes = duration;
                }),
                more: _moreTimes,
                onMore: (times) => setState(() => _moreTimes = times),
              ),
            ],
            const SizedBox(height: 20),
            SectionLabel(context.l10n.reminders),
            for (final reminder in _reminders)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ReminderTile(
                  reminder: reminder,
                  followsHabit: _remindersFollowHabit,
                  onEdit: () => _editReminder(reminder),
                  onDelete: () =>
                      setState(() => _reminders.remove(reminder)),
                ),
              ),
            AddReminderButton(onTap: _addReminder),
            ..._soundRow(),
            ..._keepRow(),
            if (_kind == HabitKind.positive && !_focusOnly) ...[
              const SizedBox(height: 20),
              SectionLabel(context.l10n.checklist),
              SubstepsEditor(
                substeps: _substeps,
                color: _color,
                onChanged: (list) => setState(() => _substeps = list),
              ),
              const SizedBox(height: 12),
              AnyStepsToggle(
                value: _anySteps,
                color: _color,
                onChanged: (v) => setState(() => _anySteps = v),
                needed: _stepsNeeded,
                total: _substeps.length,
                onNeeded: (n) => setState(() => _stepsNeeded = n),
              ),
            ],
            if (_offersTracking || _offersDifficulty) ...[
              const SizedBox(height: 12),
              FlagGroup(children: [
              if (_offersTracking && !_scale) TrackingToggle(
                value: _tracking,
                color: _color,
                onChanged: (v) => setState(() => _tracking = v),
              ),
              if (_offersDifficulty) DifficultyPicker(
                value: _difficulty,
                color: _color,
                onChanged: (v) => setState(() => _difficulty = v),
              ),
              ]),
            ],
            const SizedBox(height: 20),
            SectionLabel(context.l10n.category),
            CategoryPicker(
              selected: _category,
              onSelected: (c) => setState(() => _category = c),
            ),
            const SizedBox(height: 20),
            SectionLabel(context.l10n.icon),
            IconPicker(
              selected: _icon,
              color: _color.shownIn(context),
              photo: _iconPhoto,
              onPhoto: (photo) => setState(() => _iconPhoto = photo),
              onSelected: (icon) => setState(() {
                _icon = icon;
                _iconPhoto = '';
              }),
            ),
            const SizedBox(height: 20),
            SectionLabel(context.l10n.color),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: ColorPicker(
                  selected: _color,
                  onSelected: (c) => setState(() => _color = c),
                ),
              ),
            ),
            const SizedBox(height: 20),
            SectionLabel(context.l10n.cover_image),
            CoverPicker(
              path: _cover,
              color: _color,
              clarity: _coverClarity,
              spot: _coverSpot,
              onMoved: (spot) => setState(() => _coverSpot = spot),
              onPick: _pickCover,
              onRemove: () => setState(() => _cover = ''),
            ),
            if (_cover.isNotEmpty) ...[
              CoverClarity(
                value: _coverClarity,
                color: _color,
                onChanged: (value) => setState(() => _coverClarity = value),
              ),
              const SizedBox(height: 10),
              _bareIconToggle(context),
            ],
            const SizedBox(height: 24),
          ],
        )),
    );
  }
}

class _NoDaysHint extends StatelessWidget {
  const _NoDaysHint({super.key});

  @override
  Widget build(BuildContext context) {
    final color = context.tokens.danger;
    return Padding(
      padding: const EdgeInsets.only(top: 10, left: 4),
      child: Row(
        children: [
          Icon(LucideIcons.circleAlert, size: 15, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              context.l10n.pick_one_day,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
