import 'dart:io';
import 'dart:math';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:streak/core/i18n/app_locale.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/utils/amount_format.dart';
import 'package:streak/core/utils/app_dirs.dart';
import 'package:streak/features/habits/data/completion.dart';
import 'package:streak/features/habits/data/completion_ops.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/data/reminder.dart';
import 'package:streak/features/habits/data/streak_milestones.dart';
import 'package:streak/features/habits/data/todo_credit.dart';
import 'package:streak/features/todos/data/todo.dart';
import 'package:streak/services/reminder_schedule.dart';
import 'package:streak/l10n/app_localizations.dart';
import 'package:streak/l10n/app_localizations_en.dart';
import 'package:streak/services/home_widget_service.dart';
import 'package:streak/services/in_app_notifications.dart';
import 'package:streak/services/reminder_sounds.dart';
import 'package:streak/services/todos_widget_service.dart';
import 'package:streak/services/widget_icon_service.dart';
import 'package:streak/services/stopped_reminders.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:uuid/uuid.dart';

typedef LiveReminders = ({Set<int> pending, Set<int> shown});

class NotificationService {
  NotificationService._internal();
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;

  final _plugin = FlutterLocalNotificationsPlugin();
  late final _inApp = InAppNotifications(_plugin);
  static const _channelId = 'habit_reminders';
  static const _channelName = 'Habit Reminders';
  static String get windowsAppId =>
      isPortable ? 'com.streak.app.portable' : 'com.streak.app';

  static const actionDone = 'habit_done';
  static const actionSnooze = 'habit_snooze';
  static const actionAdd = 'habit_add';
  static const actionScale = 'habit_scale_';
  static const actionStopToday = 'habit_stop_today';
  static const actionTodoDone = 'todo_done';
  static const actionMilestonesOff = 'milestones_off';

  static const _amountInput = 'amount';

  static bool takesAmount(Habit habit) =>
      habit.kind == HabitKind.quantitative || habit.effectiveTarget > 1;

  static bool armedToday(String key) {
    if (Platform.isLinux || isPortable) return false;
    final today =
        '${AppClock.today().dayKey} ${DateTime.now().timeZoneOffset.inMinutes}';
    if (LocalStore.setting(key, '') == today) return true;
    LocalStore.writeSetting(key, today);
    return false;
  }

  static const _categoryHabit = 'habit';
  static const _categoryAmount = 'habit_amount';
  static const _categoryNegative = 'habit_negative';
  static const _categoryTodo = 'todo';
  static const _hourlySuffix = '_hourly';

  static String _categoryFor(Habit habit) =>
      habit.kind == HabitKind.negative || habit.isScale || habit.needsFocusSession
      ? _categoryNegative
      : takesAmount(habit)
          ? _categoryAmount
          : _categoryHabit;

  List<DarwinNotificationCategory> _categories(AppLocalizations strings) {
    final done =
        DarwinNotificationAction.plain(actionDone, strings.notif_action_done);
    final snooze = DarwinNotificationAction.plain(
      actionSnooze,
      strings.notif_action_snooze,
    );
    final stop = DarwinNotificationAction.plain(
      actionStopToday,
      strings.notif_action_stop_today,
    );
    final add = DarwinNotificationAction.text(
      actionAdd,
      strings.notif_action_add,
      buttonTitle: strings.notif_action_add,
      placeholder: strings.notif_action_add_hint,
    );
    return [
      DarwinNotificationCategory(_categoryHabit, actions: [done, snooze]),
      DarwinNotificationCategory(_categoryAmount, actions: [done, add, snooze]),
      DarwinNotificationCategory(_categoryNegative, actions: [snooze]),
      DarwinNotificationCategory(
        '$_categoryHabit$_hourlySuffix',
        actions: [done, snooze, stop],
      ),
      DarwinNotificationCategory(
        '$_categoryAmount$_hourlySuffix',
        actions: [done, add, stop],
      ),
      DarwinNotificationCategory(
        '$_categoryNegative$_hourlySuffix',
        actions: [snooze, stop],
      ),
      DarwinNotificationCategory(
        _categoryTodo,
        actions: [
          DarwinNotificationAction.plain(
            actionTodoDone,
            strings.notif_action_done,
          ),
        ],
      ),
    ];
  }

  static void Function(String habitId)? onOpenHabit;
  static void Function([String? todoId])? onOpenTodos;
  static void Function()? onHabitsChanged;
  static void Function()? onTodosChanged;
  static void Function()? onMilestonesOff;

  static Future<void> _milestonesOff() async {
    await LocalStore.writeSetting(StreakMilestones.enabledKey, false);
    onMilestonesOff?.call();
  }

  static const _todoPayload = 'todo:';

  String? pendingHabitId;

  bool _ready = false;
  bool _knownToWindows = false;

  static (String?, String?, String?) _read(NotificationResponse response) {
    final payload = response.payload;
    if (!Platform.isWindows || payload == null) {
      return (payload, response.actionId, response.input);
    }
    final split = payload.indexOf(':');
    final action = split < 0 ? null : payload.substring(0, split);
    if (!NotificationActions.handles(action)) return (payload, null, null);
    final input = response.data[_amountInput];
    return (payload.substring(split + 1), action, input is String ? input : null);
  }

  static String _windowsArguments(String action, Habit habit) =>
      '$action:${habit.id}';

  void _handleResponse(NotificationResponse response) {
    final (id, actionId, input) = _read(response);
    if (actionId == actionMilestonesOff) {
      _milestonesOff();
      return;
    }
    if (id == null || id.isEmpty) return;
    if (id.startsWith(_todoPayload)) {
      if (actionId == actionTodoDone) {
        NotificationActions.apply(actionId!, id).then((_) {
          onTodosChanged?.call();
          onHabitsChanged?.call();
        });
      } else {
        openFromPayload(id);
      }
      return;
    }
    if (NotificationActions.handles(actionId)) {
      NotificationActions.apply(actionId!, id, input, response.id)
          .then((_) => onHabitsChanged?.call());
      return;
    }
    openFromPayload(id);
  }

  static void openFromPayload(String payload) {
    if (payload.startsWith(_todoPayload)) {
      onOpenTodos?.call(payload.substring(_todoPayload.length));
    } else {
      onOpenHabit?.call(payload);
    }
  }

  static tz.Location _localZone(String reported) {
    final names = [if (Platform.isLinux) _linkedZone(), reported];
    for (final name in names.whereType<String>()) {
      try {
        return tz.getLocation(name);
      } catch (_) {}
    }
    return tz.UTC;
  }

  static String? _linkedZone() {
    try {
      final target = Link('/etc/localtime').targetSync();
      final at = target.indexOf('zoneinfo/');
      return at < 0 ? null : target.substring(at + 'zoneinfo/'.length);
    } catch (_) {
      return null;
    }
  }

  Future<void> initialize() async {
    if (_ready) return;

    tz.initializeTimeZones();
    final zone = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(_localZone(zone.identifier));

    const android = AndroidInitializationSettings('ic_stat_notify');
    final darwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
      notificationCategories: _categories(await localizations()),
    );
    final windows = WindowsInitializationSettings(
      appName: 'Streak',
      appUserModelId: windowsAppId,
      guid: 'cfb32a7d-9c06-495b-8afa-df8829d33edc',
      iconPath: [
        File(Platform.resolvedExecutable).parent.path,
        'data',
        'flutter_assets',
        'assets',
        'icon.png',
      ].join(Platform.pathSeparator),
    );
    final linux = LinuxInitializationSettings(
      defaultActionName: 'Open',
      defaultIcon: AssetsLinuxIcon('assets/icon.png'),
      defaultSound: ThemeLinuxSound('message-new-instant'),
    );
    await _plugin.initialize(
      InitializationSettings(
        android: android,
        iOS: darwin,
        macOS: darwin,
        windows: windows,
        linux: linux,
      ),
      onDidReceiveNotificationResponse: _handleResponse,
      onDidReceiveBackgroundNotificationResponse: notificationActionEntrypoint,
    );

    final launch =
        Platform.isLinux ? null : await _plugin.getNotificationAppLaunchDetails();
    final opened = launch?.didNotificationLaunchApp ?? false
        ? launch!.notificationResponse
        : null;
    final (launchId, launchAction, launchInput) =
        opened == null ? (null, null, null) : _read(opened);
    final launchedByAction = NotificationActions.handles(launchAction);
    final launchedToMute = launchAction == actionMilestonesOff;
    if (!launchedByAction && !launchedToMute) pendingHabitId = launchId;

    if (Platform.isAndroid) {
      await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(const AndroidNotificationChannel(
            _channelId,
            _channelName,
            description: 'Reminders to keep your streaks alive',
            importance: Importance.max,
          ));
    }

    if (isPortable) await _plugin.cancelAll();
    if (_keepsPayloads) await _loadPayloads();
    await _repairStore();

    _ready = true;

    if (launchedToMute) await _milestonesOff();
    if (launchedByAction && launchId != null) {
      await NotificationActions.apply(launchAction!, launchId, launchInput);
    }
  }

  Future<void> _repairStore() async {
    try {
      if ((await _pending()).isNotEmpty) return;
    } catch (e) {
      debugPrint('Scheduled notification store unreadable, resetting: $e');
      await cancelAll();
    }
    if (Platform.isAndroid && _expectsReminders()) await _forgetArmed();
  }

  static bool _expectsReminders() {
    final now = DateTime.now();
    return LocalStore.readHabits().values.any((habit) =>
            habit.reminders.isNotEmpty &&
            !habit.isArchived &&
            !habit.isOnVacation) ||
        LocalStore.readTodos().any((todo) =>
            ReminderSchedule.todoFireAt(
              now: now,
              done: todo.done,
              due: todo.due,
              minutes: todo.minutes,
            ) !=
            null);
  }

  static Future<void> _forgetArmed() async {
    await LocalStore.writeSetting('habitRemindersArmedOn', '');
    await LocalStore.writeSetting('todoRemindersArmedOn', '');
  }

  Future<bool> requestNotifications() async {
    if (Platform.isLinux || Platform.isWindows) return true;
    if (Platform.isMacOS) {
      try {
        return await _plugin
                .resolvePlatformSpecificImplementation<
                    MacOSFlutterLocalNotificationsPlugin>()
                ?.requestPermissions(alert: true, badge: true, sound: true) ??
            false;
      } catch (e) {
        debugPrint('Notification permission request failed: $e');
        return false;
      }
    }
    try {
      if (await Permission.notification.isGranted) return true;
      return (await Permission.notification.request()).isGranted;
    } catch (e) {
      debugPrint('Notification permission request failed: $e');
      return false;
    }
  }

  Future<bool> requestPermissions() async {
    if (!await requestNotifications()) return false;
    if (Platform.isAndroid) {
      final exact = await Permission.scheduleExactAlarm.status;
      if (!exact.isGranted) {
        final result = await Permission.scheduleExactAlarm.request();
        if (!result.isGranted) return false;
      }
    }
    return true;
  }

  Future<void> scheduleFor(Habit habit) async {
    if (!_ready) await initialize();
    final paused = habit.isOnVacation && habit.vacationEnd == null;
    if (paused || habit.isArchived) {
      await cancelFor(habit.id);
      return;
    }
    if (_keepsPayloads) await _cancelExcept(habit.id, const {});
    final live = <int>{};
    for (final reminder in habit.reminders) {
      try {
        live.addAll(await _schedule(habit, reminder));
      } catch (e) {
        debugPrint('Scheduling ${habit.name} / ${reminder.id} failed: $e');
      }
    }
    await _cancelExcept(habit.id, live);
  }

  static int get _intervalWindow => _darwin ? 8 : 24;

  static bool get _darwin => Platform.isIOS || Platform.isMacOS;

  Future<Set<int>> _schedule(Habit habit, Reminder reminder) async {
    final strings = await localizations();
    if (reminder.afterMiss) return _scheduleAfterMiss(habit, reminder, strings);
    final body = _bodyFor(habit, reminder, strings);
    if (habit.interval == HabitInterval.everyXDays) {
      return _scheduleOnHabitDays(habit, reminder, body, strings);
    }
    if (reminder.isHourly) {
      return _scheduleHourly(habit, reminder, body, strings);
    }
    return reminder.isInterval
        ? _scheduleInterval(habit, reminder, body, strings)
        : _scheduleWeekly(habit, reminder, body, strings);
  }

  Future<AppLocalizations> localizations() async {
    final tag = LocalStore.setting('locale', '').trim();
    final locale = pickLocale(
      tag.isEmpty ? PlatformDispatcher.instance.locales : [_localeOf(tag)],
    );
    try {
      return await AppLocalizations.delegate.load(locale);
    } catch (_) {
      return AppLocalizationsEn();
    }
  }

  Locale _localeOf(String tag) {
    final parts = tag.split(RegExp('[_-]'));
    return parts.length > 1 ? Locale(parts.first, parts[1]) : Locale(parts.first);
  }

  String _bodyFor(Habit habit, Reminder? reminder, AppLocalizations strings) {
    final message = reminder?.message.trim() ?? '';
    final quotesOff = LocalStore.setting('quoteSource', 0) == 3;
    var body = message.isNotEmpty
        ? message
        : (quotesOff ? '' : _quoteOf(strings));
    final name = LocalStore.setting('profileName', '').trim();
    if (name.isNotEmpty && message.isEmpty && body.isNotEmpty) {
      body = strings.notif_greeting(name) + body;
    }
    final streak = habit.currentStreak;
    if (streak > 0) {
      final line = switch (habit.interval) {
        HabitInterval.weekly => strings.notif_streak_week('$streak'),
        HabitInterval.monthly => strings.notif_streak_month('$streak'),
        _ => strings.notif_streak('$streak'),
      };
      body = '$body\n$line';
    }
    return body;
  }

  String _comebackBody(
      Habit habit, Reminder reminder, ComebackTone tone, AppLocalizations strings) {
    final message = reminder.message.trim();
    var body = message.isNotEmpty
        ? message
        : switch (tone) {
            ComebackTone.gentle => strings.notif_comeback,
            ComebackTone.chance => strings.notif_comeback_chance,
            ComebackTone.hard => strings.notif_comeback_hard,
            ComebackTone.avoid => strings.notif_comeback_avoid,
          };
    final name = LocalStore.setting('profileName', '').trim();
    if (name.isNotEmpty && message.isEmpty) {
      body = strings.notif_greeting(name) + body;
    }
    return body;
  }

  Future<Set<int>> _scheduleAfterMiss(
      Habit habit, Reminder reminder, AppLocalizations strings) async {
    final ids = <int>{};
    if (!habit.canFollowMisses || habit.isOnVacation) return ids;
    final followsHabit = habit.kind != HabitKind.negative &&
        habit.interval == HabitInterval.everyXDays;
    final now = tz.TZDateTime.now(tz.local);
    final today = AppClock.today();
    final days = <DateTime>[today];
    for (var step = 1; step <= ReminderSchedule.habitDaysHorizon; step++) {
      final day = today.addDays(step);
      if (habit.countsOn(day)) {
        days.add(day);
        break;
      }
    }
    for (final (slot, day) in days.indexed) {
      if (!followsHabit && !reminder.days.contains(day.weekday)) continue;
      final tone = habit.comebackOn(day);
      if (tone == null) continue;
      final at = tz.TZDateTime(
        tz.local,
        day.year,
        day.month,
        day.day,
        reminder.hour,
        reminder.minute,
      );
      if (!at.isAfter(now)) continue;
      final id = _notificationId(habit, reminder.id, slot);
      final body = _comebackBody(habit, reminder, tone, strings);
      ids.add(id);
      await _zonedSchedule(
        id,
        habit.name,
        body,
        at,
        await _details(habit, body, strings, reminder: reminder),
        payload: habit.id,
      );
    }
    return ids;
  }

  static final _random = Random();

  String _quoteOf(AppLocalizations strings) {
    final quotes = [
      strings.notif_quote_1,
      strings.notif_quote_2,
      strings.notif_quote_3,
      strings.notif_quote_4,
      strings.notif_quote_5,
      strings.notif_quote_6,
      strings.notif_quote_7,
      strings.notif_quote_8,
      strings.notif_quote_9,
      strings.notif_quote_10,
      strings.notif_quote_11,
      strings.notif_quote_12,
      strings.notif_quote_13,
      strings.notif_quote_14,
      strings.notif_quote_15,
    ];
    return quotes[_random.nextInt(quotes.length)];
  }

  bool _quietToday(Habit habit) =>
      StoppedReminders.has(habit.id) || _silencedOn(habit, AppClock.now());

  bool _silencedOn(Habit habit, DateTime day) =>
      LocalStore.setting('quietWhenDone', true) &&
      habit.silencesRemindersOn(day);

  Future<void> stopToday(Habit habit) async {
    StoppedReminders.add(habit.id);
    await scheduleFor(habit);
    await dismissShown(habit);
  }

  tz.TZDateTime _firstMoment(Habit habit) {
    final now = tz.TZDateTime.now(tz.local);
    final back = habit.vacationEnd;
    if (back == null && !_quietToday(habit)) return now;
    var day = (back ?? AppClock.today()).addDays(1);
    for (var i = 0; i < 62 && _silencedOn(habit, day); i++) {
      day = day.addDays(1);
    }
    final next = tz.TZDateTime(
      tz.local,
      day.year,
      day.month,
      day.day,
      AppClock.cutoffHour,
    );
    return next.isAfter(now) ? next : now;
  }

  Future<void> dismissShown(Habit habit) async {
    if (!Platform.isAndroid || !_quietToday(habit)) return;
    try {
      final shown = await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.getActiveNotifications();
      final mine = _idsOf(habit);
      final ids = [
        for (final notification in shown ?? const <ActiveNotification>[])
          if (mine.contains(notification.id)) notification.id!,
      ];
      if (ids.isEmpty) return;
      await const MethodChannel('streak/app_icon')
          .invokeMethod('dismissNotifications', {'ids': ids});
    } catch (e) {
      debugPrint('Could not dismiss the reminders of ${habit.name}: $e');
    }
  }

  Set<int> _idsOf(Habit habit) => {
        for (final reminder in habit.reminders) ...{
          for (var slot = 0; slot < ReminderSchedule.slotsPerReminder; slot++)
            for (var week = 1; week <= ReminderSchedule.quietWeeks; week++)
              ReminderSchedule.quietId(
                _notificationId(habit, reminder.id, slot),
                week,
              ),
        },
        _snoozeId(habit.id),
      };

  Future<Set<int>> _scheduleHourly(Habit habit, Reminder reminder, String body,
      AppLocalizations strings) async {
    final ids = <int>{};
    final daily = reminder.days.length == 7 &&
        Iterable<int>.generate(7, (i) => i + 1).every(habit.ringsOnWeekday);
    final days = daily
        ? const [1]
        : [for (final day in reminder.days) if (habit.ringsOnWeekday(day)) day];
    final cap = ReminderSchedule.hourlyCap(days.length);
    final slots = ReminderSchedule.hourlySlots(
      hour: reminder.hour,
      minute: reminder.minute,
      everyMinutes: reminder.everyMinutes,
      until: reminder.untilMinute,
      cap: cap,
    );
    final now = tz.TZDateTime.now(tz.local);
    final from = _firstMoment(habit);

    for (final (index, day) in days.indexed) {
      for (var slot = 0; slot < slots.length; slot++) {
        final next = daily
            ? ReminderSchedule.nextDaily(
                now: now,
                hour: slots[slot] ~/ 60,
                minute: slots[slot] % 60,
              )
            : ReminderSchedule.nextWeekly(
                now: now,
                weekday: day,
                hour: slots[slot] ~/ 60,
                minute: slots[slot] % 60,
              );
        ids.addAll(await _scheduleRepeating(
          _notificationId(habit, reminder.id, index * cap + slot),
          habit,
          body,
          strings,
          next,
          from,
          daily: daily,
          reminder: reminder,
        ));
      }
    }
    return ids;
  }

  Future<Set<int>> _scheduleWeekly(Habit habit, Reminder reminder, String body,
      AppLocalizations strings) async {
    final ids = <int>{};
    final now = tz.TZDateTime.now(tz.local);
    final from = _firstMoment(habit);
    final daily = _repeatsDaily(habit, reminder);
    for (final day in daily ? const [1] : reminder.days) {
      if (!habit.ringsOnWeekday(day)) continue;
      final next = daily
          ? ReminderSchedule.nextDaily(
              now: now,
              hour: reminder.hour,
              minute: reminder.minute,
            )
          : ReminderSchedule.nextWeekly(
              now: now,
              weekday: day,
              hour: reminder.hour,
              minute: reminder.minute,
            );
      ids.addAll(await _scheduleRepeating(
        _notificationId(habit, reminder.id, day),
        habit,
        body,
        strings,
        next,
        from,
        daily: daily,
      ));
    }
    return ids;
  }

  bool _repeatsDaily(Habit habit, Reminder reminder) =>
      _darwin &&
      reminder.days.length == 7 &&
      Iterable<int>.generate(7, (i) => i + 1).every(habit.ringsOnWeekday);

  Future<Set<int>> _scheduleRepeating(
    int id,
    Habit habit,
    String body,
    AppLocalizations strings,
    DateTime next,
    tz.TZDateTime from, {
    bool daily = false,
    Reminder? reminder,
  }) async {
    final when = tz.TZDateTime.from(next, tz.local);
    if (Platform.isWindows && !isPortable && !when.isBefore(from)) {
      final details = await _details(habit, body, strings, reminder: reminder);
      final ids = <int>{};
      for (var turn = 1; turn <= (daily ? 14 : 8); turn++) {
        final turnId = ReminderSchedule.quietId(id, turn);
        ids.add(turnId);
        await _zonedSchedule(
          turnId,
          habit.name,
          body,
          tz.TZDateTime.from(
            DateTime(
              next.year,
              next.month,
              next.day + (daily ? 1 : 7) * (turn - 1),
              next.hour,
              next.minute,
            ),
            tz.local,
          ),
          details,
          payload: habit.id,
        );
      }
      return ids;
    }
    if (!when.isBefore(from)) {
      await _zonedSchedule(
        id,
        habit.name,
        body,
        when,
        await _details(habit, body, strings, reminder: reminder),
        payload: habit.id,
        matchDateTimeComponents: daily
            ? DateTimeComponents.time
            : DateTimeComponents.dayOfWeekAndTime,
      );
      return {id};
    }
    final ids = <int>{};
    var week = 0;
    for (var turn = 1; week < ReminderSchedule.quietWeeks && turn <= 70; turn++) {
      final at = tz.TZDateTime.from(
        DateTime(
          next.year,
          next.month,
          next.day + (daily ? 1 : 7) * turn,
          next.hour,
          next.minute,
        ),
        tz.local,
      );
      if (at.isBefore(from)) continue;
      week++;
      final quietId = ReminderSchedule.quietId(id, week);
      ids.add(quietId);
      await _zonedSchedule(
        quietId,
        habit.name,
        body,
        at,
        await _details(habit, body, strings, reminder: reminder),
        payload: habit.id,
      );
    }
    return ids;
  }

  Future<Set<int>> _scheduleOnHabitDays(Habit habit, Reminder reminder,
      String body, AppLocalizations strings) async {
    final slots = reminder.isHourly
        ? ReminderSchedule.hourlySlots(
            hour: reminder.hour,
            minute: reminder.minute,
            everyMinutes: reminder.everyMinutes,
            until: reminder.untilMinute,
          )
        : [reminder.hour * 60 + reminder.minute];
    final moments = ReminderSchedule.onHabitDays(
      from: _firstMoment(habit),
      due: (day) => !habit.isOffDay(day),
      slots: slots,
      limit: _darwin ? 8 : ReminderSchedule.slotsPerReminder,
    );
    final ids = <int>{};
    for (final (index, at) in moments.indexed) {
      final id = _notificationId(habit, reminder.id, index);
      ids.add(id);
      await _zonedSchedule(
        id,
        habit.name,
        body,
        tz.TZDateTime.from(at, tz.local),
        await _details(habit, body, strings, reminder: reminder),
        payload: habit.id,
      );
    }
    return ids;
  }

  Future<Set<int>> _scheduleInterval(Habit habit, Reminder reminder, String body,
      AppLocalizations strings) async {
    final every = reminder.everyDays;
    final now = tz.TZDateTime.now(tz.local);
    final todayEpoch = DateTime(now.year, now.month, now.day).epochDay;
    final anchor = reminder.anchorEpochDay ?? todayEpoch;

    final phase = ((todayEpoch - anchor) % every + every) % every;
    var first = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      reminder.hour,
      reminder.minute,
    );
    tz.TZDateTime later(int days) => tz.TZDateTime(
          tz.local,
          first.year,
          first.month,
          first.day + days,
          reminder.hour,
          reminder.minute,
        );
    if (phase != 0) {
      first = later(every - phase);
    } else if (first.isBefore(now)) {
      first = later(every);
    }

    final from = _firstMoment(habit);
    final ids = <int>{};
    for (var i = 0; i < _intervalWindow; i++) {
      final when = later(every * i);
      if (when.isBefore(from)) continue;
      if (!habit.ringsOnWeekday(when.weekday)) continue;
      final id = _notificationId(habit, reminder.id, i);
      ids.add(id);
      await _zonedSchedule(
        id,
        habit.name,
        body,
        when,
        await _details(habit, body, strings),
        payload: habit.id,
      );
    }
    return ids;
  }

  static final _windowsSound =
      WindowsNotificationAudio.preset(sound: WindowsNotificationSound.reminder);

  Future<List<WindowsImage>> _windowsLogo(Habit? habit) async {
    if (habit == null) return const [];
    final logo =
        await WidgetIconService.badge(
          habit.icon,
          habit.color.toARGB32(),
          photo: habit.iconPhoto,
        );
    if (logo == null) return const [];
    return [
      WindowsImage(
        Uri.file(logo, windows: true),
        altText: habit.name,
        placement: WindowsImagePlacement.appLogoOverride,
        crop: WindowsImageCrop.circle,
      ),
    ];
  }

  Future<WindowsNotificationDetails?> _windowsDetails(
    Habit habit,
    AppLocalizations strings, {
    bool hourly = false,
  }) async {
    if (!Platform.isWindows) return null;
    final amount =
        takesAmount(habit) && !habit.isScale && !habit.needsFocusSession;
    return WindowsNotificationDetails(
      audio: _windowsSound,
      images: await _windowsLogo(habit),
      inputs: [
        if (amount)
          WindowsTextInput(
            id: _amountInput,
            placeHolderContent: strings.notif_action_add_hint,
          ),
      ],
      actions: habit.isScale
          ? [
              for (final (level, label) in [
                (1, strings.scale_1),
                (2, strings.scale_2),
                (3, strings.scale_3),
                (4, strings.scale_4),
                (5, strings.scale_5),
              ])
                WindowsAction(
                  content: label,
                  arguments: _windowsArguments('$actionScale$level', habit),
                ),
            ]
          : [
        if (habit.kind != HabitKind.negative && !habit.needsFocusSession)
          WindowsAction(
            content: strings.notif_action_done,
            arguments: _windowsArguments(actionDone, habit),
          ),
        if (amount)
          WindowsAction(
            content: strings.notif_action_add,
            arguments: _windowsArguments(actionAdd, habit),
            inputId: _amountInput,
          ),
        WindowsAction(
          content: strings.notif_action_snooze,
          arguments: _windowsArguments(actionSnooze, habit),
        ),
        if (hourly)
          WindowsAction(
            content: strings.notif_action_stop_today,
            arguments: _windowsArguments(actionStopToday, habit),
          ),
      ],
    );
  }

  static const _soundChannelPrefix = 'habit_sound_';

  static String _soundChannelId(String uri) =>
      '$_soundChannelPrefix${uri.replaceAll(RegExp('[^A-Za-z0-9]'), '_')}';

  Future<String?> _soundOf(Habit habit) async {
    if (!Platform.isAndroid || habit.soundUri.isEmpty) return null;
    return ReminderSounds.resolve(habit.soundUri, habit.soundName);
  }

  Future<void> dropUnusedSoundChannels(Iterable<Habit> habits) async {
    if (!Platform.isAndroid) return;
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return;
    final used = {
      for (final habit in habits)
        if (habit.soundUri.isNotEmpty) _soundChannelId(habit.soundUri),
    };
    for (final channel in await android.getNotificationChannels() ?? const []) {
      if (channel.id.startsWith(_soundChannelPrefix) &&
          !used.contains(channel.id)) {
        await android.deleteNotificationChannel(channel.id);
      }
    }
  }

  Future<NotificationDetails> _details(
    Habit habit,
    String body,
    AppLocalizations strings, {
    Reminder? reminder,
  }) async {
    final sound = await _soundOf(habit);
    final own = sound != null;
    final hourly = reminder?.isHourly ?? false;
    final adds =
        takesAmount(habit) && !habit.isScale && !habit.needsFocusSession;
    final category = '${_categoryFor(habit)}${hourly ? _hourlySuffix : ''}';
    return NotificationDetails(
        windows: await _windowsDetails(habit, strings, hourly: hourly),
        android: AndroidNotificationDetails(
          own ? _soundChannelId(habit.soundUri) : _channelId,
          own ? '$_channelName \u00b7 ${habit.soundName}' : _channelName,
          channelDescription: 'Reminders to keep your streaks alive',
          sound: own ? UriAndroidNotificationSound(sound) : null,
          importance: Importance.high,
          priority: Priority.high,
          color: habit.color,
          playSound: true,
          icon: 'ic_stat_notify',
          styleInformation: BigTextStyleInformation(body),
          largeIcon: const DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
          timeoutAfter: reminder != null && reminder.isHourly
              ? reminder.everyMinutes * Duration.millisecondsPerMinute
              : null,
          actions: [
            if (habit.kind != HabitKind.negative &&
                !habit.isScale &&
                !habit.needsFocusSession)
              AndroidNotificationAction(
                actionDone,
                strings.notif_action_done,
                showsUserInterface: false,
                cancelNotification: true,
              ),
            if (adds)
              AndroidNotificationAction(
                actionAdd,
                strings.notif_action_add,
                showsUserInterface: false,
                cancelNotification: true,
                inputs: [
                  AndroidNotificationActionInput(
                    label: strings.notif_action_add_hint,
                  ),
                ],
              ),
            if (!hourly || !adds)
            AndroidNotificationAction(
              actionSnooze,
              strings.notif_action_snooze,
              showsUserInterface: false,
              cancelNotification: true,
            ),
            if (hourly)
              AndroidNotificationAction(
                actionStopToday,
                strings.notif_action_stop_today,
                showsUserInterface: false,
                cancelNotification: true,
              ),
          ],
        ),
        iOS: DarwinNotificationDetails(
          categoryIdentifier: category,
          threadIdentifier: habit.id,
        ),
        macOS: DarwinNotificationDetails(
          categoryIdentifier: category,
          threadIdentifier: habit.id,
        ),
      );
  }

  Future<void> snooze(Habit habit, [int? notificationId]) async {
    if (!_ready) await initialize();
    final reminder = habit.reminders
            .where((reminder) =>
                notificationId != null &&
                ReminderSchedule.sameReminder(
                  notificationId,
                  _notificationId(habit, reminder.id, 0),
                ))
            .firstOrNull ??
        habit.reminders.firstOrNull;
    final strings = await localizations();
    final body = _bodyFor(habit, reminder, strings);
    final minutes = reminder?.snoozeMinutes ?? Reminder.defaultSnoozeMinutes;
    await _zonedSchedule(
      _snoozeId(habit.id),
      habit.name,
      body,
      tz.TZDateTime.now(tz.local).add(Duration(minutes: minutes)),
      await _details(habit, body, strings, reminder: reminder),
      payload: habit.id,
    );
  }

  Future<void> showMilestone(Habit habit, int days) async {
    if (!_ready) await initialize();
    try {
      final strings = await localizations();
      await _plugin.show(
        -1000001 - (habit.id.hashCode.abs() % 1000000),
        habit.name,
        strings.streak_milestone(days),
        NotificationDetails(
          android: AndroidNotificationDetails(
            'streak_milestones',
            'Streak milestones',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
            color: habit.color,
            icon: 'ic_stat_notify',
            actions: [
              AndroidNotificationAction(
                actionMilestonesOff,
                strings.notif_action_milestones_off,
                showsUserInterface: true,
                cancelNotification: true,
              ),
            ],
          ),
          windows: Platform.isWindows
              ? WindowsNotificationDetails(images: await _windowsLogo(habit))
              : null,
        ),
        payload: habit.id,
      );
    } catch (e) {
      debugPrint('Milestone notice failed: $e');
    }
  }

  static const _focusEndId = -987654;

  Future<void> scheduleFocusEnd({
    required String title,
    required String body,
    required Duration after,
  }) async {
    if (!_ready) await initialize();
    await _cancel(_focusEndId);
    if (after.inSeconds <= 0) return;
    try {
      await _zonedSchedule(
        _focusEndId,
        title,
        body,
        tz.TZDateTime.now(tz.local).add(after),
        const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: 'Reminders to keep your streaks alive',
            importance: Importance.max,
            priority: Priority.high,
          ),
        ),
      );
    } catch (_) {}
  }

  Future<void> showFocusEnd({
    required String title,
    required String body,
    String habitId = '',
  }) async {
    if (!_ready) await initialize();
    try {
      final details = Platform.isWindows
          ? NotificationDetails(
              windows: WindowsNotificationDetails(
                audio: _windowsSound,
                images: await _windowsLogo(LocalStore.habit(habitId)),
              ),
            )
          : null;
      await _plugin.show(_focusEndId, title, body, details);
    } catch (e) {
      debugPrint('Focus end notice failed: $e');
    }
  }

  Future<void> cancelFocusEnd() async {
    try {
      await _cancel(_focusEndId);
    } catch (_) {}
  }

  int _snoozeId(String habitId) => -(habitId.hashCode.abs() % 1000000) - 1;

  Future<void> confirm(Habit habit, String text, int id) async {
    if (!Platform.isAndroid) return;
    await _plugin.show(
      id,
      habit.name,
      text,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          importance: Importance.low,
          priority: Priority.low,
          playSound: false,
          onlyAlertOnce: true,
          color: habit.color,
          icon: 'ic_stat_notify',
          timeoutAfter: 4000,
        ),
      ),
      payload: habit.id,
    );
  }

  Future<void> scheduleTodo(Todo todo, {LiveReminders? live}) async {
    try {
      await _scheduleTodo(todo, live);
    } catch (e) {
      debugPrint('Scheduling to-do ${todo.id} failed: $e');
    }
  }

  Future<void> _scheduleTodo(Todo todo, LiveReminders? live) async {
    if (!_ready) await initialize();
    final id = ReminderSchedule.todoNotificationId(todo.id);
    final early = ReminderSchedule.todoEarlyId(todo.id);

    final now = DateTime.now();
    final at = ReminderSchedule.todoFireAt(
      now: now,
      done: todo.done,
      due: todo.due,
      minutes: todo.minutes,
    );
    final before = todo.remindBefore;
    final soon = at == null || before == null || before <= 0
        ? null
        : at.subtract(Duration(minutes: before));
    final warns = soon != null && soon.isAfter(now);
    await _cancelMany([
      for (final (old, renewed) in [(id, at != null), (early, warns)])
        if (live == null ||
            live.shown.contains(old) ||
            (!renewed && live.pending.contains(old)))
          old,
    ]);
    if (at == null) return;

    final strings = await localizations();
    final details = NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: 'Reminders to keep your streaks alive',
          importance: Importance.high,
          priority: Priority.high,
          styleInformation: BigTextStyleInformation(todo.body),
          actions: [
            AndroidNotificationAction(
              actionTodoDone,
              strings.notif_action_done,
              showsUserInterface: false,
              cancelNotification: true,
            ),
          ],
        ),
        iOS: const DarwinNotificationDetails(categoryIdentifier: _categoryTodo),
        macOS: const DarwinNotificationDetails(categoryIdentifier: _categoryTodo),
        windows: Platform.isWindows
            ? WindowsNotificationDetails(
                audio: _windowsSound,
                actions: [
                  WindowsAction(
                    content: strings.notif_action_done,
                    arguments: '$actionTodoDone:$_todoPayload${todo.id}',
                  ),
                ],
              )
            : null,
      );
    final payload = '$_todoPayload${todo.id}';
    if (warns) {
      await _zonedSchedule(
        early,
        todo.title,
        strings.todo_due_in(formatMinutes(before!.toDouble())),
        tz.TZDateTime.from(soon, tz.local),
        details,
        payload: payload,
      );
    }
    await _zonedSchedule(
      id,
      todo.title,
      todo.body.isEmpty ? strings.todos : todo.body,
      tz.TZDateTime.from(at, tz.local),
      details,
      payload: payload,
    );
  }

  Future<void> cancelTodo(String todoId) async {
    try {
      if (!_ready) await initialize();
      await _cancelMany([
        ReminderSchedule.todoNotificationId(todoId),
        ReminderSchedule.todoEarlyId(todoId),
      ]);
    } catch (e) {
      debugPrint('Cancelling to-do $todoId failed: $e');
    }
  }

  Future<void> rescheduleTodos(List<Todo> todos) async {
    final live = await _live();
    for (final todo in todos.toList()) {
      await scheduleTodo(todo, live: live);
    }
  }

  Future<LiveReminders?> _live() async {
    if (!Platform.isAndroid) return null;
    try {
      if (!_ready) await initialize();
      return (
        pending: {for (final n in await _pending()) n.id},
        shown: {for (final n in await _plugin.getActiveNotifications()) ?n.id},
      );
    } catch (e) {
      return null;
    }
  }

  Future<void> cancelFor(String habitId) async {
    if (!_ready) await initialize();
    await _cancelExcept(habitId, const {});
  }

  Future<void> cancelOrphans(Set<String> liveHabitIds) async {
    if (!_ready) await initialize();
    final orphans = <int>[];
    for (final n in await _pending()) {
      final payload = n.payload;
      if (payload == null || payload.isEmpty) continue;
      if (payload.startsWith(_todoPayload)) continue;
      if (!liveHabitIds.contains(payload)) orphans.add(n.id);
    }
    await _cancelMany(orphans);
  }

  Future<void> cancelAll() async {
    if (_queuesInApp) _inApp.cancelAll();
    if (_keepsPayloads) {
      await _sweep(all: true);
    } else {
      await _plugin.cancelAll();
    }
    if (_keepsPayloads) {
      _payloads.clear();
      await _savePayloads();
    }
  }

  Future<void> _cancelExcept(String habitId, Set<int> keep) async {
    if (_keepsPayloads) {
      await _cancelMany([
        for (final MapEntry(:key, :value) in _payloads.entries)
          if (value == habitId && !keep.contains(int.parse(key))) int.parse(key),
      ]);
      return;
    }
    final pending = await _pending();
    for (final n in pending) {
      if (n.payload == habitId && !keep.contains(n.id)) {
        await _cancel(n.id);
      }
    }
  }

  Future<void> _zonedSchedule(
    int id,
    String title,
    String body,
    tz.TZDateTime when,
    NotificationDetails details, {
    String? payload,
    DateTimeComponents? matchDateTimeComponents,
  }) async {
    if (_queuesInApp) {
      _inApp.schedule(
        id: id,
        title: title,
        body: body,
        when: when,
        details: details,
        payload: payload,
        repeatDays: switch (matchDateTimeComponents) {
          null => 0,
          DateTimeComponents.time => 1,
          _ => 7,
        },
      );
      return;
    }
    if (Platform.isWindows) await _introduceToWindows();
    if (_keepsPayloads) {
      final soon = tz.TZDateTime.now(tz.local).add(const Duration(seconds: 5));
      if (when.isBefore(soon)) return;
      if (_payloads.containsKey('$id')) await _cancelMany([id]);
    }
    await _plugin.zonedSchedule(
      id,
      title,
      body,
      when,
      details,
      payload: payload,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      matchDateTimeComponents: matchDateTimeComponents,
    );
    if (_keepsPayloads) {
      _payloads['$id'] = payload ?? '';
      await _savePayloads();
    }
  }

  static const _toasts = MethodChannel('streak/toasts');

  Future<List<int>?> _sweep({List<int> drop = const [], bool all = false}) async {
    try {
      return await _toasts.invokeListMethod<int>('sweep', {
        'drop': drop,
        'all': all,
        'aumid': windowsAppId,
      });
    } on PlatformException catch (e) {
      debugPrint('Toast sweep failed: $e');
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<void> _cancelMany(List<int> ids) async {
    if (!_keepsPayloads) {
      for (final id in ids) {
        await _cancel(id);
      }
      return;
    }
    final known = [
      for (final id in ids)
        if (_payloads.remove('$id') != null) id,
    ];
    if (known.isEmpty) return;
    await _savePayloads();
    await _sweep(drop: known);
  }

  static const _payloadsKey = 'windowsReminderPayloads';

  final _payloads = <String, String>{};

  bool get _keepsPayloads => Platform.isWindows && !isPortable;

  Future<void> _loadPayloads() async {
    if (LocalStore.setting<Object?>(_payloadsKey, null) == null ||
        !LocalStore.setting('windowsToastsSwept', false)) {
      _payloads.clear();
      await _sweep(all: true);
      await _savePayloads();
      await LocalStore.writeSetting('windowsToastsSwept', true);
      await _forgetArmed();
      return;
    }
    for (final MapEntry(:key, :value) in LocalStore.settingMap(_payloadsKey).entries) {
      if (value is String) _payloads[key] = value;
    }
  }

  Future<void> _savePayloads() =>
      LocalStore.writeSetting(_payloadsKey, Map<String, String>.of(_payloads));

  static const _windowsReadyId = -987653;

  Future<void> _introduceToWindows() async {
    if (_knownToWindows || LocalStore.setting('windowsToastsReady', false)) return;
    _knownToWindows = true;
    try {
      final strings = await localizations();
      await _plugin.show(
        _windowsReadyId,
        strings.reminders_ready_title,
        strings.reminders_ready_body,
        NotificationDetails(
          windows: WindowsNotificationDetails(images: await _windowsLogo(null)),
        ),
      );
      await LocalStore.writeSetting('windowsToastsReady', true);
    } catch (e) {
      _knownToWindows = false;
      debugPrint('Could not introduce Streak to Windows: $e');
    }
  }

  bool get _queuesInApp => Platform.isLinux || isPortable;

  Future<void> _cancel(int id) async {
    if (_keepsPayloads) return _cancelMany([id]);
    if (_queuesInApp) _inApp.cancel(id);
    await _plugin.cancel(id);
  }

  Future<List<PendingNotificationRequest>> _pending() async {
    if (_queuesInApp) return _inApp.pending;
    if (!_keepsPayloads) return _plugin.pendingNotificationRequests();
    final live = await _sweep();
    if (live == null) {
      return [
        for (final MapEntry(:key, :value) in _payloads.entries)
          PendingNotificationRequest(int.parse(key), null, null, value),
      ];
    }
    final ids = {for (final id in live) '$id'};
    final before = _payloads.length;
    _payloads.removeWhere((id, _) => !ids.contains(id));
    if (_payloads.length != before) await _savePayloads();
    return [
      for (final id in live) PendingNotificationRequest(id, null, null, _payloads['$id']),
    ];
  }

  int _notificationId(Habit habit, String reminderId, int slot) =>
      ReminderSchedule.notificationId(
        habit.id,
        reminderId,
        slot,
        siblings: [for (final reminder in habit.reminders) reminder.id],
      );
}

class NotificationActions {
  const NotificationActions._();

  static bool handles(String? actionId) =>
      actionId == NotificationService.actionDone ||
      actionId == NotificationService.actionSnooze ||
      actionId == NotificationService.actionStopToday ||
      actionId == NotificationService.actionAdd ||
      actionId == NotificationService.actionTodoDone ||
      (actionId?.startsWith(NotificationService.actionScale) ?? false);

  static Future<void> apply(
    String actionId,
    String habitId, [
    String? input,
    int? notificationId,
  ]) async {
    try {
      await LocalStore.init();
      AppClock.cutoffHour = LocalStore.setting('dayCutoff', 0);
      Habit.secondChances = LocalStore.setting('secondChances', true);
      Habit.weekStart = LocalStore.setting('weekStart', 1);
      Habit.weighDifficulty = LocalStore.setting('difficultyOption', false);
      if (actionId == NotificationService.actionTodoDone) {
        await _finishTodo(habitId);
        return;
      }
      await LocalStore.reloadHabits();
      final habits = LocalStore.readHabits();
      final habit = habits[habitId];
      if (habit == null || habit.isArchived) {
        await NotificationService().cancelFor(habitId);
        return;
      }

      if (actionId == NotificationService.actionSnooze) {
        await NotificationService().snooze(habit, notificationId);
        return;
      }
      if (actionId == NotificationService.actionStopToday) {
        await NotificationService().stopToday(habit);
        return;
      }

      final today = AppClock.today();
      final text = input?.trim() ?? '';
      final amount =
          habit.isTimeAmount ? clockMinutes(text) : double.tryParse(text);

      final Map<String, Completion> completions;
      final level = actionId.startsWith(NotificationService.actionScale)
          ? int.tryParse(
              actionId.substring(NotificationService.actionScale.length),
            )
          : null;
      if (level != null) {
        if (!habit.isScale) return;
        final current = habit.completions[today.dayKey]?.count ?? 0;
        completions = CompletionOps.addProgress(
          habit,
          today,
          level.clamp(1, 5) - current,
        );
      } else if (actionId == NotificationService.actionAdd) {
        if (amount == null || amount <= 0 || habit.needsFocusSession) return;
        completions = CompletionOps.addProgress(habit, today, amount);
      } else if (habit.isCompletedOn(today)) {
        return;
      } else if (habit.blocksManualCheck(today)) {
        return;
      } else if (NotificationService.takesAmount(habit)) {
        completions =
            CompletionOps.addProgress(habit, today, habit.incrementAmount);
      } else {
        completions = CompletionOps.toggle(habit, today);
      }
      final updated = habit.copyWith(completions: completions);

      if (actionId == NotificationService.actionAdd && notificationId != null) {
        final done = completions[today.dayKey]?.count ?? 0;
        final goal = updated.effectiveTarget;
        await NotificationService().confirm(
          updated,
          goal > 0
              ? '${updated.amountText(done)} / ${updated.amountText(goal)}'
              : updated.amountText(done),
          notificationId,
        );
      }

      await LocalStore.writeHabit(updated);
      habits[habitId] = updated;
      if (habit.fromLastDone ||
          habit.followsMisses ||
          habit.silencesRemindersOn(today) !=
              updated.silencesRemindersOn(today)) {
        await NotificationService().scheduleFor(updated);
      }
      await HomeWidgetService.sync(habits, renderIcons: false);
    } catch (e) {
      debugPrint('Notification action failed: $e');
    }
  }

  static Future<void> _finishTodo(String payload) async {
    if (!payload.startsWith(NotificationService._todoPayload)) return;
    await LocalStore.reloadTodos();
    final id = payload.substring(NotificationService._todoPayload.length);
    final todos = LocalStore.readTodos();
    final index = todos.indexWhere((todo) => todo.id == id);
    if (index == -1 || todos[index].done || todos[index].blocksManualCheck) {
      return;
    }
    if (todos[index].repeats) {
      final next = todos[index].nextTime(AppClock.today());
      final record = todos[index].doneRecord(const Uuid().v4(), DateTime.now());
      todos[index] = next;
      todos.add(record);
      await LocalStore.writeTodo(next);
      await LocalStore.writeTodo(record);
      await NotificationService().scheduleTodo(next);
      await TodosWidgetService.sync(todos);
      await _creditTodo(todos, null, record);
      return;
    }
    final before = todos[index];
    final done = before.copyWith(done: true, doneAt: DateTime.now());
    todos[index] = done;
    await LocalStore.writeTodo(done);
    await NotificationService().scheduleTodo(done);
    await TodosWidgetService.sync(todos);
    await _creditTodo(todos, before, done);
  }

  static Future<void> _creditTodo(List<Todo> todos, Todo? before, Todo after) async {
    await LocalStore.reloadHabits();
    final habits = LocalStore.readHabits();
    final earlier = {...habits};
    final touched = TodoCredit.apply(habits, todos, before: before, after: after);
    if (touched.isEmpty) return;
    final today = AppClock.today();
    for (final id in touched) {
      final old = earlier[id]!;
      final habit = habits[id]!;
      await LocalStore.writeHabit(habit);
      if (habit.reminders.isNotEmpty &&
          (habit.fromLastDone ||
              habit.followsMisses ||
              old.silencesRemindersOn(today) !=
                  habit.silencesRemindersOn(today))) {
        await NotificationService().scheduleFor(habit);
      }
    }
    await HomeWidgetService.sync(habits, renderIcons: false);
  }
}

@pragma('vm:entry-point')
void notificationActionEntrypoint(NotificationResponse response) {
  final habitId = response.payload;
  final actionId = response.actionId;
  if (habitId == null || habitId.isEmpty) return;
  if (!NotificationActions.handles(actionId)) return;
  WidgetsFlutterBinding.ensureInitialized();
  LocalStore.inBackground = true;
  NotificationActions.apply(actionId!, habitId, response.input, response.id);
}
