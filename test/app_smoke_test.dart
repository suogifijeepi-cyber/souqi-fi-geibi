import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Flutter test environment renders Arabic marketplace title', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Center(child: Text('سوقي في جيبي')),
        ),
      ),
    ));

    expect(find.text('سوقي في جيبي'), findsOneWidget);
  });
}
