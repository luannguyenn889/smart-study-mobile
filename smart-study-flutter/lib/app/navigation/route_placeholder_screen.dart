import 'package:flutter/material.dart';

import '../../core/designsystem/designsystem.dart';

/// Màn hình khung dùng chung cho các route đã khai báo sẵn (Tutor, Flashcards)
/// chờ thành viên phụ trách triển khai chi tiết ở Sprint 2–3.
class RoutePlaceholderScreen extends StatelessWidget {
  const RoutePlaceholderScreen({
    super.key,
    required this.title,
    required this.description,
    this.icon = Icons.construction_rounded,
  });

  final String title;
  final String description;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: SmartStudyTopBar(title: title),
      body: SafeArea(
        child: EmptyStateView(
          icon: icon,
          title: title,
          description: description,
        ),
      ),
    );
  }
}
