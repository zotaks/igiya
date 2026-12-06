import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:igiya_alpha/widgets/owl_guide.dart';
import 'package:igiya_alpha/widgets/owl_loader.dart';

void main() {
  for (final ride in [true, false]) {
    testWidgets('Loading animation (${ride ? 'e-jeep' : 'dancing owl'}) runs', (tester) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: OwlLoader(ride: ride, message: 'Loading test')))));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 350));
      }
      expect(tester.takeException(), isNull);
      expect(find.text('Loading test'), findsOneWidget);
    });
  }

  test('the e-jeep moves: every moment is drawn again', () {
    expect(EJeepPainter(0.1).shouldRepaint(EJeepPainter(0.2)), isTrue);
    expect(EJeepPainter(0.1).shouldRepaint(EJeepPainter(0.1)), isFalse);
  });

  testWidgets('Winged owl draws at any size', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Center(child: WingedOwl(size: 60, flap: 0.3))));
    expect(find.bySemanticsLabel('Giya the owl'), findsWidgets);
  });
}
