import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_theme.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/express/express_button.dart';
import 'package:streak/core/express/express_page.dart';
import 'package:streak/core/express/express_surface.dart';
import 'package:streak/core/express/express_type.dart';
import 'package:streak/core/extensions/inset_extensions.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/minimal/minimal_kit.dart';
import 'package:streak/core/routing/app_navigator.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:streak/services/health_steps.dart';

class HealthInfoPage extends StatelessWidget {
  const HealthInfoPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final points = [
      (LucideIcons.footprints, context.l10n.health_point_read),
      (LucideIcons.smartphone, context.l10n.health_point_local),
      (LucideIcons.toggleLeft, context.l10n.health_point_off),
    ];
    final minimal = context.watch<SettingsController>().isMinimalStyle;
    if (context.watch<SettingsController>().isExpressStyle) {
      return ExpressScaffold(
        title: 'Health Connect',
        subtitle: context.l10n.health_intro,
        children: [
          ExpressGroup(
            children: [
              for (final (icon, text) in points) _ExpressPoint(icon, text),
            ],
          ),
          const SizedBox(height: 22),
          ExpressButton(
            icon: LucideIcons.shieldCheck,
            label: context.l10n.health_manage,
            tone: ExpressTone.tonal,
            expand: true,
            onPressed: HealthSteps.openSettings,
          ),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: minimal ? 52 : null,
        leading: minimal
            ? IconButton(
                icon: const Icon(LucideIcons.chevronLeft),
                onPressed: () => AppNavigator.pop(),
              )
            : BackButton(onPressed: () => AppNavigator.pop()),
        title: minimal ? null : const Text('Health Connect'),
      ),
      body: ListView(
        padding: minimal
            ? context.pagePadding(20, 0, 20, 24)
            : context.pagePadding(16, 12, 16, 24),
        children: [
          if (minimal) const MinimalTitle(title: 'Health Connect'),
          Center(
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(LucideIcons.footprints, size: 32, color: scheme.primary),
            ),
          ),
          const SizedBox(height: 18),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: minimal ? 0 : 8),
            child: Text(
            context.l10n.health_intro,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              height: 1.4,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
            ),
          ),
          const SizedBox(height: 24),
          for (final (icon, text) in points)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: EdgeInsets.all(minimal ? 14 : 16),
              decoration: BoxDecoration(
                color: minimal
                    ? minimalSurface(context)
                    : Theme.of(context).cardTheme.color,
                borderRadius: BorderRadius.circular(minimal ? 22 : 24),
                border: minimal
                    ? null
                    : Border.fromBorderSide(
                        AppTheme.cardEdge(
                          Theme.of(context).brightness == Brightness.dark,
                        ),
                      ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 18, color: scheme.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      text,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.4,
                        color: context.tokens.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 14),
          if (minimal)
            MinimalButton(
              icon: LucideIcons.shieldCheck,
              label: context.l10n.health_manage,
              onPressed: HealthSteps.openSettings,
            )
          else
          FilledButton.tonalIcon(
            onPressed: HealthSteps.openSettings,
            icon: const Icon(LucideIcons.shieldCheck, size: 18),
            label: Text(context.l10n.health_manage),
          ),
        ],
      ),
    );
  }
}

class _ExpressPoint extends StatelessWidget {
  const _ExpressPoint(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final accent = context.colors.primary;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 18, 20, 18),
      decoration: BoxDecoration(
        color: expressSurface(context),
        borderRadius: ExpressSlot.of(context, BorderRadius.circular(20)),
        border: expressHairline(context),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 19, color: accent),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              text,
              style: ExpressType.body.at(
                14,
                height: 1.4,
                color: context.colors.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
