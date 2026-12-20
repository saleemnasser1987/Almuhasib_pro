import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:almuhasib_pro/main.dart';

void main() {
  testWidgets('MahsabiProApp builds cleanly', (WidgetTester tester) async {
    await tester.pumpWidget(const MahsabiProApp());
    await tester.pump();

    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
