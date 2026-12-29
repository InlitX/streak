import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:streak/services/notification_service.dart';

class DesktopWindow {
  const DesktopWindow._();

  static const _channel = MethodChannel('streak/window');

  static final away = ValueNotifier<bool>(false);

  static (bool, bool)? _tray;
  static bool? _autostart;
  static bool _listening = false;

  static void _listen() {
    if (_listening) return;
    _listening = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'away') away.value = call.arguments == true;
      return null;
    });
  }

  static Future<void> setAutostart(bool on) async {
    if (!Platform.isWindows || _autostart == on) return;
    final fresh = _autostart != null;
    _autostart = on;
    if (!on && !fresh) return;
    try {
      await _channel.invokeMethod<void>('autostart', {
        'on': on,
        'fresh': fresh,
      });
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }

  static Future<void> setTray(bool on, {bool close = false}) async {
    if (!Platform.isWindows || _tray == (on, close)) return;
    _listen();
    _tray = (on, close);
    try {
      final strings = await NotificationService().localizations();
      await _channel.invokeMethod<void>('tray', {
        'on': on,
        'close': close,
        'open': strings.desk_island_open,
        'quit': strings.tray_quit,
      });
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }

  static Future<void> setFullscreen(bool on) async {
    if (!Platform.isWindows && !Platform.isLinux && !Platform.isMacOS) return;
    try {
      await _channel.invokeMethod<void>('fullscreen', on);
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    }
  }
}
