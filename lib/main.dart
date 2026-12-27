import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/startup_failure.dart';
import 'package:streak/app/theme/app_font.dart';
import 'package:streak/app/streak_app.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/core/utils/app_dirs.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:streak/features/desk_island/desk_island_host.dart';
import 'package:streak/features/focus/pages/focus_page.dart';
import 'package:streak/features/focus/state/focus_actions.dart';
import 'package:streak/features/focus/state/focus_controller.dart';
import 'package:streak/features/focus/widgets/focus_pill.dart';
import 'package:streak/features/habits/data/habit.dart';
import 'package:streak/features/habits/data/streak_milestones.dart';
import 'package:streak/features/habits/pages/habit_details_page.dart';
import 'package:streak/features/habits/pages/health_info_page.dart';
import 'package:streak/features/habits/state/categories_controller.dart';
import 'package:streak/features/habits/state/habits_controller.dart';
import 'package:streak/features/habits/widgets/day_actions_sheet.dart';
import 'package:streak/features/room/state/room_controller.dart';
import 'package:streak/features/habits/state/notes_controller.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:streak/features/statistics/pages/statistics_page.dart';
import 'package:streak/features/todos/pages/todos_page.dart';
import 'package:streak/features/todos/state/todo_tags_controller.dart';
import 'package:streak/features/todos/state/todos_controller.dart';
import 'package:streak/core/widgets/flame_mark.dart';
import 'package:streak/services/backup_service.dart';
import 'package:streak/services/error_log.dart';
import 'package:streak/services/focus_service.dart';
import 'package:streak/services/folder_sync.dart';
import 'package:streak/services/home_widget_service.dart';
import 'package:streak/services/image_cleanup_service.dart';
import 'package:streak/services/notification_service.dart';
import 'package:streak/core/shortcuts/app_shortcuts.dart';
import 'package:streak/services/portable_traces.dart';
import 'package:streak/services/todos_widget_service.dart';
import 'package:streak/services/widget_action_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(
    () => Stream.value(
      const LicenseEntryWithLineBreaks(
        ['Fluent UI System Icons'],
        fluentIconsLicense,
      ),
    ),
  );
  ErrorLog.install();
  final log = ErrorLog.open();
  try {
    await _startup();
  } catch (e, s) {
    await log;
    ErrorLog.add(e, s);
    debugPrint('Streak could not start: $e');
    debugPrintStack(stackTrace: s);
    runApp(
      StartupFailure(
        error: '$e',
        logPath: _writeStartupLog(e, s),
        blocked: _blockedByWindows(e),
      ),
    );
    return;
  }
  _run();
}

Future<AppExitResponse> _leaveNoTrace() async {
  try {
    await NotificationService().cancelAll();
    await PortableTraces.clear(NotificationService.windowsAppId);
  } catch (e) {
    debugPrint('Could not clear what the portable app left: $e');
  }
  return AppExitResponse.exit;
}

bool _blockedByWindows(Object error) =>
    Platform.isWindows &&
    error is FileSystemException &&
    error.osError?.errorCode == 5;

String? _writeStartupLog(Object error, StackTrace stack) {
  if (isMobile) return null;
  try {
    final file = File('${Directory.systemTemp.path}/streak_startup_error.txt');
    file.writeAsStringSync('${DateTime.now()}\n$error\n\n$stack');
    return file.path;
  } catch (_) {
    return null;
  }
}

Future<void> _startup() async {
  if (isMobile) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  await initializeDateFormatting();
  await LocalStore.init();
  await AppFont.use(
    LocalStore.setting('systemFont', false),
    LocalStore.setting('customFont', ''),
  );
  AppClock.cutoffHour = LocalStore.setting('dayCutoff', 0);
  Habit.secondChances = LocalStore.setting('secondChances', true);
  Habit.weekStart = LocalStore.setting('weekStart', 1);
  Habit.weighDifficulty = LocalStore.setting('difficultyOption', false);
  await WidgetActionService.drain(
    LocalStore.readHabits(),
    todos: LocalStore.readTodos(),
  );
  await FolderSync.pull(wait: const Duration(seconds: 5));
  unawaited(ImageCleanupService.run());

  NotificationService.onOpenHabit = _openHabit;
  NotificationService.onOpenTodos = _openTodos;
  NotificationService.onHabitsChanged = _reloadHabits;
  NotificationService.onTodosChanged = _reloadTodos;
  NotificationService.onMilestonesOff = _muteMilestones;
  FocusService.onPending = drainFocusActions;
  FocusService.listen();
  try {
    await NotificationService().initialize();
  } catch (e, s) {
    debugPrint('Startup init (notifications/widget) failed: $e\n$s');
  }
  if (isPortable) AppLifecycleListener(onExitRequested: _leaveNoTrace);

  _appChannel.setMethodCallHandler((call) async {
    if (call.method == 'openHabit') {
      final id = call.arguments as String?;
      if (id != null) _openHabit(id);
    }
    if (call.method == 'startFocus') {
      final id = call.arguments as String?;
      if (id != null) _startFocus(id);
    }
    if (call.method == 'openPage') {
      final page = call.arguments as String?;
      if (page != null) _openPage(page);
    }
    if (call.method == 'link') {
      final link = Uri.tryParse(call.arguments as String? ?? '');
      final context = AppNavigator.key.currentContext;
      if (link == null || context == null) throw StateError('No app to take the link');
      await context.read<HabitsController>().applyLink(link);
    }
    return null;
  });

  WidgetsBinding.instance.addPostFrameCallback((_) async {
    await drainFocusActions();
    final pending = NotificationService().pendingHabitId;
    if (pending != null) {
      NotificationService().pendingHabitId = null;
      NotificationService.openFromPayload(pending);
    }
    if (isMobile) {
      final launched =
          await _appChannel.invokeMethod<String>('consumeLaunchHabit');
      if (launched != null) _openHabit(launched);
      final focusOn = await _appChannel.invokeMethod<String>('consumeLaunchFocus');
      if (focusOn != null) _startFocus(focusOn);
      final page = await _appChannel.invokeMethod<String>('consumeLaunchPage');
      if (page != null) _openPage(page);
    }
  });
}

void _run() {
  AppShortcuts.install();
  (DeskIslandHost.supported ? runWidget : runApp)(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => SettingsController()),
        ChangeNotifierProvider(create: (_) => CategoriesController()),
        ChangeNotifierProvider(create: (_) => TodoTagsController()),
        ChangeNotifierProvider(create: (_) => NotesController()),
        ChangeNotifierProvider(
          create: (_) {
            final controller = TodosController();
            TodosWidgetService.sync(controller.all);
            return controller;
          },
        ),
        ChangeNotifierProvider(create: (_) => FocusController()),
        ChangeNotifierProvider(create: (_) => RoomController()),
        ChangeNotifierProvider(
          create: (context) {
            final controller = HabitsController();
            context.read<TodosController>().onDone = controller.creditTodo;
            HomeWidgetService.sync(controller.asMap);
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => controller.rescheduleReminders(),
            );
            return controller;
          },
        ),
      ],
      child: DeskIslandHost.supported
          ? const DeskIslandViews(app: StreakApp())
          : const StreakApp(),
    ),
  );
}

const _appChannel = MethodChannel('streak/app_icon');

void _openHabit(String habitId) {
  AppNavigator.push(HabitDetailsPage(habitId: habitId), fade: true);
}

void _reloadHabits() {
  AppNavigator.key.currentContext?.read<HabitsController>().reload();
}

void _reloadTodos() {
  AppNavigator.key.currentContext?.read<TodosController>().reload();
}

void _muteMilestones() {
  AppNavigator.key.currentContext?.read<SettingsController>().setStreakAlerts(false);
}

void _openTodos([String? todoId]) {
  AppNavigator.push(TodosPage(openId: todoId), fade: true);
}

void _openPage(String page) {
  if (page == 'todos') _openTodos();
  if (page == 'todoNew') AppNavigator.push(const TodosPage(compose: true), fade: true);
  if (page == 'stats') AppNavigator.push(const StatisticsPage(), fade: true);
  if (page == 'focus') _openFocus();
  if (page == 'focusPage') _openFocusHome();
  if (page == 'focusStart') _startFreeFocus();
  if (page.startsWith('focusStart:')) _startFocus(page.substring(11));
  if (page == 'health') AppNavigator.push(const HealthInfoPage(), fade: true);
  if (page.startsWith('day:')) _openDay(page.substring(4));
}

void _openDay(String target) {
  final split = target.lastIndexOf(':');
  final context = AppNavigator.key.currentContext;
  if (split <= 0 || context == null) return;
  final habit = context.read<HabitsController>().byId(target.substring(0, split));
  if (habit == null) return;
  showDayActionsSheet(
    context,
    habit: habit,
    date: parseDayKey(target.substring(split + 1)),
    notesEnabled: context.read<SettingsController>().notesEnabled,
  );
}

void _openFocusHome() {
  final context = AppNavigator.key.currentContext;
  if (context == null || AppNavigator.isShowing(FocusPage.routeName)) return;
  openFocus(context);
}

void _openFocus() {
  final context = AppNavigator.key.currentContext;
  if (context == null || !context.read<FocusController>().isActive) return;
  if (AppNavigator.isShowing(FocusPage.routeName)) return;
  AppNavigator.push(const FocusPage(), fade: true, name: FocusPage.routeName);
}

void _startFreeFocus() {
  final context = AppNavigator.key.currentContext;
  if (context == null || AppNavigator.isShowing(FocusPage.routeName)) return;
  final settings = context.read<SettingsController>();
  AppNavigator.push(
    context.read<FocusController>().isActive
        ? const FocusPage()
        : FocusPage(
            startMinutes: settings.focusMinutes,
            breakMinutes: settings.focusBreakMinutes,
          ),
    fade: true,
    name: FocusPage.routeName,
  );
}

void _startFocus(String habitId) {
  final context = AppNavigator.key.currentContext;
  if (context == null) return;
  if (AppNavigator.isShowing(FocusPage.routeName)) return;
  if (context.read<FocusController>().isActive) {
    AppNavigator.push(const FocusPage(), fade: true, name: FocusPage.routeName);
    return;
  }
  final habit = context.read<HabitsController>().byId(habitId);
  if (habit == null) return;
  AppNavigator.push(
    FocusPage(
      startHabitId: habit.id,
      startMinutes: habit.focusMinutes,
      breakMinutes: habit.focusBreakMinutes,
    ),
    fade: true,
    name: FocusPage.routeName,
  );
}

@pragma('vm:entry-point')
Future<void> widgetActionEntrypoint() async {
  WidgetsFlutterBinding.ensureInitialized();
  LocalStore.inBackground = true;
  const channel = MethodChannel('streak/widget_action');
  try {
    await initializeDateFormatting();
    await LocalStore.init();
    AppClock.cutoffHour = LocalStore.setting('dayCutoff', 0);
    Habit.secondChances = LocalStore.setting('secondChances', true);
    Habit.weekStart = LocalStore.setting('weekStart', 1);
    Habit.weighDifficulty = LocalStore.setting('difficultyOption', false);
    await LocalStore.reloadHabits();
    final habits = LocalStore.readHabits();
    final todos = LocalStore.readTodos();
    await WidgetActionService.drain(habits, todos: todos);
    for (final (habit, days) in StreakMilestones.check(habits.values)) {
      await NotificationService().showMilestone(habit, days);
    }
    await HomeWidgetService.sync(habits, renderIcons: false);
    await TodosWidgetService.sync(todos);
    await NotificationService().rescheduleTodos(todos);
    await BackupService.runAutoIfDue();
  } catch (e) {
    debugPrint('Widget action entrypoint failed: $e');
  }
  await channel.invokeMethod('done');
}
