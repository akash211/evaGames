// 0.4 body types (ARCHITECTURE 4.10): every model stands on one of a few shared bodies. A body has joint lines
// (head top, chin, shoulders, chest, waist, hips, knees, ankles, soles), each with a left and right edge, and a few
// points (hands, eyes). They come from bodies.json (tools/assets/body_anchors.py).
//
// Two uses:
//  - bendMesh: an item drawn for one body is drawn on a close body of the same family as a triangle mesh whose rows
//    follow the joint lines, so a dress drawn for Eva follows Little Sister's shoulders, waist and knees.
//  - placeAt: a universal item (bag, hat, glasses, necklace) drawn for one body is moved and scaled to the
//    matching point of another body.
import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

const kBodyLines = ['headTop', 'chin', 'shoulders', 'chest', 'waist', 'hips', 'knees', 'ankles', 'soles'];

class BodyLine {
  const BodyLine(this.y, this.left, this.right);
  final double y, left, right;
  double get centre => (left + right) / 2;
  double get width => right - left;

  factory BodyLine.fromJson(Map<String, dynamic> j) =>
      BodyLine((j['y'] as num).toDouble(), (j['left'] as num).toDouble(), (j['right'] as num).toDouble());
}

class BodySpec {
  const BodySpec({required this.id, required this.family, required this.lines, this.points = const {}});
  final String id;

  /// Bodies of one family share a pose; only they can bend items onto each other.
  final String family;
  final Map<String, BodyLine> lines;
  final Map<String, Offset> points;

  bool canBendFrom(BodySpec other) => other.family == family;

  factory BodySpec.fromJson(Map<String, dynamic> j) => BodySpec(
    id: j['id'] as String,
    family: j['family'] as String,
    lines: {
      for (final e in (j['lines'] as Map<String, dynamic>).entries)
        e.key: BodyLine.fromJson(e.value as Map<String, dynamic>),
    },
    points: {
      for (final e in ((j['points'] as Map<String, dynamic>?) ?? const {}).entries)
        e.key: Offset(((e.value as List)[0] as num).toDouble(), ((e.value as List)[1] as num).toDouble()),
    },
  );

  static List<BodySpec> listFromJson(Map<String, dynamic> j) =>
      [for (final b in (j['bodies'] as List)) BodySpec.fromJson(b as Map<String, dynamic>)];
}

/// A triangle mesh in canvas pixels: [positions] on the target body, [texCoords] on the source body (same order),
/// [indices] three per triangle. Feed it to Canvas.drawVertices with an ImageShader of the item.
class BendMesh {
  const BendMesh(this.positions, this.texCoords, this.indices);
  final List<Offset> positions, texCoords;
  final List<int> indices;
}

/// Maps a canvas point on body [from] to body [to]: vertically piecewise-linear between the joint lines, and
/// horizontally piecewise-linear between the left edge, the centre and the right edge of the line band it is in.
Offset bendPoint(BodySpec from, BodySpec to, Offset p, {double canvasW = 1024, double canvasH = 2048}) {
  final ys = [for (final k in kBodyLines) from.lines[k]!.y];
  final yt = [for (final k in kBodyLines) to.lines[k]!.y];
  // band index and position within the band (outside the lines: extend the first/last band)
  var i = 0;
  while (i < ys.length - 2 && p.dy > ys[i + 1]) {
    i++;
  }
  final t = (ys[i + 1] - ys[i]).abs() < 1e-6 ? 0.0 : (p.dy - ys[i]) / (ys[i + 1] - ys[i]);
  final y = yt[i] + t * (yt[i + 1] - yt[i]);
  BodyLine lerpLine(BodySpec b, double tt) {
    final a = b.lines[kBodyLines[i]]!, c = b.lines[kBodyLines[i + 1]]!;
    final ct = tt.clamp(0.0, 1.0);
    return BodyLine(0, a.left + (c.left - a.left) * ct, a.right + (c.right - a.right) * ct);
  }

  final ls = lerpLine(from, t), lt = lerpLine(to, t);
  double mapX(double x) {
    // five stops: canvas edge, body left, centre, body right, canvas edge
    final s = [0.0, ls.left, ls.centre, ls.right, canvasW];
    final d = [0.0, lt.left, lt.centre, lt.right, canvasW];
    for (var k = 0; k < 4; k++) {
      if (x <= s[k + 1] || k == 3) {
        final span = s[k + 1] - s[k];
        final u = span.abs() < 1e-6 ? 0.0 : (x - s[k]) / span;
        return d[k] + u * (d[k + 1] - d[k]);
      }
    }
    return x;
  }

  return Offset(mapX(p.dx), y);
}

/// The mesh that draws an item occupying [itemRect] (canvas pixels, drawn for [from]) on [to]. Rows sit on every
/// joint line inside the item plus [rowsBetween] rows between lines; columns are [cols] evenly across the item.
BendMesh bendMesh(BodySpec from, BodySpec to, Rect itemRect, {int cols = 12, int rowsBetween = 2}) {
  final rows = <double>{itemRect.top, itemRect.bottom};
  final ys = [for (final k in kBodyLines) from.lines[k]!.y];
  for (var i = 0; i < ys.length - 1; i++) {
    for (var r = 0; r <= rowsBetween; r++) {
      final y = ys[i] + (ys[i + 1] - ys[i]) * r / (rowsBetween + 1);
      if (y > itemRect.top && y < itemRect.bottom) rows.add(y);
    }
  }
  final rowList = rows.toList()..sort();
  final pos = <Offset>[], tex = <Offset>[], idx = <int>[];
  for (final y in rowList) {
    for (var c = 0; c <= cols; c++) {
      final src = Offset(itemRect.left + itemRect.width * c / cols, y);
      tex.add(src);
      pos.add(bendPoint(from, to, src));
    }
  }
  final w = cols + 1;
  for (var r = 0; r < rowList.length - 1; r++) {
    for (var c = 0; c < cols; c++) {
      final a = r * w + c, b = a + 1, d = a + w, e = d + 1;
      idx.addAll([a, b, d, b, e, d]);
    }
  }
  return BendMesh(pos, tex, idx);
}

/// Where a universal item anchored at [point] (e.g. 'leftHand', 'eyes') goes on [to]: the offset to move it by and
/// the scale to draw it at (from the two bodies' shoulder widths, or face widths for face items).
({Offset shift, double scale}) placeAt(BodySpec from, BodySpec to, String point) {
  final a = from.points[point], b = to.points[point];
  if (a == null || b == null) return (shift: Offset.zero, scale: 1.0);
  final face = point == 'eyes';
  double size(BodySpec s) => face
      ? (s.points['faceWidth']?.dx ?? s.lines['chin']!.width)
      : s.lines['shoulders']!.width;
  final scale = math.max(0.25, size(to) / math.max(1.0, size(from)));
  return (shift: b - a, scale: scale);
}
