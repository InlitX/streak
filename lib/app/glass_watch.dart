import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:streak/core/database/local_store.dart';
import 'package:streak/core/utils/app_dirs.dart';
import 'package:streak/features/settings/state/settings_controller.dart';

class GlassWatch {
  GlassWatch._(this._settings);

  static const _window = 90;
  static const _fewest = 12;
  static const _windowMicros = 3000000;
  static const _slowMicros = 24000;
  static const _strikes = 3;

  final SettingsController _settings;
  final _rasters = <int>[];
  int _slow = 0;
  int _windows = 0;

  static bool _started = false;

  static void start(SettingsController settings) {
    if (_started || kDebugMode || !isMobile) return;
    if (LocalStore.setting('glassChecked', false)) return;
    _started = true;
    SchedulerBinding.instance.addTimingsCallback(GlassWatch._(settings)._read);
  }

  static bool isEnough(List<int> rasters) =>
      rasters.length >= _window ||
      rasters.length >= _fewest &&
          rasters.fold(0, (sum, micros) => sum + micros) >= _windowMicros;

  static bool isSlow(List<int> rasters) {
    final sorted = [...rasters]..sort();
    return sorted[sorted.length ~/ 2] > _slowMicros;
  }

  void _read(List<FrameTiming> timings) {
    if (_settings.isExpressStyle || _settings.isMinimalStyle || !_settings.glassEffects) {
      _rasters.clear();
      return;
    }
    for (final timing in timings) {
      _rasters.add(timing.rasterDuration.inMicroseconds);
    }
    if (!isEnough(_rasters)) return;
    _slow = isSlow(_rasters) ? _slow + 1 : 0;
    _windows++;
    _rasters.clear();
    if (_slow < _strikes && _windows < 20) return;
    SchedulerBinding.instance.removeTimingsCallback(_read);
    LocalStore.writeSetting('glassChecked', true);
    if (_slow >= _strikes) _settings.setGlassEffects(false);
  }
}
