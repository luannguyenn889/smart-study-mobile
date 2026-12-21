import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/main.dart';

void main() {
  testWidgets('SmartStudyApp opens TV4 Sprint 1 demo and toggles theme', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const SmartStudyApp());
    await tester.pumpAndSettle();

    expect(find.text('AI Gia sư • Demo S1'), findsOneWidget);
    expect(find.byKey(const ValueKey('open_document_picker_button')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('toggle_theme_button')));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Chuyển nền sáng'), findsOneWidget);
  });
}
