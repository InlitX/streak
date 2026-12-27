import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class FocusAction {
  const FocusAction({required this.kind, required this.at});

  final String kind;
  final DateTime at;

  static const pause = 'pause';
  static const resume = 'resume';
  static const stop = 'stop';
  static const minute = 'minute';
  static const skip = 'skip';
  static const next = 'next';
}

class FocusService {
  const FocusService._();

  static const _channel = MethodChannel('streak/focus');

  static Future<void> Function()? onPending;

  static bool get _available => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  static void listen() {
    if (!_available) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'pending') await onPending?.call();
      return null;
    });
  }

  static Future<void> show({
    required String habitId,
    required String title,
    required String state,
    required String phase,
    required bool running,
    required bool done,
    required bool countDown,
    required int seconds,
    required int anchor,
    required int total,
    required String channelName,
    required String pauseLabel,
    required String resumeLabel,
    required String stopLabel,
    required String continueLabel,
    required String skipLabel,
    required String minuteLabel,
    required String endTitle,
    required String endBody,
    required bool hold,
    required bool vibrate,
    required List<Map<String, Object>> upcoming,
  }) =>
      _invoke('show', {
        'habitId': habitId,
        'title': title,
        'state': state,
        'phase': phase,
        'running': running,
        'done': done,
        'countDown': countDown,
        'seconds': seconds,
        'anchor': anchor,
        'total': total,
        'channelName': channelName,
        'pauseLabel': pauseLabel,
        'resumeLabel': resumeLabel,
        'stopLabel': stopLabel,
        'continueLabel': continueLabel,
        'skipLabel': skipLabel,
        'minuteLabel': minuteLabel,
        'endTitle': endTitle,
        'endBody': endBody,
        'hold': hold,
        'vibrate': vibrate,
        'upcoming': upcoming,
      });

  static Future<void> vibrate({bool trial = false}) async {
    if (Platform.isAndroid) await _invoke('vibrate', {'trial': trial});
  }

  static Future<void> hide() => _invoke('hide', const {});

  static Future<List<FocusAction>> drain() async {
    if (!_available) return const [];
    try {
      final raw = await _channel.invokeListMethod<Object?>('drain');
      if (raw == null) return const [];
      return [
        for (final entry in raw)
          _actionFrom(Map<String, dynamic>.from(entry! as Map)),
      ];
    } catch (e) {
      debugPrint('Focus service drain failed: $e');
      return const [];
    }
  }

  static FocusAction _actionFrom(Map<String, dynamic> map) => FocusAction(
        kind: (map['kind'] ?? '') as String,
        at: DateTime.fromMillisecondsSinceEpoch(((map['at'] ?? 0) as num).toInt()),
      );

  static Future<void> _invoke(String method, Map<String, Object> arguments) async {
    if (!_available) return;
    try {
      await _channel.invokeMethod(method, arguments);
    } catch (e) {
      debugPrint('Focus service $method failed: $e');
    }
  }
}
