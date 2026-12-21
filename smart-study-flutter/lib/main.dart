import 'package:flutter/material.dart';

import 'features/tutor/presentation/ai_prep_demo_screen.dart';

void main() {
  runApp(const SmartStudyApp());
}

/// Ứng dụng tạm khởi chạy màn Prototype Demo Sprint 1 của TV4.
///
/// Khi TV1 & TV2 merge `SmartStudyTheme` và `go_router` gốc, chỉ cần trỏ route
/// `/tutor/demo` sang [AiPrepDemoScreen].
class SmartStudyApp extends StatefulWidget {
  const SmartStudyApp({super.key});

  @override
  State<SmartStudyApp> createState() => _SmartStudyAppState();
}

class _SmartStudyAppState extends State<SmartStudyApp> {
  ThemeMode _themeMode = ThemeMode.light;

  void _toggleThemeMode() {
    setState(() {
      _themeMode = _themeMode == ThemeMode.light
          ? ThemeMode.dark
          : ThemeMode.light;
    });
  }

  static ThemeData _buildTheme(Brightness brightness) {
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

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Smart Study – TV4 Sprint 1 Demo',
      debugShowCheckedModeBanner: false,
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
      themeMode: _themeMode,
      home: AiPrepDemoScreen(
        isDarkMode: _themeMode == ThemeMode.dark,
        onToggleThemeMode: _toggleThemeMode,
      ),
    );
  }
}
