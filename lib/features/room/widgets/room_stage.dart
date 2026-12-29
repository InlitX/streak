import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:streak/features/room/data/room_layout.dart';
import 'package:streak/features/room/widgets/room_painter.dart';
import 'package:streak/features/room/widgets/room_sky.dart';
import 'package:streak/services/desktop_window.dart';

class RoomZoom extends ChangeNotifier {
  bool _zoomed = false;
  VoidCallback? _fit;

  bool get zoomed => _zoomed;

  void fit() => _fit?.call();

  void _set(bool value) {
    if (value == _zoomed) return;
    _zoomed = value;
    notifyListeners();
  }
}

class RoomStage extends StatefulWidget {
  const RoomStage({
    super.key,
    required this.scene,
    required this.tick,
    this.photos = const {},
    this.onTap,
    this.onLongPress,
    this.onDragStart,
    this.onDragUpdate,
    this.onDragEnd,
    this.insets = EdgeInsets.zero,
    this.zoom,
  });

  final EdgeInsets insets;
  final RoomZoom? zoom;
  final RoomScene scene;
  final ValueNotifier<int> tick;
  final Map<String, String> photos;
  final void Function(Offset room, double tolerance)? onTap;
  final void Function(Offset room, double tolerance)? onLongPress;
  final bool Function(Offset room, double tolerance)? onDragStart;
  final ValueChanged<Offset>? onDragUpdate;
  final VoidCallback? onDragEnd;

  @override
  State<RoomStage> createState() => _RoomStageState();
}

enum _Mode { none, pan, zoom, drag }

class _RoomStageState extends State<RoomStage> with TickerProviderStateMixin {
  late final AnimationController _back;
  double _backZoom = 1;
  double _backTo = 1;
  Offset? _backFocal;
  Offset _backFrom = Offset.zero;
  Offset _lastFocal = Offset.zero;

  void _fit() {
    _backTo = 1;
    _backFocal = null;
    _backZoom = _zoom;
    _backFrom = _at;
    _back.forward(from: 0);
  }

  void _settle(Offset focal) {
    final to = _snap(_zoom);
    if ((to - _zoom).abs() < 0.001) return;
    _backTo = to;
    _backFocal = focal;
    _backZoom = _zoom;
    _backFrom = _at;
    _back.forward(from: 0);
  }

  void _backStep() {
    final t = Curves.easeOutCubic.transform(_back.value);
    final focal = _backFocal;
    if (focal != null) {
      final zoom = t >= 1 ? _backTo : _backZoom + (_backTo - _backZoom) * t;
      final anchor = (focal - _backFrom) / (_base * _backZoom);
      setState(() {
        _zoom = zoom;
        _origin = _clamp(focal - anchor * (_base * zoom));
      });
      return;
    }
    final zoom = _backZoom + (1 - _backZoom) * t;
    final saved = _zoom;
    _zoom = 1;
    final goal = _clamp(Offset.zero);
    _zoom = saved;
    setState(() {
      _zoom = t >= 1 ? 1 : zoom;
      _origin = Offset.lerp(_backFrom, goal, t);
    });
  }

  final _clock = RoomSkyClock();
  final _watch = Stopwatch();
  Timer? _sky;
  double _ratio = 1;
  double _zoom = 1;
  Offset? _origin;
  Size _view = Size.zero;
  double _base = 1;
  EdgeInsets _insets = EdgeInsets.zero;
  _Mode _mode = _Mode.none;
  Offset _f0 = Offset.zero;
  Offset _o0 = Offset.zero;
  double _z0 = 1;
  double _s0 = 1;

  double get _pixel => _base * _zoom;

  void _skyReady() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    RoomSkyArt.listen(_skyReady);
    _back = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    )..addListener(_backStep);
    if (widget.scene.sky) _startSky();
    widget.zoom?._fit = _fit;
  }

  @override
  void didUpdateWidget(RoomStage old) {
    super.didUpdateWidget(old);
    if (widget.scene.sky) {
      _startSky();
    } else {
      _stopSky();
    }
  }

  void _startSky() {
    _watch.start();
    _sky ??= Timer.periodic(const Duration(milliseconds: 33), (_) {
      if (DesktopWindow.away.value || !TickerMode.getValuesNotifier(context).value.enabled) return;
      _clock.set(_watch.elapsed, widget.scene.weather == RoomWeather.rain ? 30 : 15);
    });
  }

  void _stopSky() {
    _sky?.cancel();
    _sky = null;
    _watch
      ..stop()
      ..reset();
  }

  @override
  void dispose() {
    _back.dispose();
    _stopSky();
    _clock.dispose();
    RoomSkyArt.forget(_skyReady);
    super.dispose();
  }

  Offset get _at => _origin ?? Offset.zero;

  Offset _room(Offset local) => (local - _at) / _pixel;

  double get _tolerance => 18 / _pixel;

  Offset _clamp(Offset o) {
    final w = roomWidth * _pixel;
    final h = roomHeight * _pixel;
    double axis(double value, double content, double view) {
      if (content <= view) return (view - content) / 2;
      final slack = view * 0.2;
      return value.clamp(view - content - slack, slack);
    }

    final top = widget.insets.top;
    final usable = _view.height - top - widget.insets.bottom;
    return Offset(
      (axis(o.dx, w, _view.width) * _ratio).roundToDouble() / _ratio,
      ((top + axis(o.dy - top, h, usable)) * _ratio).roundToDouble() / _ratio,
    );
  }

  double _snap(double zoom) {
    final unit = _base * _ratio;
    return ((unit * zoom).roundToDouble() / unit).clamp(1.0, 5.0);
  }

  void _layout(Size view, double ratio) {
    _ratio = ratio;
    final byWidth = (view.width - 12) / roomWidth;
    final byHeight =
        (view.height - widget.insets.vertical - 12) / roomHeight;
    final fit = byWidth < byHeight ? byWidth : byHeight;
    final physical = (fit * ratio).floorToDouble().clamp(1.0, 99.0);
    final base = physical / ratio;
    if (view != _view || base != _base || _origin == null || widget.insets != _insets) {
      _view = view;
      _base = base;
      _insets = widget.insets;
      _origin = _clamp(_origin ?? Offset.zero);
    }
  }

  void _start(ScaleStartDetails d) {
    if (_back.isAnimating) _back.stop();
    _f0 = d.localFocalPoint;
    _o0 = _at;
    _z0 = _zoom;
    _s0 = 1;
    _mode = _Mode.pan;
    final drag = widget.onDragStart;
    if (d.pointerCount == 1 && drag != null && drag(_room(d.localFocalPoint), _tolerance)) {
      _mode = _Mode.drag;
    }
  }

  void _update(ScaleUpdateDetails d) {
    if (d.pointerCount >= 2 && _mode != _Mode.zoom) {
      if (_mode == _Mode.drag) widget.onDragEnd?.call();
      _mode = _Mode.zoom;
      _f0 = d.localFocalPoint;
      _o0 = _at;
      _z0 = _zoom;
      _s0 = d.scale;
    }
    switch (_mode) {
      case _Mode.drag:
        widget.onDragUpdate?.call(_room(d.localFocalPoint));
      case _Mode.pan:
        setState(() => _origin = _clamp(_o0 + (d.localFocalPoint - _f0)));
      case _Mode.zoom:
        final z = (_z0 * d.scale / (_s0 == 0 ? 1 : _s0)).clamp(1.0, 5.0);
        final anchor = (_f0 - _o0) / (_base * _z0);
        _lastFocal = d.localFocalPoint;
        setState(() {
          _zoom = z;
          _origin = _clamp(d.localFocalPoint - anchor * (_base * z));
        });
      case _Mode.none:
        break;
    }
  }

  void _end(ScaleEndDetails d) {
    if (_mode == _Mode.drag) widget.onDragEnd?.call();
    if (_mode == _Mode.zoom) _settle(_lastFocal);
    _mode = _Mode.none;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        _layout(box.biggest, MediaQuery.devicePixelRatioOf(context));
        final zoom = widget.zoom;
        if (zoom != null) {
          final zoomed = _zoom > 1.01;
          WidgetsBinding.instance.addPostFrameCallback((_) => zoom._set(zoomed));
        }
        return ClipRect(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: widget.onTap == null
                ? null
                : (d) => widget.onTap!(_room(d.localPosition), _tolerance),
            onLongPressStart: widget.onLongPress == null
                ? null
                : (d) => widget.onLongPress!(_room(d.localPosition), _tolerance),
            onScaleStart: _start,
            onScaleUpdate: _update,
            onScaleEnd: _end,
            child: Stack(
              children: [
                Positioned.fill(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 450),
                    layoutBuilder: (current, previous) => Stack(
                      fit: StackFit.expand,
                      children: [...previous, if (current != null) current],
                    ),
                    child: widget.scene.sky
                        ? RepaintBoundary(
                            key: ValueKey(widget.scene.weather),
                            child: CustomPaint(
                              painter: RoomSkyPainter(
                                mode: roomSkyMode(widget.scene.weather),
                                clock: _clock.seconds,
                                pixel: _base,
                              ),
                            ),
                          )
                        : const SizedBox.expand(key: ValueKey('plain')),
                  ),
                ),
                Positioned.fill(
                  child: CustomPaint(
                    painter: RoomPainter(
                      scene: widget.scene,
                      tick: widget.tick,
                      photos: widget.photos,
                      origin: _at,
                      pixel: _pixel,
                    ),
                  ),
                ),
                if (widget.zoom == null)
                Positioned(
                  right: 16,
                  top: widget.insets.top + 4,
                  child: AnimatedScale(
                    scale: _zoom > 1.01 ? 1 : 0,
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutBack,
                    child: Material(
                      color: const Color(0xCC1F1C27),
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _zoom > 1.01 ? _fit : null,
                        child: const SizedBox(
                          width: 44,
                          height: 44,
                          child: Icon(LucideIcons.scan, size: 19, color: Color(0xFFF3EEE6)),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

Color roomBackdropColor(RoomWeather weather) {
  if (weather == RoomWeather.rain) return const Color(0xFF1D232B);
  if (weather == RoomWeather.night) return const Color(0xFF12162A);
  final hour = DateTime.now().hour;
  if (hour >= 6 && hour < 9) return const Color(0xFF2C2433);
  if (hour >= 18 && hour < 21) return const Color(0xFF2D2232);
  return const Color(0xFF26222E);
}
