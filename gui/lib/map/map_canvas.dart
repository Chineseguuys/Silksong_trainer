import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'map_data.dart';

typedef MapCanvasKey = GlobalKey<MapCanvasState>;

class MapCanvas extends StatefulWidget {
  const MapCanvas({
    super.key,
    required this.data,
    required this.mapImage,
    required this.icons,
    required this.enabledCats,
    required this.done,
    required this.hideDone,
    required this.query,
    required this.selectedId,
    required this.onSelect,
    required this.onToggleDone,
    required this.onBackgroundTap,
    this.playerPosition,
    this.playerIcon,
    this.onUserPan,
  });

  final MapData data;
  final ui.Image? mapImage;
  final Map<String, ui.Image> icons;
  final Set<String> enabledCats;
  final Set<String> done;
  final bool hideDone;
  final String query;
  final String? selectedId;
  final ValueChanged<String> onSelect;
  final ValueChanged<String> onToggleDone;
  final VoidCallback onBackgroundTap;
  final Offset? playerPosition;
  final ui.Image? playerIcon;
  final VoidCallback? onUserPan;

  @override
  State<MapCanvas> createState() => MapCanvasState();
}

class MapCanvasState extends State<MapCanvas> {
  static const double _minWidth = 6.0;
  static const double _maxWidth = 110.0;

  Rect _view = Rect.zero;
  Size _size = Size.zero;

  int? _activePointer;
  Offset _downPos = Offset.zero;
  Rect? _startView;
  bool _moved = false;
  bool _dragging = false;

  String? _lastTapId;
  DateTime? _lastTapAt;

  MapCanvasState();

  @override
  void initState() {
    super.initState();
    _view = widget.data.baseView;
  }

  void zoomBy(double factor) {
    if (_size.isEmpty) return;
    _zoomAt(Offset(_size.width / 2, _size.height / 2), factor);
  }

  void resetView() {
    setState(() => _view = widget.data.baseView);
  }

  void focusOn(MapItem item) {
    centerOn(Offset(item.x, item.y));
  }

  /// Center the view on a map-space point, zooming in to a readable room
  /// scale if the current view is wider than that.
  void centerOn(Offset point) {
    final base = widget.data.baseView;
    final w = math.min(_view.width, 16.0);
    final h = w * base.height / base.width;
    setState(() {
      _view = Rect.fromCenter(
        center: point,
        width: w,
        height: h,
      );
    });
  }

  /// Keep following a moving point (e.g. the player marker) without changing
  /// the zoom level the user chose.
  void panTo(Offset point) {
    if (_size.isEmpty) return;
    setState(() {
      _view = Rect.fromCenter(
        center: point,
        width: _view.width,
        height: _view.height,
      );
    });
  }

  double _scaleFor(Size size, Rect view) {
    if (view.width <= 0 || view.height <= 0) return 1;
    return math.min(size.width / view.width, size.height / view.height);
  }

  Offset _offsetFor(Size size, Rect view, double scale) {
    return Offset(
      (size.width - view.width * scale) / 2,
      (size.height - view.height * scale) / 2,
    );
  }

  Offset _screenToMap(Offset local) {
    final s = _scaleFor(_size, _view);
    final off = _offsetFor(_size, _view, s);
    return Offset(
      (local.dx - off.dx) / s + _view.left,
      (local.dy - off.dy) / s + _view.top,
    );
  }

  bool _isVisible(MapItem item) {
    if (!widget.enabledCats.contains(item.cat)) return false;
    if (widget.hideDone && widget.done.contains(item.id)) return false;
    final q = widget.query.trim().toLowerCase();
    if (q.isNotEmpty && !item.haystack.contains(q)) return false;
    return true;
  }

  MapItem? _hitTest(Offset local) {
    if (_size.isEmpty) return null;
    final p = _screenToMap(local);
    // Marker size is tied to the view width so it stays constant on screen
    // while zooming (matching the map labels and _MapPainter's markers).
    final markerScale = _view.width / 45;
    final radius = 0.6 * markerScale;
    var bestDist = radius * radius;
    MapItem? best;
    for (final item in widget.data.orderedItems) {
      if (!_isVisible(item)) continue;
      final dx = item.x - p.dx;
      final dy = item.y - p.dy;
      final d = dx * dx + dy * dy;
      if (d <= bestDist) {
        bestDist = d;
        best = item;
      }
    }
    return best;
  }

  void _zoomAt(Offset local, double factor) {
    if (_size.isEmpty) return;
    final p = _screenToMap(local);
    final v = _view;
    final newWidth = (v.width * factor).clamp(_minWidth, _maxWidth).toDouble();
    final k = newWidth / v.width;
    final newLeft = p.dx - (p.dx - v.left) * k;
    final newTop = p.dy - (p.dy - v.top) * k;
    setState(() {
      _view = Rect.fromLTWH(newLeft, newTop, newWidth, v.height * k);
    });
  }

  void _onPointerDown(PointerDownEvent e) {
    if (e.kind == PointerDeviceKind.mouse && (e.buttons & kPrimaryButton) == 0) {
      return;
    }
    _activePointer = e.pointer;
    _downPos = e.localPosition;
    _startView = _view;
    _moved = false;
  }

  void _onPointerMove(PointerMoveEvent e) {
    if (e.pointer != _activePointer || _startView == null) return;
    final delta = e.localPosition - _downPos;
    if (!_moved && delta.distance < 4) return;
    if (!_moved) {
      _moved = true;
      setState(() => _dragging = true);
      widget.onUserPan?.call();
    }
    final s = _scaleFor(_size, _startView!);
    if (s <= 0) return;
    setState(() {
      _view = Rect.fromLTWH(
        _startView!.left - delta.dx / s,
        _startView!.top - delta.dy / s,
        _startView!.width,
        _startView!.height,
      );
    });
  }

  void _onPointerUp(PointerUpEvent e) {
    if (e.pointer != _activePointer) return;
    final wasMoved = _moved;
    _activePointer = null;
    _moved = false;
    _startView = null;
    if (_dragging) setState(() => _dragging = false);
    if (wasMoved) return;

    final hit = _hitTest(e.localPosition);
    if (hit != null) {
      final now = DateTime.now();
      final isDouble = _lastTapId == hit.id &&
          _lastTapAt != null &&
          now.difference(_lastTapAt!) < const Duration(milliseconds: 350);
      if (isDouble) {
        _lastTapId = null;
        _lastTapAt = null;
        widget.onToggleDone(hit.id);
      } else {
        _lastTapId = hit.id;
        _lastTapAt = now;
        widget.onSelect(hit.id);
      }
    } else {
      _lastTapId = null;
      _lastTapAt = null;
      widget.onBackgroundTap();
    }
  }

  void _onPointerCancel(PointerCancelEvent e) {
    if (e.pointer != _activePointer) return;
    _activePointer = null;
    _moved = false;
    _startView = null;
    if (_dragging) setState(() => _dragging = false);
  }

  void _onPointerSignal(PointerSignalEvent e) {
    if (e is PointerScrollEvent) {
      final factor = e.scrollDelta.dy > 0 ? 1.15 : 1 / 1.15;
      _zoomAt(e.localPosition, factor);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        _size = size;
        return MouseRegion(
          cursor: _dragging
              ? SystemMouseCursors.grabbing
              : SystemMouseCursors.grab,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _onPointerDown,
            onPointerMove: _onPointerMove,
            onPointerUp: _onPointerUp,
            onPointerCancel: _onPointerCancel,
            onPointerSignal: _onPointerSignal,
            child: ClipRect(
              child: RepaintBoundary(
                child: CustomPaint(
                  size: size,
                  willChange: true,
                  painter: _MapPainter(
                    data: widget.data,
                    mapImage: widget.mapImage,
                    icons: widget.icons,
                    view: _view,
                    enabledCats: widget.enabledCats,
                    done: widget.done,
                    hideDone: widget.hideDone,
                    query: widget.query,
                    selectedId: widget.selectedId,
                    playerPosition: widget.playerPosition,
                    playerIcon: widget.playerIcon,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter({
    required this.data,
    required this.mapImage,
    required this.icons,
    required this.view,
    required this.enabledCats,
    required this.done,
    required this.hideDone,
    required this.query,
    required this.selectedId,
    this.playerPosition,
    this.playerIcon,
  });

  final MapData data;
  final ui.Image? mapImage;
  final Map<String, ui.Image> icons;
  final Rect view;
  final Set<String> enabledCats;
  final Set<String> done;
  final bool hideDone;
  final String query;
  final String? selectedId;
  final Offset? playerPosition;
  final ui.Image? playerIcon;

  static const _doneFilter = ColorFilter.matrix(<double>[
    0.08504, 0.28608, 0.02888, 0, 0,
    0.08504, 0.28608, 0.02888, 0, 0,
    0.08504, 0.28608, 0.02888, 0, 0,
    0, 0, 0, 0.4, 0,
  ]);

  static const _catColors = <String, Color>{
    'mask': Color(0xFFFF5D73),
    'spool': Color(0xFFF0E6FF),
    'flea': Color(0xFFFFB347),
    'tool': Color(0xFF4FC3F7),
    'crest': Color(0xFFC792EA),
    'ability': Color(0xFFFFD54F),
    'melody': Color(0xFF7FDBFF),
    'silkheart': Color(0xFFE53935),
    'locket': Color(0xFF80CBC4),
    'relic': Color(0xFFA1887F),
    'memento': Color(0xFFF48FB1),
    'map': Color(0xFFAED581),
    'mapper': Color(0xFF9CCC65),
    'craftmetal': Color(0xFF90A4AE),
    'paleoil': Color(0xFFFFF59D),
    'key': Color(0xFFFFCC80),
    'shards': Color(0xFFB0BEC5),
    'rosary': Color(0xFFBCAAA4),
    'bench': Color(0xFF8D6E63),
    'bellway': Color(0xFF6D9EEB),
    'tube': Color(0xFFCE93D8),
    'misc': Color(0xFF9E9E9E),
    'gate': Color(0xFF26C6DA),
    'lock': Color(0xFFFFD740),
    'fish': Color(0xFF4DB6AC),
  };

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF0B0D12),
    );

    final s = math.min(size.width / view.width, size.height / view.height);
    final off = Offset(
      (size.width - view.width * s) / 2,
      (size.height - view.height * s) / 2,
    );

    canvas.save();
    canvas.translate(off.dx, off.dy);
    canvas.scale(s);
    canvas.translate(-view.left, -view.top);

    // Base map
    if (mapImage != null) {
      final src = Rect.fromLTWH(
        0,
        0,
        mapImage!.width.toDouble(),
        mapImage!.height.toDouble(),
      );
      canvas.drawImageRect(
        mapImage!,
        src,
        data.mapRect,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }

    // Room outlines
    final roomFill = Paint()..color = const Color(0x14A0BEFF);
    final roomStroke = Paint()
      ..color = const Color(0x73A0BEFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.03;
    final cull = view.inflate(2);
    for (final room in data.rooms) {
      if (!room.rect.overlaps(cull)) continue;
      canvas.drawRect(room.rect, roomFill);
      _drawDashedRect(canvas, room.rect, roomStroke, 0.12, 0.08);
    }

    // Area labels
    final baseFont = math.max(0.32, view.width / 70);
    for (final label in data.labels) {
      if (label.sub && view.width > 25) continue;
      if (!cull.contains(Offset(label.x, label.y))) continue;
      final fontSize = baseFont * (label.sub ? 0.75 : 1);
      final tp = TextPainter(
        text: TextSpan(
          text: label.text,
          style: TextStyle(
            fontSize: fontSize,
            color: label.sub
                ? const Color(0xFF97A0B3)
                : const Color(0xFFD6C7A1),
            fontWeight: label.sub ? FontWeight.w400 : FontWeight.w600,
            letterSpacing: fontSize * 0.05,
            shadows: [
              Shadow(
                color: const Color(0xCC080A0E),
                blurRadius: fontSize * 0.18,
              ),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset(label.x - tp.width / 2, label.y - tp.height / 2),
      );
    }

    // Markers: markerScale is expressed in map units but is proportional to
    // the visible view width, so after the canvas zoom (s) the icons keep a
    // constant on-screen size at every zoom level — just like area labels.
    final markerScale = view.width / 45;
    final markerCull = view.inflate(markerScale * 2.5);
    final q = query.trim().toLowerCase();
    final dotPaint = Paint()..style = PaintingStyle.fill;
    final ringPaint = Paint()..style = PaintingStyle.stroke;

    for (final item in data.orderedItems) {
      if (!enabledCats.contains(item.cat)) continue;
      final isDone = done.contains(item.id);
      if (hideDone && isDone) continue;
      if (q.isNotEmpty && !item.haystack.contains(q)) continue;
      if (!markerCull.contains(Offset(item.x, item.y))) continue;

      final center = Offset(item.x, item.y);
      final isHint = item.cat == 'gate' || item.cat == 'lock';
      final isSelected = item.id == selectedId;
      final catColor = _catColors[item.cat] ?? const Color(0xFF9E9E9E);

      if (isSelected) {
        ringPaint
          ..color = const Color(0xFFF1DCAE)
          ..strokeWidth = 0.07 * markerScale;
        canvas.drawCircle(center, 0.52 * markerScale, ringPaint);
      } else if (isHint) {
        ringPaint
          ..color = const Color(0x80FFFFFF)
          ..strokeWidth = 0.05 * markerScale;
        _drawDashedCircle(canvas, center, 0.42 * markerScale, ringPaint);
      }

      final icon = item.icon != null ? icons[item.icon!] : null;
      if (icon != null) {
        final box = (isHint ? 0.6 : 1.0) * markerScale;
        final iw = icon.width.toDouble();
        final ih = icon.height.toDouble();
        final k = box / math.max(iw, ih);
        final dst = Rect.fromCenter(
          center: center,
          width: iw * k,
          height: ih * k,
        );
        final paint = Paint()
          ..filterQuality = FilterQuality.medium;
        if (isDone) {
          paint.colorFilter = _doneFilter;
        }
        canvas.drawImageRect(
          icon,
          Rect.fromLTWH(0, 0, iw, ih),
          dst,
          paint,
        );
      } else {
        dotPaint.color = isDone
            ? catColor.withValues(alpha: 0.4)
            : catColor;
        canvas.drawCircle(center, 0.24 * markerScale, dotPaint);
      }
    }

    // Player marker: drawn last so it stays visible above collectable icons.
    final player = playerPosition;
    if (player != null && markerCull.contains(player)) {
      _drawPlayerMarker(canvas, player, markerScale);
    }

    canvas.restore();
  }

  void _drawPlayerMarker(Canvas canvas, Offset center, double scale) {
    // Uses the same view-width-proportional scale as collectable markers, so
    // its on-screen size stays constant at every zoom level.
    final icon = playerIcon;
    if (icon != null) {
      final iw = icon.width.toDouble();
      final ih = icon.height.toDouble();
      final boxW = 2.5 * scale;
      final boxH = boxW * ih / iw;
      // Anchor Hornet's body (not the needle tip) on the player's map point.
      const anchorX = 0.32;
      const anchorY = 0.55;
      final dst = Rect.fromLTWH(
        center.dx - boxW * anchorX,
        center.dy - boxH * anchorY,
        boxW,
        boxH,
      );
      final shadowPaint = Paint()
        ..filterQuality = FilterQuality.medium
        ..colorFilter = const ColorFilter.mode(
          Color(0x66000000),
          BlendMode.srcIn,
        );
      canvas.drawImageRect(
        icon,
        Rect.fromLTWH(0, 0, iw, ih),
        dst.shift(Offset(0.05 * scale, 0.07 * scale)),
        shadowPaint,
      );
      canvas.drawImageRect(
        icon,
        Rect.fromLTWH(0, 0, iw, ih),
        dst,
        Paint()..filterQuality = FilterQuality.medium,
      );
      return;
    }

    // Fallback while the Hornet marker image is still loading.
    canvas.drawCircle(
      center,
      1.14 * scale,
      Paint()..color = const Color(0x38FF5252),
    );
    canvas.drawCircle(
      center,
      0.68 * scale,
      Paint()..color = const Color(0xC0000000),
    );
    canvas.drawCircle(
      center,
      0.57 * scale,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.12 * scale
        ..color = const Color(0xFFFFFFFF),
    );
    canvas.drawCircle(
      center,
      0.45 * scale,
      Paint()..color = const Color(0xFFFF5252),
    );
    canvas.drawCircle(
      center,
      0.14 * scale,
      Paint()..color = const Color(0xFFFFFFFF),
    );
  }

  void _drawDashedRect(
    Canvas canvas,
    Rect rect,
    Paint paint,
    double dash,
    double gap,
  ) {
    final corners = [
      rect.topLeft,
      rect.topRight,
      rect.bottomRight,
      rect.bottomLeft,
    ];
    for (var i = 0; i < 4; i++) {
      _drawDashedLine(
        canvas,
        corners[i],
        corners[(i + 1) % 4],
        paint,
        dash,
        gap,
      );
    }
  }

  void _drawDashedLine(
    Canvas canvas,
    Offset a,
    Offset b,
    Paint paint,
    double dash,
    double gap,
  ) {
    final total = (b - a).distance;
    if (total <= 0) return;
    final dir = (b - a) / total;
    var pos = 0.0;
    while (pos < total) {
      final end = math.min(pos + dash, total);
      canvas.drawLine(a + dir * pos, a + dir * end, paint);
      pos = end + gap;
    }
  }

  void _drawDashedCircle(
    Canvas canvas,
    Offset center,
    double radius,
    Paint paint,
  ) {
    const segments = 12;
    final rect = Rect.fromCircle(center: center, radius: radius);
    for (var i = 0; i < segments; i++) {
      final start = i * (2 * math.pi / segments);
      canvas.drawArc(rect, start, (2 * math.pi / segments) * 0.55, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _MapPainter oldDelegate) {
    return true;
  }
}
