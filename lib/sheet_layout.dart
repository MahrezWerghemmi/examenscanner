// Geometrie de la fiche de reponses (en mm). Partagee par le PDF et le scanner.
class MmRect {
  final double l, t, r, b;
  const MmRect(this.l, this.t, this.r, this.b);
}

class SheetLayout {
  static const double fw = 92, fh = 88, marker = 5;
  static const double tableW = 40,
      qColW = 7,
      rowH = 4.2,
      tableTop = 34,
      tablesLeft = 3,
      tableGap = 6,
      bubble = 3.2;
  static const int maxQuestions = 20;

  static double tableLeft(int t) => tablesLeft + t * (tableW + tableGap);
  static double bubbleCx(int t, int o) =>
      tableLeft(t) + qColW + (tableW - qColW) / 4 * (o + 0.5);
  static double bubbleCy(int r) => tableTop + rowH * (r + 1) + rowH / 2;

  static const MmRect nameZone = MmRect(31, 18.5, 87, 25);
  static const MmRect classZone = MmRect(32, 26, 62, 32);
  static const MmRect dateZone = MmRect(71, 26, 87, 32);
}