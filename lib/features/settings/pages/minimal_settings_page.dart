import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:streak/features/desk_island/desk_island_host.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/extensions/inset_extensions.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:streak/core/utils/app_dirs.dart';
import 'package:streak/core/shortcuts/app_shortcuts.dart';
import 'package:streak/core/widgets/number_keypad_dialog.dart';
import 'package:streak/core/widgets/section_label.dart';
import 'package:streak/features/settings/data_folder_actions.dart';
import 'package:streak/features/settings/font_actions.dart';
import 'package:streak/features/settings/pages/about_page.dart';
import 'package:streak/features/settings/pages/app_style_page.dart';
import 'package:streak/features/settings/pages/archived_habits_page.dart';
import 'package:streak/features/settings/settings_actions.dart';
import 'package:streak/features/settings/widgets/support_thanks.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:streak/features/settings/widgets/import_apps_card.dart';
import 'package:streak/features/settings/widgets/minimal_settings_widgets.dart';
import 'package:streak/features/settings/widgets/color_theme_sheet.dart';
import 'package:streak/features/settings/widgets/settings_sheets.dart';
import 'package:streak/features/settings/widgets/widget_style_list.dart';

class MinimalSettingsPage extends StatelessWidget {
  const MinimalSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();

    return Scaffold(
      appBar: AppBar(toolbarHeight: 52, leading: minimalBack(context)),
      body: ListView(
        padding: context.pagePadding(20, 0, 20, 40),
        children: [
          _ProfileRow(
            name: settings.profileName.isEmpty
                ? context.l10n.default_user
                : settings.profileName,
            photoPath: settings.profilePhoto,
          ),
          const SizedBox(height: 28),
          SoftCard(
            children: [
              SoftRow(
                icon: LucideIcons.smartphone,
                title: context.l10n.app_style,
                value: switch (settings.appStyle) {
                  1 => context.l10n.style_minimal,
                  2 => context.l10n.style_express,
                  _ => context.l10n.style_classic,
                },
                onTap: () => AppNavigator.push(const AppStylePage()),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SoftCard(
            children: [
              SoftRow(
                icon: LucideIcons.palette,
                title: context.l10n.appearance,
                subtitle: context.l10n.appearance_sub,
                onTap: () => AppNavigator.push(const _AppearancePage()),
              ),
              SoftRow(
                icon: LucideIcons.slidersHorizontal,
                title: context.l10n.preferences,
                subtitle: context.l10n.preferences_sub,
                onTap: () => AppNavigator.push(const _PreferencesPage()),
              ),
              SoftRow(
                icon: LucideIcons.database,
                title: context.l10n.data,
                subtitle: context.l10n.data_sub,
                onTap: () => AppNavigator.push(const _DataPage()),
              ),
              SoftRow(
                icon: LucideIcons.heartHandshake,
                title: context.l10n.support,
                subtitle: context.l10n.support_sub,
                onTap: () => AppNavigator.push(const _SupportPage()),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SoftCard(
            children: [
              SoftRow(
                icon: LucideIcons.info,
                title: context.l10n.about_app,
                subtitle: context.l10n.about_app_sub,
                onTap: () => AppNavigator.push(const AboutPage()),
              ),
            ],
          ),
          const SizedBox(height: 64),
          const _Footer(),
        ],
      ),
    );
  }
}

class _Footer extends StatefulWidget {
  const _Footer();

  @override
  State<_Footer> createState() => _FooterState();
}

class _FooterState extends State<_Footer> {
  String _version = '';

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((info) {
      if (mounted) setState(() => _version = 'v${info.version}');
    });
  }

  @override
  Widget build(BuildContext context) {
    final muted = context.tokens.muted;
    return Column(
      children: [
        Text(
          'STREAK',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 3.2,
            color: muted.withValues(alpha: 0.7),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          context.l10n.about_footer,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12.5,
            height: 1.5,
            fontWeight: FontWeight.w400,
            color: muted.withValues(alpha: 0.6),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          _version,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            letterSpacing: 1,
            color: muted.withValues(alpha: 0.45),
          ),
        ),
      ],
    );
  }
}

class _ProfileRow extends StatelessWidget {
  const _ProfileRow({required this.name, required this.photoPath});

  final String name;
  final String photoPath;

  @override
  Widget build(BuildContext context) {
    final filePath = photoPath.split('?').first;
    final hasPhoto = filePath.isNotEmpty && File(filePath).existsSync();

    return Row(
      children: [
        Semantics(
          button: true,
          label: context.l10n.change_photo,
          child: GestureDetector(
            onTap: () => SettingsActions.pickProfilePhoto(context),
            child: Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: context.colors.surfaceContainerHighest,
                image: DecorationImage(
                  image: hasPhoto
                      ? FileImage(File(filePath)) as ImageProvider
                      : const AssetImage('assets/profile_default.jpg'),
                  fit: BoxFit.cover,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Semantics(
            button: true,
            label: context.l10n.edit_profile,
            child: GestureDetector(
              onTap: () => SettingsActions.editProfile(context),
              behavior: HitTestBehavior.opaque,
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                        color: context.colors.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    LucideIcons.pencil,
                    size: 13,
                    color: context.tokens.muted.withValues(alpha: 0.7),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _AppearancePage extends StatelessWidget {
  const _AppearancePage();

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();

    return MinimalPage(
      title: context.l10n.appearance,
      subtitle: context.l10n.appearance_sub,
      children: [
        SoftCard(
          children: [
            SoftRow(
              icon: LucideIcons.sunMoon,
              title: context.l10n.theme,
              subtitle: context.l10n.theme_sub,
              value: [
                context.l10n.system,
                context.l10n.light,
                context.l10n.dark,
              ][settings.themeMode.index],
              onTap: () => showOptionSheet(
                context,
                title: context.l10n.theme,
                options: [
                  context.l10n.system,
                  context.l10n.light,
                  context.l10n.dark,
                ],
                index: settings.themeMode.index,
                onSelected: (i) => settings.setThemeMode(ThemeMode.values[i]),
              ),
            ),
            SoftRow(
              icon: LucideIcons.swatchBook,
              title: context.l10n.color_theme,
              subtitle: context.l10n.color_theme_sub,
              value: colorThemeLabel(context, settings.colorTheme),
              onTap: () => showColorThemeSheet(context),
            ),
            if (settings.colorTheme == null)
            SoftRow(
              icon: LucideIcons.palette,
              title: context.l10n.accent_color,
              subtitle: context.l10n.accent_color_sub,
              trailing: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: settings.accentColor,
                  shape: BoxShape.circle,
                ),
              ),
              onTap: () => showAccentSheet(context),
            ),
            SoftRow(
              icon: LucideIcons.image,
              title: context.l10n.app_background,
              subtitle: context.l10n.app_background_sub,
              value: SettingsActions.backgroundLabel(
                context,
                settings.appBackground,
              ),
              onTap: () => showBackgroundSheet(context),
            ),
            SoftRow(
              icon: LucideIcons.type,
              title: context.l10n.font_file,
              subtitle: context.l10n.font_sub,
              value: fontLabel(context, settings),
              onTap: () => pickAppFont(context),
            ),
            SoftRow(
              icon: LucideIcons.squareCheck,
              title: context.l10n.check_style,
              subtitle: context.l10n.check_style_sub,
              value: [
                context.l10n.square,
                context.l10n.circle,
                context.l10n.check_flame,
              ][settings.checkStyle],
              onTap: () => showOptionSheet(
                context,
                title: context.l10n.check_style,
                options: [
                  context.l10n.square,
                  context.l10n.circle,
                  context.l10n.check_flame,
                ],
                index: settings.checkStyle,
                onSelected: settings.setCheckStyle,
              ),
            ),
            if (hasAppIcons) ...[
              SoftRow(
                icon: LucideIcons.appWindow,
                title: context.l10n.app_icon,
                subtitle: context.l10n.app_icon_sub,
                value: [
                  context.l10n.icon_default,
                  context.l10n.icon_neutral,
                  context.l10n.icon_accent,
                ][settings.appIcon],
                onTap: () => showOptionSheet(
                  context,
                  title: context.l10n.app_icon,
                  options: [
                    context.l10n.icon_default,
                    context.l10n.icon_neutral,
                    context.l10n.icon_accent,
                  ],
                  index: settings.appIcon,
                  onSelected: settings.setAppIcon,
                ),
              ),
            ],
            SoftRow(
              icon: LucideIcons.gauge,
              title: context.l10n.performance,
              subtitle: context.l10n.performance_sub,
              onTap: () => AppNavigator.push(const _PerformancePage()),
            ),
            if (Platform.isAndroid)
              SoftRow(
                icon: LucideIcons.layoutDashboard,
                title: context.l10n.widgets,
                subtitle: context.l10n.widgets_sub,
                onTap: () => AppNavigator.push(const _WidgetsPage()),
              ),
          ],
        ),
      ],
    );
  }
}

class _PerformancePage extends StatelessWidget {
  const _PerformancePage();

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();

    return MinimalPage(
      title: context.l10n.performance,
      subtitle: context.l10n.performance_sub,
      children: [
        SoftCard(
          children: [
            SoftRow(
              icon: LucideIcons.sparkles,
              title: context.l10n.animations,
              subtitle: context.l10n.animations_sub,
              trailing: _SoftSwitch(
                value: settings.animations,
                onChanged: settings.setAnimations,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _WidgetsPage extends StatelessWidget {
  const _WidgetsPage();

  @override
  Widget build(BuildContext context) => MinimalPage(
    title: context.l10n.widgets,
    subtitle: context.l10n.widgets_hint,
    children: const [WidgetStyleList()],
  );
}

class _PreferencesPage extends StatelessWidget {
  const _PreferencesPage();

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final weekIndex = switch (settings.weekStart) { 6 => 1, 7 => 2, _ => 0 };

    return MinimalPage(
      title: context.l10n.preferences,
      subtitle: context.l10n.preferences_sub,
      children: [
        SectionLabel(context.l10n.prefs_general),
        SoftCard(
          children: [
            SoftRow(
              icon: LucideIcons.languages,
              title: context.l10n.language,
              subtitle: context.l10n.language_sub,
              value: SettingsActions.languageLabel(context, settings.localeCode),
              onTap: () => showLanguageSheet(context),
            ),
            if (!isMobile)
              SoftRow(
                icon: LucideIcons.keyboard,
                title: context.l10n.shortcuts_title,
                subtitle: context.l10n.shortcuts_sub,
                onTap: AppShortcuts.showHelp,
              ),
            SoftRow(
              icon: LucideIcons.calendarDays,
              title: context.l10n.week_starts_on,
              subtitle: context.l10n.week_start_sub,
              value: [
                context.l10n.mon,
                context.l10n.sat,
                context.l10n.sun,
              ][weekIndex],
              onTap: () => showOptionSheet(
                context,
                title: context.l10n.week_starts_on,
                options: [
                  context.l10n.mon,
                  context.l10n.sat,
                  context.l10n.sun,
                ],
                index: weekIndex,
                onSelected: (i) => SettingsActions.setWeekStart(
                context,
                  switch (i) { 1 => 6, 2 => 7, _ => 1 },
                ),
              ),
            ),
            SoftRow(
              icon: LucideIcons.moon,
              title: context.l10n.day_start,
              subtitle: context.l10n.day_start_sub,
              value: SettingsActions.dayStartLabels(context)[settings.dayCutoff],
              onTap: () => showOptionSheet(
                context,
                title: context.l10n.day_start,
                options: SettingsActions.dayStartLabels(context),
                index: settings.dayCutoff,
                onSelected: (hour) => SettingsActions.setDayCutoff(context, hour),
              ),
            ),
            SoftRow(
              icon: LucideIcons.sparkles,
              title: context.l10n.celebration,
              subtitle: context.l10n.celebration_sub,
              value: SettingsActions.celebrationLabels(context)[
                  settings.celebration.index],
              onTap: () => showOptionSheet(
                context,
                title: context.l10n.celebration,
                options: SettingsActions.celebrationLabels(context),
                index: settings.celebration.index,
                onSelected: settings.setCelebration,
              ),
            ),
            SoftRow(
              icon: LucideIcons.volume2,
              title: context.l10n.check_sound,
              subtitle: context.l10n.check_sound_sub,
              trailing: _SoftSwitch(
                value: settings.checkSound,
                onChanged: settings.setCheckSound,
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        SectionLabel(context.l10n.today),
        SoftCard(
          children: [
            SoftRow(
              icon: LucideIcons.house,
              title: context.l10n.start_view,
              subtitle: context.l10n.start_view_sub,
              value:
                  SettingsActions.startViewLabels(context)[settings.startView],
              onTap: () => showOptionSheet(
                context,
                title: context.l10n.start_view,
                options: SettingsActions.startViewLabels(context),
                index: settings.startView,
                onSelected: settings.setStartView,
              ),
            ),
            SoftRow(
              icon: LucideIcons.layoutList,
              title: context.l10n.view_switcher,
              subtitle: context.l10n.view_switcher_sub,
              trailing: _SoftSwitch(
                value: settings.viewSwitcher,
                onChanged: settings.setViewSwitcher,
              ),
            ),
            SoftRow(
              icon: LucideIcons.route,
              title: context.l10n.heatmap_path,
              subtitle: context.l10n.heatmap_path_sub,
              trailing: _SoftSwitch(
                value: settings.heatmapPath,
                onChanged: settings.setHeatmapPath,
              ),
            ),
            SoftRow(
              icon: LucideIcons.calendarRange,
              title: context.l10n.heatmap_rolling,
              subtitle: context.l10n.heatmap_rolling_sub,
              trailing: _SoftSwitch(
                value: settings.heatmapRolling,
                onChanged: settings.setHeatmapRolling,
              ),
            ),
            SoftRow(
              icon: LucideIcons.arrowDownWideNarrow,
              title: context.l10n.sort_completed_last,
              subtitle: context.l10n.sort_completed_last_sub,
              trailing: _SoftSwitch(
                value: settings.sortCompletedLast,
                onChanged: settings.setSortCompletedLast,
              ),
            ),
            SoftRow(
              icon: LucideIcons.palmtree,
              title: context.l10n.vacation_all,
              subtitle: context.l10n.vacation_all_sub,
              trailing: _SoftSwitch(
                value: settings.vacationAll,
                onChanged: (on) => SettingsActions.setVacationAll(context, on),
              ),
            ),
            SoftRow(
              icon: LucideIcons.calendarCheck,
              title: context.l10n.today_only,
              subtitle: context.l10n.today_only_sub,
              trailing: _SoftSwitch(
                value: settings.todayOnly,
                onChanged: settings.setTodayOnly,
              ),
            ),
            SoftRow(
              icon: LucideIcons.listChecks,
              title: context.l10n.hide_done,
              subtitle: context.l10n.hide_done_sub,
              trailing: _SoftSwitch(
                value: settings.hideDone,
                onChanged: settings.setHideDone,
              ),
            ),
            SoftRow(
              icon: LucideIcons.history,
              title: context.l10n.past_first,
              subtitle: context.l10n.past_first_sub,
              trailing: _SoftSwitch(
                value: settings.pastFirst,
                onChanged: settings.setPastFirst,
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        SectionLabel(context.l10n.prefs_features),
        SoftCard(
          children: [
            if (DeskIslandHost.supported)
              SoftRow(
                icon: LucideIcons.panelTopOpen,
                title: context.l10n.desk_island,
                subtitle: context.l10n.desk_island_sub,
                trailing: _SoftSwitch(
                  value: settings.deskIsland,
                  onChanged: settings.setDeskIsland,
                ),
              ),
            if (DeskIslandHost.supported)
              SoftRow(
                icon: LucideIcons.minimize2,
                title: context.l10n.tray_minimize,
                subtitle: context.l10n.tray_minimize_sub,
                trailing: _SoftSwitch(
                  value: settings.minimizeToTray,
                  onChanged: settings.setMinimizeToTray,
                ),
              ),
            if (DeskIslandHost.supported)
              SoftRow(
                icon: LucideIcons.squareX,
                title: context.l10n.tray_close,
                subtitle: context.l10n.tray_close_sub,
                trailing: _SoftSwitch(
                  value: settings.closeToTray,
                  onChanged: settings.setCloseToTray,
                ),
              ),
            if (DeskIslandHost.supported)
              SoftRow(
                icon: LucideIcons.power,
                title: context.l10n.start_with_windows,
                subtitle: context.l10n.start_with_windows_sub,
                trailing: _SoftSwitch(
                  value: settings.startWithWindows,
                  onChanged: settings.setStartWithWindows,
                ),
              ),
            SoftRow(
              icon: LucideIcons.timer,
              title: context.l10n.focus,
              subtitle: context.l10n.focus_enable_sub,
              trailing: _SoftSwitch(
                value: settings.focusEnabled,
                onChanged: settings.setFocusEnabled,
              ),
            ),
            if (settings.focusEnabled)
              SoftRow(
                icon: LucideIcons.target,
                title: context.l10n.focus_daily_goal,
                subtitle: context.l10n.focus_daily_goal_sub,
                value: settings.focusDailyGoal == 0
                    ? context.l10n.off
                    : context.l10n.minutes_short('${settings.focusDailyGoal}'),
                onTap: () async {
                  final value = await showNumberKeypadDialog(
                    context,
                    title: context.l10n.focus_daily_goal,
                    value: settings.focusDailyGoal.toDouble(),
                    unit: context.l10n.unit_min_short,
                    min: 0,
                  );
                  if (value != null) settings.setFocusDailyGoal(value.round());
                },
              ),
            SoftRow(
              icon: LucideIcons.notebookPen,
              title: context.l10n.notes,
              subtitle: context.l10n.notes_enable_sub,
              trailing: _SoftSwitch(
                value: settings.notesEnabled,
                onChanged: settings.setNotesEnabled,
              ),
            ),
            SoftRow(
              icon: LucideIcons.listChecks,
              title: context.l10n.todos,
              subtitle: context.l10n.todos_enable_sub,
              trailing: _SoftSwitch(
                value: settings.todosEnabled,
                onChanged: settings.setTodosEnabled,
              ),
            ),
            if (settings.todosEnabled)
              SoftRow(
                icon: LucideIcons.stickyNote,
                title: context.l10n.todo_style,
                subtitle: context.l10n.todo_style_sub,
                value: SettingsActions.todoStyles(context)[
                    settings.todoPapers ? 1 : 0],
                onTap: () => SettingsActions.pickTodoStyle(context),
              ),
            if (settings.todosEnabled)
              SoftRow(
                icon: LucideIcons.wandSparkles,
                title: context.l10n.smart_titles,
                subtitle: context.l10n.smart_titles_sub,
                trailing: _SoftSwitch(
                  value: settings.smartTitles,
                  onChanged: settings.setSmartTitles,
                ),
              ),
            SoftRow(
              icon: LucideIcons.sofa,
              title: context.l10n.gamification_beta,
              subtitle: context.l10n.island_enable_sub,
              trailing: _SoftSwitch(
                value: settings.islandEnabled,
                onChanged: settings.setIslandEnabled,
              ),
            ),
            SoftRow(
              icon: LucideIcons.calendarClock,
              title: context.l10n.plan_day,
              subtitle: context.l10n.plan_day_sub,
              value: SettingsActions.planOptions(context)[settings.planChoice],
              onTap: () => SettingsActions.pickPlan(context),
            ),
            SoftRow(
              icon: LucideIcons.moveHorizontal,
              title: context.l10n.swipe_cards,
              subtitle: context.l10n.swipe_cards_sub,
              trailing: _SoftSwitch(
                value: settings.swipeCards,
                onChanged: settings.setSwipeCards,
              ),
            ),
            SoftRow(
              icon: LucideIcons.activity,
              title: context.l10n.just_tracking_option,
              subtitle: context.l10n.just_tracking_option_sub,
              trailing: _SoftSwitch(
                value: settings.trackingOption,
                onChanged: settings.setTrackingOption,
              ),
            ),
            SoftRow(
              icon: LucideIcons.mountain,
              title: context.l10n.difficulty_option,
              subtitle: context.l10n.difficulty_option_sub,
              trailing: _SoftSwitch(
                value: settings.difficultyOption,
                onChanged: settings.setDifficultyOption,
              ),
            ),
            SoftRow(
              icon: LucideIcons.heartHandshake,
              title: context.l10n.second_chances,
              subtitle: context.l10n.second_chances_sub,
              trailing: _SoftSwitch(
                value: settings.secondChances,
                onChanged: (value) =>
                    SettingsActions.setSecondChances(context, value),
              ),
            ),
            SoftRow(
              icon: LucideIcons.chartPie,
              title: context.l10n.today_progress_option,
              subtitle: context.l10n.today_progress_option_sub,
              trailing: _SoftSwitch(
                value: settings.showTodayProgress,
                onChanged: settings.setShowTodayProgress,
              ),
            ),
            SoftRow(
              icon: LucideIcons.calendarRange,
              title: context.l10n.today_week_strip,
              subtitle: context.l10n.today_week_strip_sub,
              trailing: _SoftSwitch(
                value: settings.todayWeekStrip,
                onChanged: settings.setTodayWeekStrip,
              ),
            ),
            SoftRow(
              icon: LucideIcons.bellOff,
              title: context.l10n.quiet_when_done,
              subtitle: context.l10n.quiet_when_done_sub,
              trailing: _SoftSwitch(
                value: settings.quietWhenDone,
                onChanged: (v) =>
                    SettingsActions.toggleQuietWhenDone(context, v),
              ),
            ),
            SoftRow(
              icon: LucideIcons.trophy,
              title: context.l10n.streak_alerts,
              subtitle: context.l10n.streak_alerts_sub,
              trailing: _SoftSwitch(
                value: settings.streakAlerts,
                onChanged: settings.setStreakAlerts,
              ),
            ),
            SoftRow(
              icon: LucideIcons.shieldCheck,
              title: context.l10n.confirm_undo,
              subtitle: context.l10n.confirm_undo_sub,
              trailing: _SoftSwitch(
                value: settings.confirmUndo,
                onChanged: settings.setConfirmUndo,
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        SectionLabel(context.l10n.prefs_privacy),
        SoftCard(
          children: [
            SoftRow(
              icon: LucideIcons.fingerprint,
              title: context.l10n.app_lock,
              subtitle: context.l10n.app_lock_sub,
              trailing: _SoftSwitch(
                value: settings.appLock,
                onChanged: (v) => SettingsActions.toggleAppLock(context, v),
              ),
            ),
            if (settings.appLock)
              SoftRow(
                icon: LucideIcons.timer,
                title: context.l10n.app_lock_delay,
                subtitle: context.l10n.app_lock_delay_sub,
                value: SettingsActions.appLockDelayLabels(context)[
                    SettingsActions.appLockDelayIndex(settings.appLockDelay)],
                onTap: () => showOptionSheet(
                  context,
                  title: context.l10n.app_lock_delay,
                  options: SettingsActions.appLockDelayLabels(context),
                  index: SettingsActions.appLockDelayIndex(settings.appLockDelay),
                  onSelected: (i) =>
                      settings.setAppLockDelay(SettingsActions.appLockDelays[i]),
                ),
              ),
            if (settings.appLock && hasBiometricLock)
              SoftRow(
                icon: LucideIcons.keyRound,
                title: context.l10n.app_lock_method,
                value: settings.appLockMode == 1
                    ? context.l10n.pin_lock
                    : context.l10n.app_lock_biometric,
                onTap: () => SettingsActions.chooseLockMethod(context),
              ),
            if (settings.appLock && settings.appLockMode == 1)
              SoftRow(
                icon: LucideIcons.pencil,
                title: context.l10n.pin_change,
                subtitle: context.l10n.pin_lock_sub,
                onTap: SettingsActions.changePin,
              ),
          ],
        ),
      ],
    );
  }
}

class _SoftSwitch extends StatelessWidget {
  const _SoftSwitch({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 33,
      child: FittedBox(
        child: Switch(
          value: value,
          onChanged: onChanged,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
    );
  }
}

class _DataPage extends StatelessWidget {
  const _DataPage();

  @override
  Widget build(BuildContext context) {
    return MinimalPage(
      title: context.l10n.data,
      subtitle: context.l10n.data_sub,
      children: [
        ImportAppsCard(onTap: () => SettingsActions.importFromApp(context)),
        const SizedBox(height: 14),
        SoftCard(
          children: [
            SoftRow(
              icon: LucideIcons.upload,
              title: context.l10n.import_backup,
              subtitle: context.l10n.import_backup_sub,
              onTap: () => SettingsActions.importBackup(context),
            ),
            SoftRow(
              icon: LucideIcons.download,
              title: context.l10n.export_backup,
              subtitle: context.l10n.export_backup_sub,
              onTap: () => SettingsActions.exportBackup(context),
            ),
            SoftRow(
              icon: LucideIcons.databaseBackup,
              title: context.l10n.auto_backup,
              subtitle: SettingsActions.autoBackupSubtitle(context),
              onTap: () => SettingsActions.pickAutoBackup(context),
            ),
            if (SettingsActions.canRefresh(context))
              SoftRow(
                icon: LucideIcons.refreshCw,
                title: context.l10n.refresh_now,
                subtitle: context.l10n.refresh_now_sub,
                onTap: () => SettingsActions.refreshFolder(context),
              ),
            if (DataFolderActions.available)
              SoftRow(
                icon: LucideIcons.folderInput,
                title: context.l10n.data_folder,
                subtitle: dataPath,
                onTap: () => DataFolderActions.pick(context),
              ),
            SoftRow(
              icon: LucideIcons.archive,
              title: context.l10n.archived_habits,
              subtitle: context.l10n.archived_habits_sub,
              onTap: () => AppNavigator.push(const ArchivedHabitsPage()),
            ),
            SoftRow(
              icon: LucideIcons.eraser,
              title: context.l10n.clear_progress,
              subtitle: context.l10n.clear_progress_sub,
              onTap: () => SettingsActions.clearProgress(context),
            ),
            SoftRow(
              icon: LucideIcons.triangleAlert,
              title: context.l10n.wipe_data,
              subtitle: context.l10n.wipe_data_sub,
              onTap: () => SettingsActions.wipeEverything(context),
            ),
          ],
        ),
      ],
    );
  }
}

class _SupportPage extends StatelessWidget {
  const _SupportPage();

  @override
  Widget build(BuildContext context) {
    return MinimalPage(
      title: context.l10n.support,
      subtitle: context.l10n.support_sub,
      children: [
        SoftCard(
          children: [
            SoftRow(
              icon: LucideIcons.userPlus,
              title: context.l10n.share_friends,
              subtitle: context.l10n.share_friends_sub,
              onTap: () => SettingsActions.shareWithFriend(context),
            ),
            SoftRow(
              icon: LucideIcons.star,
              title: context.l10n.github_star_row,
              subtitle: context.l10n.github_star_sub,
              onTap: () => SettingsActions.openUrl(context, kGitHubUrl),
            ),
            SoftRow(
              icon: LucideIcons.coffee,
              title: context.l10n.buy_coffee,
              subtitle: context.l10n.buy_coffee_sub,
              onTap: () => SettingsActions.openUrl(context, kCoffeeUrl),
            ),
            SoftRow(
              icon: LucideIcons.messageSquare,
              title: context.l10n.report_issue,
              subtitle: context.l10n.report_issue_sub,
              onTap: () => SettingsActions.openUrl(context, '$kIssuesUrl/new'),
            ),
          ],
        ),
        const SupportThanks(),
      ],
    );
  }
}
