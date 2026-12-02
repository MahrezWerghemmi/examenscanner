import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:examenscanner/main.dart';
import 'package:examenscanner/models.dart';
import 'package:examenscanner/screens/exam_edit_screen.dart';

void main() {
  group('Exam Manager Widget Tests', () {
    // Finder limité à la barre de navigation
    Finder navigationLabel(String label) {
      return find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(label),
      );
    }

    testWidgets('ExamApp starts correctly', (WidgetTester tester) async {
      await tester.pumpWidget(const ExamApp());

      expect(find.byType(MaterialApp), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);

      expect(navigationLabel('Examens'), findsOneWidget);
      expect(navigationLabel('Correction'), findsOneWidget);
      expect(navigationLabel('Resultats'), findsOneWidget);
    });

    testWidgets('Navigation to Correction works', (WidgetTester tester) async {
      await tester.pumpWidget(const ExamApp());

      await tester.tap(navigationLabel('Correction'));
      await tester.pumpAndSettle();

      final navigationBar = tester.widget<NavigationBar>(
        find.byType(NavigationBar),
      );

      expect(navigationBar.selectedIndex, 1);
    });

    testWidgets('Navigation to Results works', (WidgetTester tester) async {
      await tester.pumpWidget(const ExamApp());

      await tester.tap(navigationLabel('Resultats'));
      await tester.pumpAndSettle();

      final navigationBar = tester.widget<NavigationBar>(
        find.byType(NavigationBar),
      );

      expect(navigationBar.selectedIndex, 2);
    });

    testWidgets('Navigation back to Exams works', (WidgetTester tester) async {
      await tester.pumpWidget(const ExamApp());

      await tester.tap(navigationLabel('Correction'));
      await tester.pumpAndSettle();

      await tester.tap(navigationLabel('Examens'));
      await tester.pumpAndSettle();

      final navigationBar = tester.widget<NavigationBar>(
        find.byType(NavigationBar),
      );

      expect(navigationBar.selectedIndex, 0);
    });

    testWidgets(
      'Manual question entry closes cleanly and retains its controllers',
      (WidgetTester tester) async {
        final exam = Exam(id: 'test-exam');
        await tester.pumpWidget(MaterialApp(home: ExamEditScreen(exam: exam)));

        await tester.dragUntilVisible(
          find.text('Saisie manuelle'),
          find.byType(ListView),
          const Offset(0, -350),
        );
        await tester.tap(find.text('Saisie manuelle'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Question'),
          'Combien font 2 + 2 ?',
        );
        for (var i = 0; i < 4; i++) {
          final letter = kLetters[i];
          await tester.enterText(
            find.widgetWithText(TextField, 'Proposition $letter'),
            'Choix $letter',
          );
        }
        await tester.tap(find.byType(Checkbox).first);
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();

        expect(find.textContaining('Combien font 2 + 2 ?'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
