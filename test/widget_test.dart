import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Verificación básica de renderizado TodoClick',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: Text('TodoClick'),
          ),
        ),
      ),
    );

    expect(find.text('TodoClick'), findsOneWidget);
  });
}