import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Theme chuẩn `design-rule.md` dùng cho mọi Widget Test (Light & Dark Mode).
ThemeData buildSmartStudyTestTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final colorScheme = isDark
      ? const ColorScheme.dark(
          primary: Color(0xFF60A5FA),
          onPrimary: Color(0xFF082040),
          primaryContainer: Color(0xFF16325C),
          onPrimaryContainer: Color(0xFFDBEAFE),
          secondary: Color(0xFF60A5FA),
          onSecondary: Color(0xFF082040),
          secondaryContainer: Color(0xFF16325C),
          onSecondaryContainer: Color(0xFFDBEAFE),
          surface: Color(0xFF1E293B),
          onSurface: Color(0xFFF8FAFC),
          onSurfaceVariant: Color(0xFF94A3B8),
          outlineVariant: Color(0xFF334155),
        )
      : const ColorScheme.light(
          primary: Color(0xFF0B63CE),
          onPrimary: Color(0xFFFFFFFF),
          primaryContainer: Color(0xFFE8F1FD),
          onPrimaryContainer: Color(0xFF082040),
          secondary: Color(0xFF0B63CE),
          onSecondary: Color(0xFFFFFFFF),
          secondaryContainer: Color(0xFFE8F1FD),
          onSecondaryContainer: Color(0xFF0B63CE),
          surface: Color(0xFFFFFFFF),
          onSurface: Color(0xFF0F172A),
          onSurfaceVariant: Color(0xFF475569),
          outlineVariant: Color(0xFFE2E8F0),
        );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: isDark
        ? const Color(0xFF0F172A)
        : const Color(0xFFF7F9FC),
    chipTheme: ChipThemeData(
      backgroundColor: colorScheme.surface,
      selectedColor: colorScheme.primary,
      side: WidgetStateBorderSide.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? BorderSide.none
            : BorderSide(color: colorScheme.outlineVariant),
      ),
      labelStyle: TextStyle(
        color: colorScheme.onSurface,
        fontWeight: FontWeight.w500,
      ),
      secondaryLabelStyle: TextStyle(
        color: colorScheme.onPrimary,
        fontWeight: FontWeight.w600,
      ),
      iconTheme: IconThemeData(color: colorScheme.primary, size: 18),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
      ),
    ),
  );
}

/// Dựng widget trong môi trường kiểm thử chuẩn:
/// - `surfaceSize` mặc định `360×800` (màn hình nhỏ phổ biến).
/// - `textScale` có thể tăng lên `1.3` để kiểm tra khả năng co giãn chữ.
/// - Hỗ trợ cả `Brightness.light` và `Brightness.dark`.
Future<void> pumpThemedWidget(
  WidgetTester tester,
  Widget child, {
  Brightness brightness = Brightness.light,
  Size surfaceSize = const Size(360, 800),
  double textScale = 1.0,
  bool wrapInScaffold = true,
}) async {
  tester.view.physicalSize = surfaceSize;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: buildSmartStudyTestTheme(brightness),
      home: MediaQuery(
        data: MediaQueryData(
          size: surfaceSize,
          textScaler: TextScaler.linear(textScale),
        ),
        child: wrapInScaffold ? Scaffold(body: child) : child,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Xác minh vùng chạm đạt chuẩn tối thiểu `48×48` logical pixels.
void expectMinTouchTarget(
  WidgetTester tester,
  Finder finder, {
  double minWidth = 48,
  double minHeight = 48,
}) {
  final size = tester.getSize(finder);
  expect(
    size.width,
    greaterThanOrEqualTo(minWidth),
    reason: 'Touch target width (${size.width}) phải ≥ $minWidth dp',
  );
  expect(
    size.height,
    greaterThanOrEqualTo(minHeight),
    reason: 'Touch target height (${size.height}) phải ≥ $minHeight dp',
  );
}
