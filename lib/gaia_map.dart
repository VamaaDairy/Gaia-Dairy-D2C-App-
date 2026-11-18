import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models.dart';
import 'store/map.dart';
import 'theme.dart';

/// What a marker shows: the rider on their scooter, the customer's door, or a plain dot.
enum MarkerKind { rider, home, dot }

/// Something on the map. [heading] (degrees, 0 = north) turns the rider's badge the way they ride.
class MapMarker {
  const MapMarker(this.point, this.color, {this.radius = 9, this.kind = MarkerKind.dot, this.heading});
  const MapMarker.rider(this.point, {this.heading})
      : kind = MarkerKind.rider,
        color = Brand.accent,
        radius = 0;
  const MapMarker.home(this.point, {this.color = const Color(0xFF2E8B3D)})
      : kind = MarkerKind.home,
        radius = 0,
        heading = null;

  final GeoPoint point;
  final Color color;
  final double radius;
  final MarkerKind kind;
  final double? heading;
}

String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

/// The Ola map with icon markers and an optional route line. Shows a quiet note instead when maps are not switched on.
class GaiaMap extends ConsumerStatefulWidget {
  const GaiaMap({super.key, required this.markers, this.route = const [], this.height = 220, this.radius = 16, this.follow, this.padding = const EdgeInsets.all(72),
    this.followHeading,
    this.compassPosition = CompassViewPosition.topLeft,
    this.compassMargin = const math.Point(12, 12),
    this.onUserMove,
  });

  final List<MapMarker> markers;
  final List<GeoPoint> route;
  final double height;
  final double radius;

  /// Turn-by-turn mode: keep the camera close on this point (the rider) instead of fitting everything.
  final GeoPoint? follow;

  /// Direction of travel (degrees, 0 = north) while following: the map turns so the road ahead points up.
  final double? followHeading;

  /// Where the compass sits. It shows once the map is turned; tapping it points the map north again.
  final CompassViewPosition compassPosition;
  final math.Point<num> compassMargin;

  /// Called when the person touches the map (e.g. to stop following them while they look around).
  final VoidCallback? onUserMove;

  /// Room kept clear around everything when the camera fits the markers and route
  /// (e.g. more at the bottom when a panel covers the map).
  final EdgeInsets padding;

  @override
  ConsumerState<GaiaMap> createState() => _GaiaMapState();
}

class _GaiaMapState extends ConsumerState<GaiaMap> {
  MapLibreMapController? _c;
  bool _styleReady = false;
  bool _fitted = false;
  bool _drawing = false;
  bool _again = false;
  Line? _line;
  final List<(MarkerKind, Symbol?, Circle?)> _marks = [];
  String _lastFit = '';

  /// Last direction used while following, kept when the phone is standing still (no heading).
  double _bearing = 0;

  /// Following just ended: true when the person touched the map, so the camera stays where they put it.
  bool _touched = false;
  bool _wasFollowing = false;

  /// Which way the map is turned right now (degrees clockwise from north).
  double get _viewBearing => widget.follow != null ? _bearing : (_c?.cameraPosition?.bearing ?? 0);
  double _drawnBearing = 0;

  /// The map was turned by hand: turn the rider's arrow to match.
  Future<void> _onCameraIdle() async {
    final c = _c;
    if (c == null || !_styleReady || (_viewBearing - _drawnBearing).abs() < 1) return;
    _drawnBearing = _viewBearing;
    for (var i = 0; i < _marks.length && i < widget.markers.length; i++) {
      final m = widget.markers[i];
      if (m.kind == MarkerKind.rider && _marks[i].$2 != null) await c.updateSymbol(_marks[i].$2!, _symbol(m));
    }
  }

  /// The customer moved or zoomed the map: leave the camera where they put it until they tap re-centre.
  bool _userMoved = false;

  Future<void> _zoom(double by) async {
    _userMoved = true;
    await _c?.animateCamera(by > 0 ? CameraUpdate.zoomIn() : CameraUpdate.zoomOut());
  }

  Future<void> _recentre() async {
    final c = _c;
    if (c == null) return;
    _userMoved = false;
    _fitted = false;
    _lastFit = '';
    await _camera(c);
  }

  @override
  void didUpdateWidget(GaiaMap old) {
    super.didUpdateWidget(old);
    // the screen rebuilds on every GPS tick and refresh; only touch the native map when something it shows changed
    if (_sameContent(old)) return;
    _draw();
  }

  bool _sameContent(GaiaMap old) {
    final a = old.markers, b = widget.markers;
    if (a.length != b.length || old.route.length != widget.route.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].kind != b[i].kind || a[i].point.lat != b[i].point.lat || a[i].point.lng != b[i].point.lng || a[i].heading != b[i].heading || a[i].color != b[i].color) return false;
    }
    for (var i = 0; i < widget.route.length; i++) {
      if (old.route[i].lat != widget.route[i].lat || old.route[i].lng != widget.route[i].lng) return false;
    }
    if (old.followHeading != widget.followHeading) return false;
    final f = old.follow, g = widget.follow;
    return (f == null && g == null) || (f != null && g != null && f.lat == g.lat && f.lng == g.lng);
  }

  /// Our marker pictures, drawn once in Flutter and handed to the map as images.
  Future<void> _addImages(MapLibreMapController c) async {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    await c.addImage('gaia-rider', await riderMarkerPng(dpr));
    await c.addImage('gaia-home', await homeMarkerPng(dpr, const Color(0xFF2E8B3D)));
  }

  /// Draws or moves things on the map. Markers are updated in place so they glide instead of blinking.
  Future<void> _draw() async {
    final c = _c;
    if (c == null || !_styleReady) return;
    if (_drawing) {
      _again = true;
      return;
    }
    _drawing = true;
    try {
      if (widget.follow != null && widget.followHeading != null) _bearing = widget.followHeading!;
      _drawnBearing = _viewBearing;
      // route
      final geo = [for (final p in widget.route) LatLng(p.lat, p.lng)];
      if (geo.length > 1) {
        if (_line == null) {
          _line = await c.addLine(LineOptions(geometry: geo, lineColor: _hex(Brand.accent), lineWidth: 6, lineOpacity: 0.9, lineJoin: 'round'));
        } else {
          await c.updateLine(_line!, LineOptions(geometry: geo));
        }
      } else if (_line != null) {
        await c.removeLine(_line!);
        _line = null;
      }

      // markers: same kinds in the same order -> move them; otherwise start over
      final want = widget.markers;
      final same = want.length == _marks.length && [for (var i = 0; i < want.length; i++) want[i].kind == _marks[i].$1].every((x) => x);
      if (!same) {
        for (final m in _marks) {
          if (m.$2 != null) await c.removeSymbol(m.$2!);
          if (m.$3 != null) await c.removeCircle(m.$3!);
        }
        _marks.clear();
        for (final m in want) {
          if (m.kind == MarkerKind.dot) {
            _marks.add((m.kind, null, await c.addCircle(_circle(m))));
          } else {
            _marks.add((m.kind, await c.addSymbol(_symbol(m)), null));
          }
        }
      } else {
        for (var i = 0; i < want.length; i++) {
          final m = want[i];
          if (_marks[i].$2 != null) await c.updateSymbol(_marks[i].$2!, _symbol(m));
          if (_marks[i].$3 != null) await c.updateCircle(_marks[i].$3!, _circle(m));
        }
      }
      await _camera(c);
    } finally {
      _drawing = false;
    }
    if (_again) {
      _again = false;
      await _draw();
    }
  }

  SymbolOptions _symbol(MapMarker m) => SymbolOptions(
        geometry: LatLng(m.point.lat, m.point.lng),
        iconImage: m.kind == MarkerKind.rider ? 'gaia-rider' : 'gaia-home',
        iconSize: 1,
        // the pin's tip sits on the spot; the rider badge is centred on them
        iconAnchor: m.kind == MarkerKind.home ? 'bottom' : 'center',
        // symbols turn with the screen, not the map: take the map's own turn off so the arrow points down the road
        iconRotate: m.kind == MarkerKind.rider ? ((m.heading ?? 0) - _viewBearing) % 360 : 0,
      );

  CircleOptions _circle(MapMarker m) => CircleOptions(
        geometry: LatLng(m.point.lat, m.point.lng),
        circleColor: _hex(m.color),
        circleRadius: m.radius,
        circleStrokeColor: '#FFFFFF',
        circleStrokeWidth: 3,
      );

  Future<void> _camera(MapLibreMapController c, {bool force = false}) async {
    if (_userMoved) return;
    final f = widget.follow;
    if (f != null) {
      // navigation view: close in, tilted, the way the rider is going at the top of the screen
      _wasFollowing = true;
      _touched = false;
      if (widget.followHeading != null) _bearing = widget.followHeading!;
      await c.animateCamera(
        CameraUpdate.newCameraPosition(CameraPosition(target: LatLng(f.lat, f.lng), zoom: 17, bearing: _bearing, tilt: 50)),
        duration: const Duration(milliseconds: 900),
      );
      return;
    }
    if (_wasFollowing) {
      // following ended: show the whole trip again (flat, north up) unless they moved the map themselves
      _wasFollowing = false;
      if (!_touched) force = true;
    }
    final pts = [...widget.markers.map((m) => m.point), ...widget.route];
    if (pts.isEmpty) return;
    var s = pts.first.lat, n = s, w = pts.first.lng, e = w;
    for (final p in pts) {
      s = math.min(s, p.lat);
      n = math.max(n, p.lat);
      w = math.min(w, p.lng);
      e = math.max(e, p.lng);
    }
    // only re-fit when what has to be in view really changed (not on every GPS tick)
    final key = [s, n, w, e].map((v) => v.toStringAsFixed(3)).join(',');
    if (!force && _fitted && key == _lastFit) return;
    _fitted = true;
    _lastFit = key;
    // one spot, or the rider already at the door: the neighbourhood, not the street
    if (pts.length == 1 || (n - s < 0.002 && e - w < 0.002)) {
      await c.animateCamera(CameraUpdate.newLatLngZoom(LatLng((s + n) / 2, (w + e) / 2), 14));
      return;
    }
    final p = widget.padding;
    await c.animateCamera(CameraUpdate.newLatLngBounds(LatLngBounds(southwest: LatLng(s, w), northeast: LatLng(n, e)), left: p.left, top: p.top, right: p.right, bottom: p.bottom));
  }

  @override
  Widget build(BuildContext context) {
    final map = ref.watch(mapProvider);
    final first = widget.follow ?? (widget.markers.isNotEmpty ? widget.markers.first.point : const GeoPoint(21.25, 81.63));
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: !map.enabled
            ? Container(
                color: Brand.surface,
                alignment: Alignment.center,
                padding: const EdgeInsets.all(16),
                child: map.pending
                    ? const _Loading()
                    : const Text('Live map is not available right now.', textAlign: TextAlign.center, style: TextStyle(color: Brand.muted)),
              )
            : Stack(children: [
                Positioned.fill(child: Listener(
                // any touch on the map means the customer is looking around: stop re-fitting the camera
                onPointerDown: (_) {
                  _userMoved = true;
                  _touched = true;
                  widget.onUserMove?.call();
                },
                child: MapLibreMap(
                styleString: map.styleUrl,
                initialCameraPosition: CameraPosition(target: LatLng(first.lat, first.lng), zoom: 13),
                // the map gets pinch, drag and double-tap itself, even inside a scrolling page
                gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)},
                minMaxZoomPreference: const MinMaxZoomPreference(5, 18),
                compassEnabled: true,
                  compassViewPosition: widget.compassPosition,
                  compassViewMargins: widget.compassMargin,
                // the attribution (i) sits above whatever card rests on the map's bottom edge
                attributionButtonMargins: const math.Point(12, 72),
                rotateGesturesEnabled: true,
                  trackCameraPosition: true,
                  onCameraIdle: _onCameraIdle,
                tiltGesturesEnabled: true,
                onMapCreated: (c) => _c = c,
                onStyleLoadedCallback: () async {
                  final c = _c;
                  if (c == null) return;
                  // a new style forgets everything that was on it
                  _line = null;
                  _marks.clear();
                  _fitted = false;
                  try {
                    await _addImages(c);
                    // the rider and the door are always drawn, even over street names
                    await c.setSymbolIconAllowOverlap(true);
                    await c.setSymbolIconIgnorePlacement(true);
                  } catch (_) {
                    // marker pictures failed: still show the map rather than "Loading map…" for ever
                  }
                  _styleReady = true;
                  if (mounted) setState(() {});
                  await _draw();
                },
              ))),
                // zoom in / out and back to the order, for one-handed use
                if (_styleReady)
                  Positioned(
                    right: 12,
                    top: 12,
                    child: Column(children: [
                      _MapButton(icon: Icons.add_rounded, tooltip: 'Zoom in', onTap: () => _zoom(1)),
                      const SizedBox(height: 8),
                      _MapButton(icon: Icons.remove_rounded, tooltip: 'Zoom out', onTap: () => _zoom(-1)),
                      const SizedBox(height: 8),
                      _MapButton(icon: Icons.my_location_rounded, tooltip: 'Back to my order', onTap: _recentre),
                    ]),
                  ),
                // the native map view is black until its style arrives (slow on mobile data)
                if (!_styleReady) const Positioned.fill(child: ColoredBox(color: Brand.surface, child: Center(child: _Loading()))),
              ]),
      ),
    );
  }
}

class _MapButton extends StatelessWidget {
  const _MapButton({required this.icon, required this.tooltip, required this.onTap});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Brand.page,
        shape: const CircleBorder(side: BorderSide(color: Brand.line)),
        elevation: 2,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Tooltip(message: tooltip, child: SizedBox(width: 42, height: 42, child: Icon(icon, color: Brand.accent, size: 22))),
        ),
      );
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.5, color: Brand.accent)),
        SizedBox(height: 10),
        Text('Loading map…', style: TextStyle(color: Brand.muted, fontWeight: FontWeight.w600)),
      ]);
}

// ---- marker pictures ----

const _iconFont = 'MaterialIcons';

void _glyph(Canvas canvas, IconData icon, Offset centre, double size, Color color) {
  final tp = TextPainter(
    text: TextSpan(text: String.fromCharCode(icon.codePoint), style: TextStyle(fontFamily: _iconFont, fontSize: size, color: color, height: 1)),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas, centre - Offset(tp.width / 2, tp.height / 2));
}

Future<Uint8List> _png(double w, double h, double dpr, void Function(Canvas c) paint) async {
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec)..scale(dpr);
  paint(canvas);
  final img = await rec.endRecording().toImage((w * dpr).ceil(), (h * dpr).ceil());
  final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

/// The rider: a blue disc with a scooter, a white ring, and a small arrow showing which way they face.
Future<Uint8List> riderMarkerPng(double dpr) => _png(52, 52, dpr, (c) {
      const centre = Offset(26, 28);
      c.drawCircle(centre + const Offset(0, 1.5), 18, Paint()..color = const Color(0x40000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
      c.drawCircle(centre, 18, Paint()..color = Colors.white);
      c.drawCircle(centre, 15, Paint()..color = Brand.accent);
      // heading arrow on the ring
      final arrow = Path()
        ..moveTo(26, 2)
        ..lineTo(32, 11)
        ..lineTo(20, 11)
        ..close();
      c.drawPath(arrow, Paint()..color = Brand.accent);
      c.drawPath(arrow, Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5);
      _glyph(c, Icons.two_wheeler, centre, 19, Colors.white);
    });

/// The customer's door: a map pin with a house in it; its tip marks the exact spot.
Future<Uint8List> homeMarkerPng(double dpr, Color color) => _png(44, 56, dpr, (c) {
      const r = 18.0;
      const centre = Offset(22, 21);
      // one teardrop outline: round head, sides running down into the tip
      const gap = 0.7; // half the angle (radians) the tip takes out of the bottom of the circle
      final pin = Path()
        ..arcTo(Rect.fromCircle(center: centre, radius: r), math.pi / 2 + gap, 2 * math.pi - 2 * gap, true)
        ..lineTo(22, 54)
        ..close();
      c.drawPath(pin.shift(const Offset(0, 1.5)), Paint()..color = const Color(0x40000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
      c.drawPath(pin, Paint()..color = color);
      c.drawPath(pin, Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5);
      c.drawCircle(centre, 12, Paint()..color = Colors.white);
      _glyph(c, Icons.home_rounded, centre, 17, color);
    });
