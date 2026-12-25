import 'package:flutter/material.dart';

import '../smart_study_tokens.dart';

/// Thẻ nội dung chuẩn Clean Academic Material 3:
/// nền `surface`, viền mảnh `outlineVariant`, bo góc `16`, không đổ bóng nặng.
class SmartStudyCard extends StatelessWidget {
  const SmartStudyCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.onTap,
    this.backgroundColor,
    this.borderRadius = AppRadius.lg,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? backgroundColor;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(borderRadius),
      side: BorderSide(color: colorScheme.outlineVariant),
    );

    return Material(
      color: backgroundColor ?? colorScheme.surface,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? Padding(padding: padding, child: child)
          : InkWell(
              onTap: onTap,
              child: Padding(padding: padding, child: child),
            ),
    );
  }
}
