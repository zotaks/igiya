import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:igiya_alpha/screens/login_screen.dart';
import 'package:igiya_alpha/widgets/common.dart';

void main() {
  testWidgets('Name warning banner lists the characters to remove', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: NameWarningBanner(invalidCharacters: ['1', '@'])),
    ));
    expect(find.text('Letters only, please!'), findsOneWidget);
    expect(find.textContaining('Remove: 1  @'), findsOneWidget);
  });

  testWidgets('Disabled BigButton does not react to taps', (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(children: [
          const BigButton(label: 'Let’s Go!', onPressed: null),
          BigButton(label: 'Next', onPressed: () => taps++),
        ]),
      ),
    ));
    await tester.tap(find.text('Let’s Go!'));
    await tester.tap(find.text('Next'));
    expect(taps, 1);
  });
}
