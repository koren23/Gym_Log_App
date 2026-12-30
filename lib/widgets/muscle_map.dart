import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/constants/muscle_groups.dart';
import 'muscle_art_data.dart';

/// Colours of the body map, matching the usual "primary / secondary /
/// untargeted" training diagrams.
const Color kMusclePrimary = Color(0xFFE53935);
const Color kMuscleSecondary = Color(0xFFF6C026);
const Color kMuscleUntargeted = Color(0xFF3B3B3B);
const Color _kBodyFill = Color(0xFF1B1B1B);
const Color _kBodyOutline = Color(0xFF7C7C7C);

/// The illustrated body: one base picture per view plus one transparent
/// layer per muscle, loaded once from `assets/body/` and tinted on draw.
class _MuscleArt {
  _MuscleArt(this.base, this.layers);

  final Map<String, ui.Image> base;

  /// view -> muscle name -> layer picture.
  final Map<String, Map<String, ui.Image>> layers;

  static Future<_MuscleArt?>? _loading;

  static Future<_MuscleArt?> load() => _loading ??= _loadNew();

  static Future<ui.Image> _decode(String path) async {
    final data = await rootBundle.load(path);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    return (await codec.getNextFrame()).image;
  }

  static Future<_MuscleArt?> _loadNew() async {
    try {
      final base = <String, ui.Image>{};
      final layers = <String, Map<String, ui.Image>>{};
      for (final view in kMuscleArtRects.keys) {
        base[view] = await _decode('assets/body/${view}_base.png');
        layers[view] = {
          for (final name in kMuscleArtRects[view]!.keys)
            name: await _decode('assets/body/${view}_$name.png'),
        };
      }
      return _MuscleArt(base, layers);
    } catch (_) {
      return null; // falls back to the drawn figure
    }
  }
}

const double _kArtGap = 24;
const double _kArtTotalWidth = kMuscleArtWidth * 2 + _kArtGap;

/// Front and back view of a body with every muscle group painted in the
/// colour given for it in [colors]; muscles not in the map are drawn as
/// [untargeted]. Uses the illustrated art; until it has loaded (or if it
/// can't) a simple figure drawn in code stands in.
class MuscleMap extends StatefulWidget {
  const MuscleMap({
    super.key,
    required this.colors,
    this.height = 240,
    this.untargeted = kMuscleUntargeted,
  });

  final Map<MuscleGroup, Color> colors;
  final double height;
  final Color untargeted;

  @override
  State<MuscleMap> createState() => _MuscleMapState();
}

class _MuscleMapState extends State<MuscleMap> {
  _MuscleArt? _art;

  @override
  void initState() {
    super.initState();
    _MuscleArt.load().then((art) {
      if (mounted && art != null) setState(() => _art = art);
    });
  }

  @override
  Widget build(BuildContext context) {
    final art = _art;
    if (art != null) {
      return SizedBox(
        height: widget.height,
        child: AspectRatio(
          aspectRatio: _kArtTotalWidth / kMuscleArtHeight,
          child: CustomPaint(
            painter: _ArtPainter(art, widget.colors, widget.untargeted),
          ),
        ),
      );
    }
    return SizedBox(
      height: widget.height,
      child: AspectRatio(
        aspectRatio: _kViewWidth / _kViewHeight,
        child: CustomPaint(
          painter: _MuscleMapPainter(widget.colors, widget.untargeted),
        ),
      ),
    );
  }
}

class _ArtPainter extends CustomPainter {
  _ArtPainter(this.art, this.colors, this.untargeted);

  final _MuscleArt art;
  final Map<MuscleGroup, Color> colors;
  final Color untargeted;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.height / kMuscleArtHeight;
    final smooth = Paint()..filterQuality = FilterQuality.high;
    var offsetX = 0.0;
    for (final view in const ['front', 'back']) {
      final base = art.base[view]!;
      canvas.drawImageRect(
        base,
        Rect.fromLTWH(0, 0, base.width.toDouble(), base.height.toDouble()),
        Rect.fromLTWH(
          offsetX * scale,
          0,
          kMuscleArtWidth * scale,
          kMuscleArtHeight * scale,
        ),
        smooth,
      );
      for (final entry in kMuscleArtRects[view]!.entries) {
        final image = art.layers[view]![entry.key]!;
        final r = entry.value;
        final group = MuscleGroup.values.byName(entry.key);
        canvas.drawImageRect(
          image,
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
          Rect.fromLTWH(
            (offsetX + r[0]) * scale,
            r[1] * scale,
            r[2] * scale,
            r[3] * scale,
          ),
          Paint()
            ..filterQuality = FilterQuality.high
            ..colorFilter = ColorFilter.mode(
              colors[group] ?? untargeted,
              BlendMode.srcIn,
            ),
        );
      }
      offsetX += kMuscleArtWidth + _kArtGap;
    }
  }

  @override
  bool shouldRepaint(_ArtPainter old) =>
      old.art != art ||
      old.untargeted != untargeted ||
      !_sameColorMaps(old.colors, colors);
}

bool _sameColorMaps(Map<MuscleGroup, Color> a, Map<MuscleGroup, Color> b) {
  if (a.length != b.length) return false;
  for (final e in a.entries) {
    if (b[e.key] != e.value) return false;
  }
  return true;
}

const double _kViewWidth = 200;
const double _kViewHeight = 232;

class _Shape {
  const _Shape(this.group, this.path);
  final MuscleGroup group;
  final Path path;
}

Path _oval(double cx, double cy, double rx, double ry, [double deg = 0]) {
  final p = Path()
    ..addOval(Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2));
  final m = Matrix4.identity()
    ..translateByDouble(cx, cy, 0, 1)
    ..rotateZ(deg * math.pi / 180);
  return p.transform(m.storage);
}

/// Closed smooth curve through [pts] (Catmull-Rom turned into beziers).
Path _smooth(List<Offset> pts) {
  final n = pts.length;
  final path = Path()..moveTo(pts[0].dx, pts[0].dy);
  for (var i = 0; i < n; i++) {
    final p0 = pts[(i - 1 + n) % n];
    final p1 = pts[i];
    final p2 = pts[(i + 1) % n];
    final p3 = pts[(i + 2) % n];
    final c1 = p1 + (p2 - p0) / 6;
    final c2 = p2 - (p3 - p1) / 6;
    path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
  }
  return path..close();
}

List<Offset> _pts(List<double> xy) => [
  for (var i = 0; i < xy.length; i += 2) Offset(xy[i], xy[i + 1]),
];

/// The same smooth shape on both sides of the body: [xy] describes the left
/// one (x below 50), the right one is its mirror image.
List<Path> _pair(List<double> xy) => [
  _smooth(_pts(xy)),
  _smooth([for (final o in _pts(xy)) Offset(100 - o.dx, o.dy)].reversed.toList()),
];

List<Path> _ovalPair(double cx, double cy, double rx, double ry, [double d = 0]) =>
    [_oval(cx, cy, rx, ry, d), _oval(100 - cx, cy, rx, ry, -d)];

class _Capsule {
  const _Capsule(this.a, this.b, this.r);
  final Offset a;
  final Offset b;
  final double r;
}

List<_Capsule> _limbs() => [
  for (final side in [false, true]) ...[
    for (final c in const [
      _Capsule(Offset(22, 44), Offset(17, 76), 5.8), // upper arm
      _Capsule(Offset(16.5, 80), Offset(12.5, 108), 4.8), // forearm
      _Capsule(Offset(41, 126), Offset(39, 172), 10), // thigh
      _Capsule(Offset(38, 176), Offset(37, 211), 6.6), // calf
    ])
      side
          ? _Capsule(Offset(100 - c.a.dx, c.a.dy), Offset(100 - c.b.dx, c.b.dy), c.r)
          : c,
  ],
];

List<Path> _bodyParts() => [
  _oval(50, 13, 8.5, 11), // head
  Path()..addRect(const Rect.fromLTRB(45.5, 21, 54.5, 33)), // neck
  _smooth(_pts([
    50, 31, 38, 33, 27, 38, 24, 48, 30, 70, 35, 92, 34, 108, 30, 122, //
    38, 129, 50, 131, 62, 129, 70, 122, 66, 108, 65, 92, 70, 70, 76, 48,
    73, 38, 62, 33,
  ])),
  _oval(12, 115, 3.6, 5.2, 8),
  _oval(88, 115, 3.6, 5.2, -8),
  _oval(36, 219, 6.5, 3.6),
  _oval(64, 219, 6.5, 3.6),
];

List<_Shape> _frontMuscles() {
  final shapes = <_Shape>[];
  void add(MuscleGroup g, Iterable<Path> paths) {
    for (final p in paths) {
      shapes.add(_Shape(g, p));
    }
  }

  add(MuscleGroup.lateralDelt, _ovalPair(20.5, 47, 3.8, 6.4, -8));
  add(MuscleGroup.frontDelt, _ovalPair(28, 43, 5.6, 6.6, -20));
  add(MuscleGroup.upperChest, _pair([49, 37, 38, 36, 31, 40, 32, 48, 40, 50, 49, 49]));
  add(MuscleGroup.lowerChest, _pair([49, 51, 40, 52, 33, 50, 34, 58, 41, 63, 49, 62]));
  add(MuscleGroup.obliques, _pair([36, 66, 42.5, 68, 43, 106, 38, 106, 35, 88]));
  for (var row = 0; row < 4; row++) {
    final top = 66.0 + row * 11;
    for (final x in const [44.0, 50.8]) {
      add(MuscleGroup.abdominals, [
        Path()
          ..addRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(x, top, 5.2, 9.4),
              const Radius.circular(2.2),
            ),
          ),
      ]);
    }
  }
  add(MuscleGroup.biceps, _ovalPair(19.6, 58, 4.2, 11.5, 6));
  add(MuscleGroup.brachialis, _ovalPair(22.6, 71, 2.3, 5, 8));
  add(MuscleGroup.forearm, _ovalPair(15, 94, 3.9, 12.5, 7));
  add(MuscleGroup.quads, _pair([41, 132, 34, 140, 32, 160, 35, 174, 41, 174, 46, 160, 46, 138]));
  add(MuscleGroup.calves, _ovalPair(37, 194, 4.6, 11.5));
  return shapes;
}

List<_Shape> _backMuscles() {
  final shapes = <_Shape>[];
  void add(MuscleGroup g, Iterable<Path> paths) {
    for (final p in paths) {
      shapes.add(_Shape(g, p));
    }
  }

  add(MuscleGroup.lateralDelt, _ovalPair(20.5, 47, 3.8, 6.4, -8));
  add(MuscleGroup.rearDelt, _ovalPair(28, 43, 5.6, 6.6, -20));
  add(
    MuscleGroup.upperBack,
    [
      _smooth(_pts([
        50, 32, 40, 34, 31, 40, 33, 52, 42, 66, 50, 70, 58, 66, 67, 52, 69, 40,
        60, 34,
      ])),
    ],
  );
  add(MuscleGroup.lats, _pair([34, 56, 42, 68, 46, 86, 40, 98, 35, 84]));
  add(MuscleGroup.lowerBack, [
    _smooth(_pts([43, 94, 50, 92, 57, 94, 58, 110, 50, 117, 42, 110])),
  ]);
  add(MuscleGroup.triceps, _ovalPair(19.6, 58, 4.4, 12.5, 6));
  add(MuscleGroup.forearm, _ovalPair(15, 94, 3.9, 12.5, 7));
  add(MuscleGroup.glutes, _ovalPair(42.5, 126, 9, 9.5));
  add(MuscleGroup.hamstrings, _pair([41, 137, 34, 142, 33, 160, 36, 174, 42, 174, 46, 158, 46, 140]));
  add(MuscleGroup.calves, _ovalPair(37.5, 196, 5.6, 13.5));
  return shapes;
}

class _MuscleMapPainter extends CustomPainter {
  _MuscleMapPainter(this.colors, this.untargeted);

  final Map<MuscleGroup, Color> colors;
  final Color untargeted;

  static final _front = _frontMuscles();
  static final _back = _backMuscles();
  static final _parts = _bodyParts();
  static final _limbList = _limbs();

  void _drawBody(Canvas canvas) {
    final outline = Paint()
      ..color = _kBodyOutline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = _kBodyFill
      ..style = PaintingStyle.fill;
    for (final c in _limbList) {
      canvas.drawLine(
        c.a,
        c.b,
        Paint()
          ..color = _kBodyOutline
          ..strokeCap = StrokeCap.round
          ..strokeWidth = c.r * 2 + 1.7,
      );
    }
    for (final p in _parts) {
      canvas.drawPath(p, outline);
    }
    for (final c in _limbList) {
      canvas.drawLine(
        c.a,
        c.b,
        Paint()
          ..color = _kBodyFill
          ..strokeCap = StrokeCap.round
          ..strokeWidth = c.r * 2,
      );
    }
    for (final p in _parts) {
      canvas.drawPath(p, fill);
    }
  }

  void _drawFigure(Canvas canvas, List<_Shape> muscles) {
    _drawBody(canvas);
    final edge = Paint()
      ..color = const Color(0xFF111111)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7
      ..strokeJoin = StrokeJoin.round;
    for (final s in muscles) {
      canvas.drawPath(
        s.path,
        Paint()
          ..color = colors[s.group] ?? untargeted
          ..style = PaintingStyle.fill,
      );
      canvas.drawPath(s.path, edge);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / _kViewWidth, size.height / _kViewHeight);
    canvas.save();
    canvas.translate(0, 2);
    _drawFigure(canvas, _front);
    canvas.restore();
    canvas.save();
    canvas.translate(100, 2);
    _drawFigure(canvas, _back);
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MuscleMapPainter old) =>
      old.untargeted != untargeted || !_sameColors(old.colors, colors);

  bool _sameColors(Map<MuscleGroup, Color> a, Map<MuscleGroup, Color> b) {
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      if (b[e.key] != e.value) return false;
    }
    return true;
  }
}

/// The colours for "these muscles are primary, these secondary" — a muscle
/// in both counts as primary.
Map<MuscleGroup, Color> targetColors({
  required Iterable<MuscleGroup> primary,
  Iterable<MuscleGroup> secondary = const [],
}) => {
  for (final g in secondary) g: kMuscleSecondary,
  for (final g in primary) g: kMusclePrimary,
};

/// One coloured dot with a label, for the legends under a map.
class MuscleLegendItem extends StatelessWidget {
  const MuscleLegendItem(this.color, this.label, {super.key});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(color: Color(0xFFCFCFCF), fontSize: 13)),
      ],
    );
  }
}

/// A dark panel with the map and a legend — the same look as the reference
/// training apps, whatever theme the rest of the app uses.
class MuscleMapPanel extends StatelessWidget {
  const MuscleMapPanel({
    super.key,
    required this.colors,
    required this.legend,
    this.height = 240,
    this.caption,
  });

  final Map<MuscleGroup, Color> colors;
  final List<MuscleLegendItem> legend;
  final double height;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          MuscleMap(colors: colors, height: height),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 18,
            runSpacing: 8,
            children: legend,
          ),
          if (caption != null) ...[
            const SizedBox(height: 8),
            Text(
              caption!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF9A9A9A), fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

/// "Primary / Secondary / Untargeted" panel for a workout.
class WorkoutTargetPanel extends StatelessWidget {
  const WorkoutTargetPanel({
    super.key,
    required this.primary,
    this.secondary = const [],
    this.height = 220,
    this.caption,
  });

  final Iterable<MuscleGroup> primary;
  final Iterable<MuscleGroup> secondary;
  final double height;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    return MuscleMapPanel(
      colors: targetColors(primary: primary, secondary: secondary),
      height: height,
      caption: caption,
      legend: const [
        MuscleLegendItem(kMusclePrimary, 'Primary muscles'),
        MuscleLegendItem(kMuscleSecondary, 'Secondary muscles'),
        MuscleLegendItem(kMuscleUntargeted, 'Untargeted muscles'),
      ],
    );
  }
}

/// Colours for the Stats body map: how this muscle's last 4 weeks compare
/// with your own average.
const Color kLevelNone = kMuscleUntargeted;
const Color kLevelLow = kMusclePrimary;
const Color kLevelNear = kMuscleSecondary;
const Color kLevelGood = Color(0xFF43A047);

/// [score] is the muscle's recent weekly volume divided by its lifetime
/// average (see `muscleCurrentLevelScores`).
Color muscleLevelColor(double score) {
  if (score <= 0) return kLevelNone;
  if (score < 0.5) return kLevelLow;
  if (score < 0.9) return kLevelNear;
  return kLevelGood;
}
