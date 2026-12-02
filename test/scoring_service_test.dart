import 'package:flutter_test/flutter_test.dart';
import 'package:examenscanner/services/scoring_service.dart';

void main() {
  const correct = {0, 2};

  test('strict gives partial credit only when no wrong option is marked', () {
    expect(
      ScoringService.score(correct: correct, selected: {0}, mode: 'strict'),
      0.5,
    );
    expect(
      ScoringService.score(correct: correct, selected: {0, 1}, mode: 'strict'),
      0,
    );
  });

  test('proportional subtracts wrong marks and never goes negative', () {
    expect(
      ScoringService.score(
        correct: correct,
        selected: {0},
        mode: 'proportional',
      ),
      0.5,
    );
    expect(
      ScoringService.score(
        correct: correct,
        selected: {0, 1},
        mode: 'proportional',
      ),
      0,
    );
  });

  test('all or nothing requires an exact match', () {
    expect(
      ScoringService.score(
        correct: correct,
        selected: correct,
        mode: 'all_or_nothing',
      ),
      1,
    );
    expect(
      ScoringService.score(
        correct: correct,
        selected: {0},
        mode: 'all_or_nothing',
      ),
      0,
    );
  });
}
