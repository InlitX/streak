import 'dart:io';

import 'package:flutter/material.dart';
import 'package:streak/app/app_background.dart';
import 'package:streak/core/routing/morph_route.dart';
import 'package:streak/core/widgets/page_motion.dart';

abstract interface class FullWidthPage {}

class AppNavigator {
  const AppNavigator._();

  static final key = GlobalKey<NavigatorState>();

  static final paneKey = GlobalKey<NavigatorState>();

  static final paneItem = ValueNotifier<String?>(null);

  static final paneOpen = ValueNotifier<bool>(false);

  static NavigatorState? get _pane {
    final root = key.currentState;
    if (root == null || root.canPop()) return null;
    return paneKey.currentState;
  }

  static Future<T?> push<T>(
    Widget page, {
    bool fullscreenDialog = false,
    bool fade = false,
    String? name,
  }) {
    final pane = page is FullWidthPage ? null : _pane;
    final target = pane ?? key.currentState!;
    return target.push<T>(
      route(page, fullscreenDialog: fullscreenDialog, fade: fade, name: name),
    );
  }

  static Future<T?> pushRoute<T>(Route<T> route) =>
      (_pane ?? key.currentState!).push<T>(route);

  static Future<T?> morph<T>(
    Widget page, {
    required BuildContext from,
    required IconData icon,
    required Color ink,
    required Color edge,
  }) {
    final box = from.findRenderObject()! as RenderBox;
    return key.currentState!.push<T>(
      MorphRoute<T>(
        page: page,
        origin: box.localToGlobal(Offset.zero) & box.size,
        icon: icon,
        ink: ink,
        edge: edge,
      ),
    );
  }

  static void pop<T>([T? result]) {
    final root = key.currentState;
    if (root != null && root.canPop()) {
      root.pop<T>(result);
      return;
    }
    final pane = paneKey.currentState;
    if (pane != null && pane.canPop()) pane.pop<T>(result);
  }

  static void close<T>(BuildContext context, [T? result]) {
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    final navigator = Navigator.of(context);
    if (!route.isCurrent) navigator.popUntil((other) => other == route);
    navigator.pop<T>(result);
  }

  static void clearPane() {
    paneItem.value = null;
    final pane = paneKey.currentState;
    if (pane != null && pane.canPop()) pane.popUntil((route) => route.isFirst);
  }

  static bool isShowing(String name) {
    for (final navigator in [key.currentState, paneKey.currentState]) {
      if (navigator == null) continue;
      var found = false;
      navigator.popUntil((route) {
        found = found || route.settings.name == name;
        return true;
      });
      if (found) return true;
    }
    return false;
  }

  static Route<T> route<T>(
    Widget page, {
    bool fullscreenDialog = false,
    bool fade = false,
    String? name,
  }) {
    return PageRouteBuilder<T>(
      settings: RouteSettings(name: name),
      fullscreenDialog: fullscreenDialog,
      transitionDuration: const Duration(milliseconds: 340),
      reverseTransitionDuration: const Duration(milliseconds: 250),
      opaque: true,
      pageBuilder: (_, __, ___) => AppBackground(child: page),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        if (MediaQuery.disableAnimationsOf(context)) return child;
        final route = ModalRoute.of(context)! as PageRoute<T>;
        if (Platform.isIOS && !fade && !fullscreenDialog) {
          return const CupertinoPageTransitionsBuilder().buildTransitions(
            route,
            context,
            animation,
            secondaryAnimation,
            child,
          );
        }

        if (fullscreenDialog) {
          return SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 1),
              end: Offset.zero,
            ).animate(
              CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutCubic,
                reverseCurve: Curves.easeInCubic,
              ),
            ),
            child: child,
          );
        }

        if (fade) return FadeThrough(animation: animation, child: child);

        return SlideThrough(
          animation: animation,
          secondaryAnimation: secondaryAnimation,
          child: child,
        );
      },
    );
  }
}
