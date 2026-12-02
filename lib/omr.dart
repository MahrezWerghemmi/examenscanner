import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'omr/projective_transform.dart';
import 'sheet_layout.dart';

/// Analyse d'une photo de fiche (execute dans un isolate via compute).
/// Entree : {'bytes': Uint8List, 'nQ': int}
/// Sortie : `{'fills': List<List<double>>, 'image': Uint8List, 'name':..., 'class':..., 'date':...}`
///          ou {'error': String}
Map<String, dynamic> scanSheet(Map<String, dynamic> args) {
  final Uint8List bytes = args['bytes'] as Uint8List;
  final int nQ = args['nQ'] as int;

  final decoded = img.decodeImage(bytes);
  if (decoded == null) return {'error': 'Image illisible.'};
  final baked = img.bakeOrientation(decoded);
  // Keep the answer-card aspect ratio (92 x 88 mm). A square crop clipped
  // either side of the card in landscape captures and shifted the OMR grid.
  final targetRatio = SheetLayout.fw / SheetLayout.fh;
  var cropW = baked.width;
  var cropH = baked.height;
  if (cropW / cropH > targetRatio) {
    cropW = (cropH * targetRatio).round();
  } else {
    cropH = (cropW / targetRatio).round();
  }
  final cropped = img.copyCrop(
    baked,
    x: (baked.width - cropW) ~/ 2,
    y: (baked.height - cropH) ~/ 2,
    width: cropW,
    height: cropH,
  );
  const n = 1000;
  final im = img.copyResize(cropped, width: n, height: n);

  // niveaux de gris
  final g = Uint8List(n * n);
  for (var y = 0; y < n; y++) {
    for (var x = 0; x < n; x++) {
      final p = im.getPixel(x, y);
      g[y * n + x] = (0.299 * p.r + 0.587 * p.g + 0.114 * p.b).round();
    }
  }
  final thr = _otsu(g);

  // reperes noirs des 4 coins
  final reg = (0.3 * n).round();
  final tl = _findMarker(g, n, thr, 0, 0, reg, 0.0, 0.0);
  final tr = _findMarker(g, n, thr, n - reg, 0, reg, n.toDouble(), 0.0);
  final bl = _findMarker(g, n, thr, 0, n - reg, reg, 0.0, n.toDouble());
  final br = _findMarker(
    g,
    n,
    thr,
    n - reg,
    n - reg,
    reg,
    n.toDouble(),
    n.toDouble(),
  );
  if (tl == null || tr == null || bl == null || br == null) {
    return {
      'error': 'Les 4 reperes noirs des coins de la fiche ne sont pas detectes. Cadrez toute la fiche (QR en haut), avec une bonne lumiere.',
    };
  }

  const mo = SheetLayout.marker / 2;
  final transform = ProjectiveTransform.fromFourPoints(
    [
      [mo, mo],
      [SheetLayout.fw - mo, mo],
      [mo, SheetLayout.fh - mo],
      [SheetLayout.fw - mo, SheetLayout.fh - mo],
    ],
    [tl, tr, bl, br],
  );
  if (transform == null) {
    return {
      'error': 'Perspective de la fiche impossible à corriger. Reprenez la photo de face.',
    };
  }
  List<double> map(double x, double y) => transform.map(x, y);

  int ci(double v) => math.min(n - 1, math.max(0, v.round()));
  double gray(double px, double py) => g[ci(py) * n + ci(px)].toDouble();

  final fills = <List<double>>[];
  for (var q = 0; q < nQ; q++) {
    final t = q ~/ 10, r = q % 10;
    final row = <double>[];
    for (var o = 0; o < 4; o++) {
      final cx = SheetLayout.bubbleCx(t, o), cy = SheetLayout.bubbleCy(r);
      // niveau du papier autour de la case
      final pv = <double>[];
      for (final dx in [-2.4, 2.4]) {
        for (final dy in [-0.8, 0.0, 0.8]) {
          final p = map(cx + dx, cy + dy);
          pv.add(gray(p[0], p[1]));
        }
      }
      pv.sort();
      final paper = (pv[3] + pv[4] + pv[5]) / 3;
      final ref = math.max(paper, 110.0);
      var dark = 0, total = 0;
      for (var iy = -5; iy <= 5; iy++) {
        for (var ix = -5; ix <= 5; ix++) {
          final p = map(cx + ix * 0.2, cy + iy * 0.2);
          total++;
          if (gray(p[0], p[1]) < ref * 0.6) dark++;
        }
      }
      row.add(dark / total);
    }
    fills.add(row);
  }

  Uint8List crop(MmRect r) {
    final pts = [map(r.l, r.t), map(r.r, r.t), map(r.l, r.b), map(r.r, r.b)];
    var minx = 1e9, miny = 1e9, maxx = -1e9, maxy = -1e9;
    for (final p in pts) {
      minx = math.min(minx, p[0]);
      maxx = math.max(maxx, p[0]);
      miny = math.min(miny, p[1]);
      maxy = math.max(maxy, p[1]);
    }
    final x0 = math.max(0, minx.floor() - 6);
    final y0 = math.max(0, miny.floor() - 6);
    final x1 = math.min(n, maxx.ceil() + 6);
    final y1 = math.min(n, maxy.ceil() + 6);
    var c = img.copyCrop(
      im,
      x: x0,
      y: y0,
      width: math.max(1, x1 - x0),
      height: math.max(1, y1 - y0),
    );
    if (c.width < 700) c = img.copyResize(c, width: 700);
    return Uint8List.fromList(img.encodeJpg(c, quality: 90));
  }

  return {
    'fills': fills,
    'image': Uint8List.fromList(img.encodeJpg(im, quality: 88)),
    'name': crop(SheetLayout.nameZone),
    'class': crop(SheetLayout.classZone),
    'date': crop(SheetLayout.dateZone),
  };
}

int _otsu(Uint8List g) {
  final h = List<int>.filled(256, 0);
  for (final v in g) {
    h[v]++;
  }
  final total = g.length;
  double sum = 0;
  for (var i = 0; i < 256; i++) {
    sum += i * h[i];
  }
  double sumB = 0;
  int wB = 0;
  double maxV = 0;
  int thr = 128;
  for (var t = 0; t < 256; t++) {
    wB += h[t];
    if (wB == 0) continue;
    final wF = total - wB;
    if (wF == 0) break;
    sumB += t * h[t];
    final mB = sumB / wB;
    final mF = (sum - sumB) / wF;
    final v = wB.toDouble() * wF * (mB - mF) * (mB - mF);
    if (v > maxV) {
      maxV = v;
      thr = t;
    }
  }
  return thr;
}

/// Cherche le carre noir plein le plus proche du coin (cornerX, cornerY).
List<double>? _findMarker(
  Uint8List g,
  int n,
  int thr,
  int x0,
  int y0,
  int reg,
  double cornerX,
  double cornerY,
) {
  final visited = List<bool>.filled(reg * reg, false);
  final stack = <int>[];
  List<double>? best;
  var bestD = double.infinity;
  final minS = 0.025 * n, maxS = 0.09 * n;
  for (var ry = 0; ry < reg; ry++) {
    for (var rx = 0; rx < reg; rx++) {
      final idx = ry * reg + rx;
      if (visited[idx] || g[(y0 + ry) * n + x0 + rx] >= thr) continue;
      visited[idx] = true;
      stack.add(idx);
      var minx = rx, maxx = rx, miny = ry, maxy = ry, area = 0;
      while (stack.isNotEmpty) {
        final c = stack.removeLast();
        final cy = c ~/ reg, cx = c % reg;
        area++;
        if (cx < minx) minx = cx;
        if (cx > maxx) maxx = cx;
        if (cy < miny) miny = cy;
        if (cy > maxy) maxy = cy;
        for (final d in const [
          [1, 0],
          [-1, 0],
          [0, 1],
          [0, -1],
        ]) {
          final nx = cx + d[0], ny = cy + d[1];
          if (nx < 0 || ny < 0 || nx >= reg || ny >= reg) continue;
          final ni = ny * reg + nx;
          if (visited[ni] || g[(y0 + ny) * n + x0 + nx] >= thr) continue;
          visited[ni] = true;
          stack.add(ni);
        }
      }
      final w = maxx - minx + 1, h = maxy - miny + 1;
      if (w < minS || w > maxS || h < minS || h > maxS) continue;
      final aspect = w / h;
      if (aspect < 0.7 || aspect > 1.43) continue;
      if (area / (w * h) < 0.8) continue;
      final mx = x0 + (minx + maxx) / 2 + 0.5;
      final my = y0 + (miny + maxy) / 2 + 0.5;
      final dist = math.sqrt(
        (mx - cornerX) * (mx - cornerX) + (my - cornerY) * (my - cornerY),
      );
      if (dist < bestD) {
        bestD = dist;
        best = [mx, my];
      }
    }
  }
  return best;
}
