// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:build_test/main.dart';

void main() {
  testWidgets('Hi-Beeve app smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const BeeveApp());

    // Verify that splash screen shows Hi-Beeve text.
    expect(find.text('Hi-Beeve'), findsOneWidget);
    expect(find.text('BPM 측정 앱'), findsOneWidget);
  });
}
