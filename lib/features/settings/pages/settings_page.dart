import 'dart:io';

import 'package:flutter/material.dart';
import 'package:streak/core/widgets/top_fade.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/features/desk_island/desk_island_host.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/extensions/inset_extensions.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:streak/core/utils/app_dirs.dart';
import 'package:streak/core/shortcuts/app_shortcuts.dart';
import 'package:streak/core/widgets/entrance.dart';
import 'package:streak/core/widgets/number_keypad_dialog.dart';
import 'package:streak/core/widgets/section_label.dart';
import 'package:streak/features/settings/data_folder_actions.dart';
import 'package:streak/features/settings/font_actions.dart';
import 'package:streak/features/settings/pages/about_page.dart';
import 'package:streak/features/settings/pages/app_style_page.dart';
import 'package:streak/features/settings/pages/archived_habits_page.dart';
import 'package:streak/features/settings/pages/express_settings_page.dart';
import 'package:streak/features/settings/pages/minimal_settings_page.dart';
import 'package:streak/features/settings/pages/quotes_page.dart';
import 'package:streak/features/settings/settings_actions.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:streak/features/settings/widgets/settings_rows.dart';
import 'package:streak/features/settings/widgets/import_apps_card.dart';
import 'package:streak/features/settings/widgets/minimal_settings_widgets.dart';
import 'package:streak/features/settings/widgets/color_theme_sheet.dart';
import 'package:streak/features/settings/widgets/settings_sheets.dart';
import 'package:streak/features/settings/widgets/support_thanks.dart';
import 'package:streak/features/settings/widgets/widget_style_list.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    if (settings.isExpressStyle) return const ExpressSettingsPage();
    return settings.isMinimalStyle
        ? const MinimalSettingsPage()
        : const ClassicSettingsPage();
  }
}

class ClassicSettingsPage extends StatelessWidget {
  const ClassicSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();

    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.settings)),
      body: ScrollTopFade(child: ListView(
        padding: context.pagePadding(16, 16, 16, 104),
        children: [
          Entrance(
            child: _ProfileHeader(
              name: settings.profileName.isEmpty
                  ? context.l10n.default_user
                  : settings.profileName,
              photoPath: settings.profilePhoto,
            ),
          ),
          const SizedBox(height: 24),
          Entrance(
            index: 1,
            child: Card(
              child: PickerRow(
                icon: LucideIcons.smartphone,
                title: context.l10n.app_style,
                value: switch (settings.appStyle) {
                  1 => context.l10n.style_minimal,
                  2 => context.l10n.style_express,
                  _ => context.l10n.style_classic,
                },
                onTap: () => AppNavigator.push(const AppStylePage()),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Entrance(
            index: 2,
            child: Card(
              child: Column(
                children: [
                  NavRow(
                    icon: LucideIcons.palette,
                    title: context.l10n.appearance,
                    subtitle: context.l10n.appearance_sub,
                    onTap: () =>
                        AppNavigator.push(const _ClassicAppearancePage()),
                  ),
                  settingsDivider(context),
                  NavRow(
                    icon: LucideIcons.slidersHorizontal,
                    title: context.l10n.preferences,
                    subtitle: context.l10n.preferences_sub,
                    onTap: () =>
                        AppNavigator.push(const _ClassicPreferencesPage()),
                  ),
                  settingsDivider(context),
                  NavRow(
                    icon: LucideIcons.database,
                    title: context.l10n.data,
                    subtitle: context.l10n.data_sub,
                    onTap: () => AppNavigator.push(const _ClassicDataPage()),
                  ),
                  settingsDivider(context),
                  NavRow(
                    icon: LucideIcons.heartHandshake,
                    title: context.l10n.support,
                    subtitle: context.l10n.support_sub,
                    onTap: () =>
                        AppNavigator.push(const _ClassicSupportPage()),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Entrance(
            index: 3,
            child: Card(
              child: NavRow(
                icon: LucideIcons.info,
                title: context.l10n.about_app,
                subtitle: context.l10n.about_app_sub,
                onTap: () => AppNavigator.push(const AboutPage()),
              ),
            ),
          ),
        ],
      )),
    );
  }
}

class _ClassicSection extends StatelessWidget {
  const _ClassicSection({
    required this.title,
    required this.label,
    required this.children,
    this.lead,
    this.after,
  });

  final String title;
  final String label;
  final List<Widget> children;
  final Widget? lead;
  final Widget? after;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ScrollTopFade(child: ListView(
        padding: context.pagePadding(16, 8, 16, 24),
        children: [
          Entrance(child: SectionLabel(label)),
          if (lead != null) Entrance(index: 1, child: lead!),
          if (lead != null) const SizedBox(height: 12),
          Entrance(index: 1, child: Card(child: Column(children: children))),
          if (after != null) Entrance(index: 2, child: after!),
        ],
      )),
    );
  }
}

class _ClassicAppearancePage extends StatelessWidget {
  const _ClassicAppearancePage();

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final icons = [
      context.l10n.icon_default,
      context.l10n.icon_neutral,
      context.l10n.icon_accent,
    ];

    return _ClassicSection(
      title: context.l10n.appearance,
      label: context.l10n.appearance_sub,
      children: [
        SettingRow(
          icon: LucideIcons.sunMoon,
          title: context.l10n.theme,
          subtitle: context.l10n.theme_sub,
          trailing: Segmented(
            options: [
              context.l10n.system,
              context.l10n.light,
              context.l10n.dark,
            ],
            index: settings.themeMode.index,
            onChanged: (i) => settings.setThemeMode(ThemeMode.values[i]),
          ),
        ),
        settingsDivider(context),
        PickerRow(
          icon: LucideIcons.swatchBook,
          title: context.l10n.color_theme,
          subtitle: context.l10n.color_theme_sub,
          value: colorThemeLabel(context, settings.colorTheme),
          onTap: () => showColorThemeSheet(context),
        ),
        if (settings.colorTheme == null) settingsDivider(context),
        if (settings.colorTheme == null)
        PickerRow(
          icon: LucideIcons.palette,
          title: context.l10n.accent_color,
          subtitle: context.l10n.accent_color_sub,
          value: null,
          trailing: _AccentDot(color: settings.accentColor),
          onTap: () => showAccentSheet(context),
        ),
        settingsDivider(context),
        PickerRow(
          icon: LucideIcons.image,
          title: context.l10n.app_background,
          subtitle: context.l10n.app_background_sub,
          value: SettingsActions.backgroundLabel(
            context,
            settings.appBackground,
          ),
          onTap: () => showBackgroundSheet(context),
        ),
        settingsDivider(context),
        PickerRow(
          icon: LucideIcons.type,
          title: context.l10n.font_file,
          subtitle: context.l10n.font_sub,
          value: fontLabel(context, settings),
          onTap: () => pickAppFont(context),
        ),
        settingsDivider(context),
        SettingRow(
          icon: LucideIcons.squareCheck,
          title: context.l10n.check_style,
          subtitle: context.l10n.check_style_sub,
          trailing: Segmented(
            options: [
              context.l10n.square,
              context.l10n.circle,
              context.l10n.check_flame,
            ],
            index: settings.checkStyle,
            onChanged: settings.setCheckStyle,
          ),
        ),
        if (hasAppIcons) ...[
          settingsDivider(context),
          PickerRow(
            icon: LucideIcons.appWindow,
            title: context.l10n.app_icon,
            subtitle: context.l10n.app_icon_sub,
            value: icons[settings.appIcon],
            onTap: () => showOptionSheet(
              context,
              title: context.l10n.app_icon,
              options: icons,
              index: settings.appIcon,
              onSelected: settings.setAppIcon,
            ),
          ),
        ],
        settingsDivider(context),
        NavRow(
          icon: LucideIcons.gauge,
          title: context.l10n.performance,
          subtitle: context.l10n.performance_sub,
          onTap: () => AppNavigator.push(const _ClassicPerformancePage()),
        ),
        if (Platform.isAndroid) ...[
          settingsDivider(context),
          NavRow(
            icon: LucideIcons.layoutDashboard,
            title: context.l10n.widgets,
            subtitle: context.l10n.widgets_sub,
            onTap: () => AppNavigator.push(const _ClassicWidgetsPage()),
          ),
        ],
      ],
    );
  }
}

class _ClassicPerformancePage extends StatelessWidget {
  const _ClassicPerformancePage();

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();

    return _ClassicSection(
      title: context.l10n.performance,
      label: context.l10n.performance_sub,
      children: [
        SettingRow(
          icon: LucideIcons.blend,
          title: context.l10n.glass_effects,
          subtitle: context.l10n.glass_effects_sub,
          trailing: Segmented(
            options: [context.l10n.off, context.l10n.on],
            index: settings.glassEffects ? 1 : 0,
            onChanged: (i) => settings.setGlassEffects(i == 1),
          ),
        ),
        settingsDivider(context),
        SettingRow(
          icon: LucideIcons.sparkles,
          title: context.l10n.animations,
          subtitle: context.l10n.animations_sub,
          trailing: Segmented(
            options: [context.l10n.off, context.l10n.on],
            index: settings.animations ? 1 : 0,
            onChanged: (i) => settings.setAnimations(i == 1),
          ),
        ),
      ],
    );
  }
}

class _ClassicWidgetsPage extends StatelessWidget {
  const _ClassicWidgetsPage();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.widgets)),
      body: ScrollTopFade(child: ListView(
        padding: context.pagePadding(16, 8, 16, 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
            child: Text(
              context.l10n.widgets_hint,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: context.tokens.muted,
              ),
            ),
          ),
          const WidgetStyleList(),
        ],
      )),
    );
  }
}

class _ClassicPreferencesPage extends StatelessWidget {
  const _ClassicPreferencesPage();

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();

    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.preferences)),
      body: ScrollTopFade(child: ListView(
        padding: context.pagePadding(16, 8, 16, 24),
        children: [
          Entrance(child: SectionLabel(context.l10n.prefs_general)),
          Entrance(
            index: 1,
            child: Card(
              child: Column(
                children: [
                  PickerRow(
                    icon: LucideIcons.languages,
                    title: context.l10n.language,
                    subtitle: context.l10n.language_sub,
                    value: SettingsActions.languageLabel(
                      context,
                      settings.localeCode,
                    ),
                    onTap: () => showLanguageSheet(context),
                  ),
                  settingsDivider(context),
                  if (!isMobile) ...[
                    NavRow(
                      icon: LucideIcons.keyboard,
                      title: context.l10n.shortcuts_title,
                      subtitle: context.l10n.shortcuts_sub,
                      onTap: AppShortcuts.showHelp,
                    ),
                    settingsDivider(context),
                  ],
                  SettingRow(
                    icon: LucideIcons.calendarDays,
                    title: context.l10n.week_starts_on,
                    subtitle: context.l10n.week_start_sub,
                    trailing: Segmented(
                      options: [
                        context.l10n.mon,
                        context.l10n.sat,
                        context.l10n.sun,
                      ],
                      index: switch (settings.weekStart) {
                        6 => 1,
                        7 => 2,
                        _ => 0,
                      },
                      onChanged: (i) => SettingsActions.setWeekStart(
                context,
                        switch (i) {
                          1 => 6,
                          2 => 7,
                          _ => 1,
                        },
                      ),
                    ),
                  ),
                  settingsDivider(context),
                  NavRow(
                    icon: LucideIcons.moon,
                    title: context.l10n.day_start,
                    subtitle: context.l10n.day_start_sub,
                    value: SettingsActions.dayStartLabels(
                      context,
                    )[settings.dayCutoff],
                    onTap: () => showOptionSheet(
                      context,
                      title: context.l10n.day_start,
                      options: SettingsActions.dayStartLabels(context),
                      index: settings.dayCutoff,
                      onSelected: (hour) => SettingsActions.setDayCutoff(context, hour),
                    ),
                  ),
                  settingsDivider(context),
                  NavRow(
                    icon: LucideIcons.sparkles,
                    title: context.l10n.celebration,
                    subtitle: context.l10n.celebration_sub,
                    value: SettingsActions.celebrationLabels(
                      context,
                    )[settings.celebration.index],
                    onTap: () => showOptionSheet(
                      context,
                      title: context.l10n.celebration,
                      options: SettingsActions.celebrationLabels(context),
                      index: settings.celebration.index,
                      onSelected: settings.setCelebration,
                    ),
                  ),
                  settingsDivider(context),
                  SettingRow(
                    icon: LucideIcons.volume2,
                    title: context.l10n.check_sound,
                    subtitle: context.l10n.check_sound_sub,
                    trailing: Segmented(
                      options: [context.l10n.off, context.l10n.on],
                      index: settings.checkSound ? 1 : 0,
                      onChanged: (i) => settings.setCheckSound(i == 1),
                    ),
                  ),
                  settingsDivider(context),
                  NavRow(
                    icon: LucideIcons.quote,
                    title: context.l10n.quotes,
                    subtitle: context.l10n.quotes_sub,
                    onTap: () => AppNavigator.push(const QuotesPage()),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Entrance(index: 2, child: SectionLabel(context.l10n.today)),
          Entrance(
            index: 3,
            child: Card(
              child: Column(
                children: [
                  NavRow(
                    icon: LucideIcons.house,
                    title: context.l10n.start_view,
                    subtitle: context.l10n.start_view_sub,
                    value: SettingsActions.startViewLabels(
                      context,
                    )[settings.startView],
                    onTap: () => showOptionSheet(
                      context,
                      title: context.l10n.start_view,
                      options: SettingsActions.startViewLabels(context),
                      index: settings.startView,
                      onSelected: settings.setStartView,
                    ),
                  ),
                  settingsDivider(context),
                  SettingRow(
                    icon: LucideIcons.arrowDownWideNarrow,
                    title: context.l10n.sort_completed_last,
                    subtitle: context.l10n.sort_completed_last_sub,
                    trailing: Segmented(
                      options: [context.l10n.off, context.l10n.on],
                      index: settings.sortCompletedLast ? 1 : 0,
                      onChanged: (i) => settings.setSortCompletedLast(i == 1),
                    ),
                  ),
                  settingsDivider(context),
                  SettingRow(
                    icon: LucideIcons.calendarCheck,
                    title: context.l10n.today_only,
                    subtitle: context.l10n.today_only_sub,
                    trailing: Segmented(
                      options: [context.l10n.off, context.l10n.on],
                      index: settings.todayOnly ? 1 : 0,
                      onChanged: (i) => settings.setTodayOnly(i == 1),
                    ),
                  ),
                  settingsDivider(context),
                  SettingRow(
                    icon: LucideIcons.listChecks,
                    title: context.l10n.hide_done,
                    subtitle: context.l10n.hide_done_sub,
                    trailing: Segmented(
                      options: [context.l10n.off, context.l10n.on],
                      index: settings.hideDone ? 1 : 0,
                      onChanged: (i) => settings.setHideDone(i == 1),
                    ),
                  ),
                  settingsDivider(context),
                  SettingRow(
                    icon: LucideIcons.history,
                    title: context.l10n.past_first,
                    subtitle: context.l10n.past_first_sub,
                    trailing: Segmented(
                      options: [context.l10n.off, context.l10n.on],
                      index: settings.pastFirst ? 1 : 0,
                      onChanged: (i) => settings.setPastFirst(i == 1),
                    ),
                  ),
                  settingsDivider(context),
                  SettingRow(
                    icon: LucideIcons.chartPie,
                    title: context.l10n.today_progress_option,
                    subtitle: context.l10n.today_progress_option_sub,
                    trailing: Segmented(
                      options: [context.l10n.off, context.l10n.on],
                      index: settings.showTodayProgress ? 1 : 0,
                      onChanged: (i) => settings.setShowTodayProgress(i == 1),
                    ),
                  ),
                  settingsDivider(context),
                  SettingRow(
                    icon: LucideIcons.calendarRange,
                    title: context.l10n.today_week_strip,
                    subtitle: context.l10n.today_week_strip_sub,
                    trailing: Segmented(
                      options: [context.l10n.off, context.l10n.on],
                      index: settings.todayWeekStrip ? 1 : 0,
                      onChanged: (i) => settings.setTodayWeekStrip(i == 1),
                    ),
                  ),
                  settingsDivider(context),
                  SettingRow(
                    icon: LucideIcons.moveHorizontal,
                    title: context.l10n.swipe_cards,
                    subtitle: context.l10n.swipe_cards_sub,
                    trailing: Segmented(
                      options: [context.l10n.off, context.l10n.on],
                      index: settings.swipeCards ? 1 : 0,
                      onChanged: (i) => settings.setSwipeCards(i == 1),
                    ),
                  ),
                  settingsDivider(context),
                  SettingRow(
                    icon: LucideIcons.palmtree,
                    title: context.l10n.vacation_all,
                    subtitle: context.l10n.vacation_all_sub,
                    trailing: Segmented(
                      options: [context.l10n.off, context.l10n.on],
                      index: settings.vacationAll ? 1 : 0,
                      onChanged: (i) => SettingsActions.setVacationAll(context, i == 1),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Entrance(index: 4, child: SectionLabel(context.l10n.prefs_cards)),
          Entrance(
            index: 5,
            child: Card(
              child: Column(
                children: [
                  SettingRow(
                    icon: LucideIcons.layoutGrid,
                    title: context.l10n.card_activity,
                    subtitle: context.l10n.card_activity_sub,
                    trailing: Segmented(
                      options: [context.l10n.off, context.l10n.on],
                      index: settings.cardActivity ? 1 : 0,
                      onChanged: (i) => settings.setCardActivity(i == 1),
                    ),
                  ),
                  settingsDivider(context),
                  SettingRow(
                    icon: LucideIcons.layoutList,
                    title: context.l10n.view_switcher,
                    subtitle: settings.cardActivity
                        ? context.l10n.view_switcher_sub
                        : context.l10n.view_switcher_needs,
                    enabled: settings.cardActivity,
                    trailing: Segmented(
                      options: [context.l10n.off, context.l10n.on],
                      index: settings.viewSwitcher ? 1 : 0,
                      onChanged: (i) => settings.setViewSwitcher(i == 1),
                    ),
                  ),
                  settingsDivider(context),
                  SettingRow(
                    icon: LucideIcons.route,
                    title: context.l10n.heatmap_path,
                    subtitle: context.l10n.heatmap_path_sub,
                    trailing: Segmented(
                      options: [context.l10n.off, context.l10n.on],
                      index: settings.heatmapPath ? 1 : 0,
                      onChanged: (i) => settings.setHeatmapPath(i == 1),
                    ),
                  ),
                  settingsDivider(context),
                  SettingRow(
                    icon: LucideIcons.calendarRange,
                    title: context.l10n.heatmap_rolling,
                    subtitle: context.l10n.heatmap_rolling_sub,
                    trailing: Segmented(
                      options: [context.l10n.off, context.l10n.on],
                      index: settings.heatmapRolling ? 1 : 0,
                      onChanged: (i) => settings.setHeatmapRolling(i == 1),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Entrance(index: 6, child: SectionLabel(context.l10n.prefs_habits)),
          Entrance(
            index: 7,
            child: Card(
              child: Column(
                children: [
                  SettingRow(
                    icon: LucideIcons.activity,
                    title: context.l10n.just_tracking_option,
                    subtitle: context.l10n.just_tracking_option_sub,
                    trailing: Segmented(
                      options: [context.l10n.off, context.l10n.on],
                      index: settings.trackingOption ? 1 : 0,
                      onChanged: (i) => settings.setTrackingOption(i == 1),
                    ),
                  ),
                  settingsDivider(context),
                  SettingRow(
                    icon: LucideIcons.mountain,
                    title: context.l10n.difficulty_option,
                    subtitle: context.l10n.difficulty_option_sub,
                    trailing: Segmented(
                      options: [context.l10n.off, context.l10n.on],
                      index: settings.difficultyOption ? 1 : 0,
                      onChanged: (i) => settings.setDifficultyOption(i == 1),
                    ),
                  ),
                  settingsDivider(context),
                  SettingRow(
                    icon: LucideIcons.heartHandshake,
                    title: context.l10n.second_chances,
                    subtitle: context.l10n.second_chances_sub,
                    trailing: Segmented(
                      options: [context.l10n.off, context.l10n.on],
                      index: settings.secondChances ? 1 : 0,
                      onChanged: (i) =>
                          SettingsActions.setSecondChances(context, i == 1),
                    ),
                  ),
                  settingsDivider(context),
                  SettingRow(
                    icon: LucideIcons.bellOff,
                    title: context.l10n.quiet_when_done,
                    subtitle: context.l10n.quiet_when_done_sub,
                    trailing: Segmented(
                      options: [context.l10n.off, context.l10n.on],
                      index: settings.quietWhenDone ? 1 : 0,
                      onChanged: (i) =>
                          SettingsActions.toggleQuietWhenDone(context, i == 1),
                    ),
                  ),
                  settingsDivider(context),
                  SettingRow(
                    icon: LucideIcons.trophy,
                    title: context.l10n.streak_alerts,
                    subtitle: context.l10n.streak_alerts_sub,
                    trailing: Segmented(
                      options: [context.l10n.off, context.l10n.on],
                      index: settings.streakAlerts ? 1 : 0,
                      onChanged: (i) => settings.setStreakAlerts(i == 1),
                    ),
                  ),
                  settingsDivider(context),
                  SettingRow(
                    icon: LucideIcons.shieldCheck,
                    title: context.l10n.confirm_undo,
                    subtitle: context.l10n.confirm_undo_sub,
                    trailing: Segmented(
                      options: [context.l10n.off, context.l10n.on],
                      index: settings.confirmUndo ? 1 : 0,
                      onChanged: (i) => settings.setConfirmUndo(i == 1),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Entrance(index: 8, child: SectionLabel(context.l10n.prefs_features)),
          Entrance(
            index: 9,
            child: Card(
              child: Column(
                children: [
                  if (DeskIslandHost.supported) ...[
                    SettingRow(
                      icon: LucideIcons.panelTopOpen,
                      title: context.l10n.desk_island,
                      subtitle: context.l10n.desk_island_sub,
                      trailing: Segmented(
                        options: [context.l10n.off, context.l10n.on],
                        index: settings.deskIsland ? 1 : 0,
                        onChanged: (i) => settings.setDeskIsland(i == 1),
                      ),
                    ),
                    settingsDivider(context),
                    SettingRow(
                      icon: LucideIcons.minimize2,
                      title: context.l10n.tray_minimize,
                      subtitle: context.l10n.tray_minimize_sub,
                      trailing: Segmented(
                        options: [context.l10n.off, context.l10n.on],
                        index: settings.minimizeToTray ? 1 : 0,
                        onChanged: (i) => settings.setMinimizeToTray(i == 1),
                      ),
                    ),
                    settingsDivider(context),
                    SettingRow(
                      icon: LucideIcons.squareX,
                      title: context.l10n.tray_close,
                      subtitle: context.l10n.tray_close_sub,
                      trailing: Segmented(
                        options: [context.l10n.off, context.l10n.on],
                        index: settings.closeToTray ? 1 : 0,
                        onChanged: (i) => settings.setCloseToTray(i == 1),
                      ),
                    ),
                    settingsDivider(context),
                    SettingRow(
                      icon: LucideIcons.power,
                      title: context.l10n.start_with_windows,
                      subtitle: context.l10n.start_with_windows_sub,
                      trailing: Segmented(
                        options: [context.l10n.off, context.l10n.on],
                        index: settings.startWithWindows ? 1 : 0,
                        onChanged: (i) => settings.setStartWithWindows(i == 1),
                      ),
                    ),
                    settingsDivider(context),
                  ],
                  SettingRow(
                    icon: LucideIcons.timer,
                    title: context.l10n.focus,
                    subtitle: context.l10n.focus_enable_sub,
                    trailing: Segmented(
                      options: [context.l10n.off, context.l10n.on],
                      index: settings.focusEnabled ? 1 : 0,
                      onChanged: (i) => settings.setFocusEnabled(i == 1),
                    ),
                  ),
                  if (settings.focusEnabled) ...[
                    settingsDivider(context),
                    PickerRow(
                      icon: LucideIcons.target,
                      title: context.l10n.focus_daily_goal,
                      subtitle: context.l10n.focus_daily_goal_sub,
                      value: settings.focusDailyGoal == 0
                          ? context.l10n.off
                          : context.l10n.minutes_short(
                              '${settings.focusDailyGoal}',
                            ),
                      onTap: () async {
                        final value = await showNumberKeypadDialog(
                          context,
                          title: context.l10n.focus_daily_goal,
                          value: settings.focusDailyGoal.toDouble(),
                          unit: context.l10n.unit_min_short,
                          min: 0,
                        );
                        if (value != null) {
                          settings.setFocusDailyGoal(value.round());
                        }
                      },
                    ),
                  ],
                  settingsDivider(context),
                  SettingRow(
                    icon: LucideIcons.notebookPen,
                    title: context.l10n.notes,
                    subtitle: context.l10n.notes_enable_sub,
                    trailing: Segmented(
                      options: [context.l10n.off, context.l10n.on],
                      index: settings.notesEnabled ? 1 : 0,
                      onChanged: (i) => settings.setNotesEnabled(i == 1),
                    ),
                  ),
                  settingsDivider(context),
                  SettingRow(
                    icon: LucideIcons.listChecks,
                    title: context.l10n.todos,
                    subtitle: context.l10n.todos_enable_sub,
                    trailing: Segmented(
                      options: [context.l10n.off, context.l10n.on],
                      index: settings.todosEnabled ? 1 : 0,
                      onChanged: (i) => settings.setTodosEnabled(i == 1),
                    ),
                  ),
                  if (settings.todosEnabled) ...[
                    settingsDivider(context),
                    PickerRow(
                      icon: LucideIcons.stickyNote,
                      title: context.l10n.todo_style,
                      subtitle: context.l10n.todo_style_sub,
                      value: SettingsActions.todoStyles(context)[
                          settings.todoPapers ? 1 : 0],
                      onTap: () => SettingsActions.pickTodoStyle(context),
                    ),
                    settingsDivider(context),
                    SettingRow(
                      icon: LucideIcons.wandSparkles,
                      title: context.l10n.smart_titles,
                      subtitle: context.l10n.smart_titles_sub,
                      trailing: Segmented(
                        options: [context.l10n.off, context.l10n.on],
                        index: settings.smartTitles ? 1 : 0,
                        onChanged: (i) => settings.setSmartTitles(i == 1),
                      ),
                    ),
                  ],
                  settingsDivider(context),
                  PickerRow(
                    icon: LucideIcons.calendarClock,
                    title: context.l10n.plan_day,
                    subtitle: context.l10n.plan_day_sub,
                    value: SettingsActions.planOptions(context)[
                        settings.planChoice],
                    onTap: () => SettingsActions.pickPlan(context),
                  ),
                  settingsDivider(context),
                  SettingRow(
                    icon: LucideIcons.sofa,
                    title: context.l10n.gamification_beta,
                    subtitle: context.l10n.island_enable_sub,
                    trailing: Segmented(
                      options: [context.l10n.off, context.l10n.on],
                      index: settings.islandEnabled ? 1 : 0,
                      onChanged: (i) => settings.setIslandEnabled(i == 1),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Entrance(index: 10, child: SectionLabel(context.l10n.prefs_privacy)),
          Entrance(
            index: 11,
            child: Card(
              child: Column(
                children: [
                  SettingRow(
                    icon: LucideIcons.fingerprint,
                    title: context.l10n.app_lock,
                    subtitle: context.l10n.app_lock_sub,
                    trailing: Segmented(
                      options: [context.l10n.off, context.l10n.on],
                      index: settings.appLock ? 1 : 0,
                      onChanged: (i) =>
                          SettingsActions.toggleAppLock(context, i == 1),
                    ),
                  ),
                  if (settings.appLock) ...[
                    settingsDivider(context),
                    NavRow(
                      icon: LucideIcons.timer,
                      title: context.l10n.app_lock_delay,
                      subtitle: context.l10n.app_lock_delay_sub,
                      value: SettingsActions.appLockDelayLabels(context)[
                          SettingsActions.appLockDelayIndex(
                              settings.appLockDelay)],
                      onTap: () => showOptionSheet(
                        context,
                        title: context.l10n.app_lock_delay,
                        options: SettingsActions.appLockDelayLabels(context),
                        index: SettingsActions.appLockDelayIndex(
                          settings.appLockDelay,
                        ),
                        onSelected: (i) => settings.setAppLockDelay(
                          SettingsActions.appLockDelays[i],
                        ),
                      ),
                    ),
                    if (hasBiometricLock) settingsDivider(context),
                    if (hasBiometricLock)
                    NavRow(
                      icon: LucideIcons.keyRound,
                      title: context.l10n.app_lock_method,
                      value: settings.appLockMode == 1
                          ? context.l10n.pin_lock
                          : context.l10n.app_lock_biometric,
                      onTap: () => SettingsActions.chooseLockMethod(context),
                    ),
                    if (settings.appLockMode == 1) ...[
                      settingsDivider(context),
                      NavRow(
                        icon: LucideIcons.pencil,
                        title: context.l10n.pin_change,
                        subtitle: context.l10n.pin_lock_sub,
                        onTap: SettingsActions.changePin,
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ],
      )),
    );
  }
}

class _ClassicDataPage extends StatelessWidget {
  const _ClassicDataPage();

  @override
  Widget build(BuildContext context) {
    return _ClassicSection(
      title: context.l10n.data,
      label: context.l10n.data_sub,
      lead: ImportAppsCard(
        onTap: () => SettingsActions.importFromApp(context),
      ),
      children: [
        NavRow(
          icon: LucideIcons.upload,
          title: context.l10n.import_backup,
          subtitle: context.l10n.import_backup_sub,
          onTap: () => SettingsActions.importBackup(context),
        ),
        settingsDivider(context),
        NavRow(
          icon: LucideIcons.download,
          title: context.l10n.export_backup,
          subtitle: context.l10n.export_backup_sub,
          onTap: () => SettingsActions.exportBackup(context),
        ),
        settingsDivider(context),
        NavRow(
          icon: LucideIcons.databaseBackup,
          title: context.l10n.auto_backup,
          subtitle: SettingsActions.autoBackupSubtitle(context),
          onTap: () => SettingsActions.pickAutoBackup(context),
        ),
        if (SettingsActions.canRefresh(context)) ...[
          settingsDivider(context),
          NavRow(
            icon: LucideIcons.refreshCw,
            title: context.l10n.refresh_now,
            subtitle: context.l10n.refresh_now_sub,
            onTap: () => SettingsActions.refreshFolder(context),
          ),
        ],
        if (DataFolderActions.available) ...[
          settingsDivider(context),
          NavRow(
            icon: LucideIcons.folderInput,
            title: context.l10n.data_folder,
            subtitle: dataPath,
            onTap: () => DataFolderActions.pick(context),
          ),
        ],
        settingsDivider(context),
        NavRow(
          icon: LucideIcons.archive,
          title: context.l10n.archived_habits,
          subtitle: context.l10n.archived_habits_sub,
          onTap: () => AppNavigator.push(const ArchivedHabitsPage()),
        ),
        settingsDivider(context),
        NavRow(
          icon: LucideIcons.eraser,
          title: context.l10n.clear_progress,
          subtitle: context.l10n.clear_progress_sub,
          onTap: () => SettingsActions.clearProgress(context),
        ),
        settingsDivider(context),
        NavRow(
          icon: LucideIcons.triangleAlert,
          tint: context.tokens.danger,
          title: context.l10n.wipe_data,
          subtitle: context.l10n.wipe_data_sub,
          onTap: () => SettingsActions.wipeEverything(context),
        ),
      ],
    );
  }
}

class _ClassicSupportPage extends StatelessWidget {
  const _ClassicSupportPage();

  @override
  Widget build(BuildContext context) {
    return _ClassicSection(
      title: context.l10n.support,
      label: context.l10n.support_sub,
      after: const SupportThanks(),
      children: [
        NavRow(
          icon: LucideIcons.userPlus,
          title: context.l10n.share_friends,
          subtitle: context.l10n.share_friends_sub,
          onTap: () => SettingsActions.shareWithFriend(context),
        ),
        settingsDivider(context),
        LinkRow(
          icon: LucideIcons.star,
          title: context.l10n.github_star_row,
          subtitle: context.l10n.github_star_sub,
          onTap: () => SettingsActions.openUrl(context, kGitHubUrl),
        ),
        settingsDivider(context),
        LinkRow(
          icon: LucideIcons.coffee,
          title: context.l10n.buy_coffee,
          subtitle: context.l10n.buy_coffee_sub,
          onTap: () => SettingsActions.openUrl(context, kCoffeeUrl),
        ),
        settingsDivider(context),
        LinkRow(
          icon: LucideIcons.messageSquare,
          title: context.l10n.report_issue,
          subtitle: context.l10n.report_issue_sub,
          onTap: () => SettingsActions.openUrl(context, '$kIssuesUrl/new'),
        ),
      ],
    );
  }
}

class _AccentDot extends StatelessWidget {
  const _AccentDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: context.colors.surface, width: 2),
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: 0.45), blurRadius: 8),
        ],
      ),
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({required this.name, required this.photoPath});

  final String name;
  final String photoPath;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final filePath = photoPath.split('?').first;
    final hasPhoto = filePath.isNotEmpty && File(filePath).existsSync();

    return Column(
      children: [
        Semantics(
          button: true,
          label: context.l10n.change_photo,
          child: GestureDetector(
            onTap: () => SettingsActions.pickProfilePhoto(context),
            child: Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: scheme.surfaceContainerHighest,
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
        const SizedBox(height: 12),
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: scheme.onSurface,
          ),
        ),
        const SizedBox(height: 8),
        Semantics(
          button: true,
          child: Material(
            color: scheme.primary.withValues(alpha: 0.12),
            shape: const StadiumBorder(),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: () => SettingsActions.editProfile(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                child: Text(
                  context.l10n.edit_profile,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
