/// Scoring formulas shared by review, recalculation, and unit tests.
class ScoringService {
  const ScoringService._();

  /// Returns points for a question worth [questionPoints].
  ///
  /// strict: any incorrect mark makes the score zero; otherwise partial credit
  /// is proportional to correctly selected answers.
  /// proportional: correct marks earn credit and incorrect marks subtract it,
  /// with a floor of zero.
  /// all_or_nothing: every correct choice and no incorrect choice is required.
  static double score({
    required Set<int> correct,
    required Set<int> selected,
    required String mode,
    double questionPoints = 1,
  }) {
    if (correct.isEmpty || questionPoints <= 0) return 0;
    final good = selected.intersection(correct).length;
    final bad = selected.difference(correct).length;
    switch (mode) {
      case 'strict':
        return bad > 0 ? 0 : questionPoints * good / correct.length;
      case 'all_or_nothing':
        return selected.length == correct.length && good == correct.length
            ? questionPoints
            : 0;
      case 'proportional':
        return questionPoints *
            ((good - bad) / correct.length).clamp(0.0, 1.0).toDouble();
      default:
        throw ArgumentError.value(mode, 'mode', 'Mode de correction inconnu');
    }
  }
}
