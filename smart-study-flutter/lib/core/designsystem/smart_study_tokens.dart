import 'package:flutter/material.dart';

/// Các mốc khoảng cách chuẩn theo hệ lưới 4/8 (`design-rule.md`).
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;

  /// Vùng chạm tối thiểu cho mobile (48x48 logical pixels).
  static const double minTouchTarget = 48;

  /// Khoảng đệm đáy cho danh sách để không bị BottomBar / FAB che mất item cuối.
  static const double listBottomPadding = 88;
}

/// Các mốc bo góc chuẩn (`design-rule.md`).
abstract final class AppRadius {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double pill = 999;
}

/// Các kích thước icon đồng bộ (`design-rule.md`).
abstract final class AppIconSize {
  static const double sm = 18;
  static const double md = 24;
  static const double lg = 32;
}

/// Bảng màu ngữ nghĩa mở rộng cho ThemeData (trạng thái PDF & Flashcards).
@immutable
class SmartStudySemanticColors
    extends ThemeExtension<SmartStudySemanticColors> {
  const SmartStudySemanticColors({
    required this.successContainer,
    required this.onSuccessContainer,
    required this.infoContainer,
    required this.onInfoContainer,
    required this.warningContainer,
    required this.onWarningContainer,
    required this.errorContainer,
    required this.onErrorContainer,
    required this.accentPurpleContainer,
    required this.onAccentPurpleContainer,
  });

  final Color successContainer;
  final Color onSuccessContainer;
  final Color infoContainer;
  final Color onInfoContainer;
  final Color warningContainer;
  final Color onWarningContainer;
  final Color errorContainer;
  final Color onErrorContainer;
  final Color accentPurpleContainer;
  final Color onAccentPurpleContainer;

  static const SmartStudySemanticColors light = SmartStudySemanticColors(
    successContainer: Color(0xFFDCFCE7),
    onSuccessContainer: Color(0xFF15803D),
    infoContainer: Color(0xFFDBEAFE),
    onInfoContainer: Color(0xFF1D4ED8),
    warningContainer: Color(0xFFFEF3C7),
    onWarningContainer: Color(0xFFB45309),
    errorContainer: Color(0xFFFEE2E2),
    onErrorContainer: Color(0xFFB91C1C),
    accentPurpleContainer: Color(0xFFF3E8FF),
    onAccentPurpleContainer: Color(0xFF7E22CE),
  );

  static const SmartStudySemanticColors dark = SmartStudySemanticColors(
    successContainer: Color(0xFF14532D),
    onSuccessContainer: Color(0xFFBBF7D0),
    infoContainer: Color(0xFF1E3A8A),
    onInfoContainer: Color(0xFFBFDBFE),
    warningContainer: Color(0xFF78350F),
    onWarningContainer: Color(0xFFFDE68A),
    errorContainer: Color(0xFF7F1D1D),
    onErrorContainer: Color(0xFFFECACA),
    accentPurpleContainer: Color(0xFF4C1D95),
    onAccentPurpleContainer: Color(0xFFE9D5FF),
  );

  /// Lấy màu ngữ nghĩa từ Theme hiện tại (có fallback an toàn theo Light/Dark).
  static SmartStudySemanticColors of(BuildContext context) {
    final ext = Theme.of(context).extension<SmartStudySemanticColors>();
    if (ext != null) return ext;
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  @override
  SmartStudySemanticColors copyWith({
    Color? successContainer,
    Color? onSuccessContainer,
    Color? infoContainer,
    Color? onInfoContainer,
    Color? warningContainer,
    Color? onWarningContainer,
    Color? errorContainer,
    Color? onErrorContainer,
    Color? accentPurpleContainer,
    Color? onAccentPurpleContainer,
  }) {
    return SmartStudySemanticColors(
      successContainer: successContainer ?? this.successContainer,
      onSuccessContainer: onSuccessContainer ?? this.onSuccessContainer,
      infoContainer: infoContainer ?? this.infoContainer,
      onInfoContainer: onInfoContainer ?? this.onInfoContainer,
      warningContainer: warningContainer ?? this.warningContainer,
      onWarningContainer: onWarningContainer ?? this.onWarningContainer,
      errorContainer: errorContainer ?? this.errorContainer,
      onErrorContainer: onErrorContainer ?? this.onErrorContainer,
      accentPurpleContainer:
          accentPurpleContainer ?? this.accentPurpleContainer,
      onAccentPurpleContainer:
          onAccentPurpleContainer ?? this.onAccentPurpleContainer,
    );
  }

  @override
  SmartStudySemanticColors lerp(
    ThemeExtension<SmartStudySemanticColors>? other,
    double t,
  ) {
    if (other is! SmartStudySemanticColors) return this;
    return SmartStudySemanticColors(
      successContainer:
          Color.lerp(successContainer, other.successContainer, t)!,
      onSuccessContainer:
          Color.lerp(onSuccessContainer, other.onSuccessContainer, t)!,
      infoContainer: Color.lerp(infoContainer, other.infoContainer, t)!,
      onInfoContainer: Color.lerp(onInfoContainer, other.onInfoContainer, t)!,
      warningContainer:
          Color.lerp(warningContainer, other.warningContainer, t)!,
      onWarningContainer:
          Color.lerp(onWarningContainer, other.onWarningContainer, t)!,
      errorContainer: Color.lerp(errorContainer, other.errorContainer, t)!,
      onErrorContainer:
          Color.lerp(onErrorContainer, other.onErrorContainer, t)!,
      accentPurpleContainer:
          Color.lerp(accentPurpleContainer, other.accentPurpleContainer, t)!,
      onAccentPurpleContainer: Color.lerp(
        onAccentPurpleContainer,
        other.onAccentPurpleContainer,
        t,
      )!,
    );
  }
}
