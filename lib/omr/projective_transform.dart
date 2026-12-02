/// Four point perspective transform for mapping sheet coordinates into a
/// photographed image.
class ProjectiveTransform {
  final List<double> _h;
  ProjectiveTransform._(this._h);

  static ProjectiveTransform? fromFourPoints(
    List<List<double>> source,
    List<List<double>> target,
  ) {
    if (source.length != 4 || target.length != 4) return null;
    final rows = <List<double>>[];
    for (var i = 0; i < 4; i++) {
      final x = source[i][0], y = source[i][1];
      final u = target[i][0], v = target[i][1];
      rows.add([x, y, 1, 0, 0, 0, -u * x, -u * y, u]);
      rows.add([0, 0, 0, x, y, 1, -v * x, -v * y, v]);
    }
    for (var col = 0; col < 8; col++) {
      var pivot = col;
      for (var row = col + 1; row < 8; row++) {
        if (rows[row][col].abs() > rows[pivot][col].abs()) pivot = row;
      }
      if (rows[pivot][col].abs() < 1e-10) return null;
      final temp = rows[col];
      rows[col] = rows[pivot];
      rows[pivot] = temp;
      final divisor = rows[col][col];
      for (var j = col; j <= 8; j++) {
        rows[col][j] /= divisor;
      }
      for (var row = 0; row < 8; row++) {
        if (row == col) continue;
        final factor = rows[row][col];
        for (var j = col; j <= 8; j++) {
          rows[row][j] -= factor * rows[col][j];
        }
      }
    }
    final values = List<double>.generate(8, (i) => rows[i][8]);
    if (!values.every((value) => value.isFinite)) return null;
    return ProjectiveTransform._(values);
  }

  List<double> map(double x, double y) {
    final h = _h;
    final denominator = h[6] * x + h[7] * y + 1;
    if (denominator.abs() < 1e-9) return [double.nan, double.nan];
    return [
      (h[0] * x + h[1] * y + h[2]) / denominator,
      (h[3] * x + h[4] * y + h[5]) / denominator,
    ];
  }
}
