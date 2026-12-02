import 'package:flutter_test/flutter_test.dart';
import 'package:examenscanner/omr/projective_transform.dart';

void main() {
  test(
    'projective transform maps each sheet corner to the detected corner',
    () {
      final source = [
        [0.0, 0.0],
        [100.0, 0.0],
        [0.0, 100.0],
        [100.0, 100.0],
      ];
      final target = [
        [20.0, 30.0],
        [230.0, 18.0],
        [5.0, 205.0],
        [180.0, 230.0],
      ];
      final transform = ProjectiveTransform.fromFourPoints(source, target)!;

      for (var i = 0; i < source.length; i++) {
        final actual = transform.map(source[i][0], source[i][1]);
        expect(actual[0], closeTo(target[i][0], 1e-6));
        expect(actual[1], closeTo(target[i][1], 1e-6));
      }
    },
  );

  test('rejects degenerate corner geometry', () {
    final points = List.generate(4, (_) => [1.0, 1.0]);
    expect(ProjectiveTransform.fromFourPoints(points, points), isNull);
  });
}
