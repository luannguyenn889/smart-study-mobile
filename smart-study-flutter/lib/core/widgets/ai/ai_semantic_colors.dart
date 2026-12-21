import 'package:flutter/material.dart';

/// Bảng màu ngữ nghĩa cục bộ cho Shared AI Widgets (`design-rule.md`),
/// đảm bảo tương phản ≥ 4.5:1 ở cả Light Mode và Dark Mode.
@immutable
class AiSemanticColors {
  const AiSemanticColors({
    required this.successContainer,
    required this.onSuccessContainer,
    required this.warningContainer,
    required this.onWarningContainer,
    required this.errorContainer,
    required this.onErrorContainer,
    required this.infoContainer,
    required this.onInfoContainer,
  });

  final Color successContainer;
  final Color onSuccessContainer;
  final Color warningContainer;
  final Color onWarningContainer;
  final Color errorContainer;
  final Color onErrorContainer;
  final Color infoContainer;
  final Color onInfoContainer;

  static const AiSemanticColors light = AiSemanticColors(
    successContainer: Color(0xFFDCFCE7),
    onSuccessContainer: Color(0xFF15803D),
    warningContainer: Color(0xFFFEF3C7),
    onWarningContainer: Color(0xFFB45309),
    errorContainer: Color(0xFFFEE2E2),
    onErrorContainer: Color(0xFFB91C1C),
    infoContainer: Color(0xFFDBEAFE),
    onInfoContainer: Color(0xFF1D4ED8),
  );

  static const AiSemanticColors dark = AiSemanticColors(
    successContainer: Color(0xFF14532D),
    onSuccessContainer: Color(0xFFBBF7D0),
    warningContainer: Color(0xFF78350F),
    onWarningContainer: Color(0xFFFDE68A),
    errorContainer: Color(0xFF7F1D1D),
    onErrorContainer: Color(0xFFFECACA),
    infoContainer: Color(0xFF1E3A8A),
    onInfoContainer: Color(0xFFBFDBFE),
  );

  static AiSemanticColors of(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }
}
