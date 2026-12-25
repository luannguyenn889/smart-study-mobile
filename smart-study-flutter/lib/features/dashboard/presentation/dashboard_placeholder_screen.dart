import 'package:flutter/material.dart';

import '../../../core/designsystem/designsystem.dart';

/// Khung trang Home (Dashboard) ở Sprint 1.
/// Sprint 2 sẽ bổ sung lời chào, danh sách môn học gần đây và lối tắt học tập.
class DashboardPlaceholderScreen extends StatelessWidget {
  const DashboardPlaceholderScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      appBar: SmartStudyTopBar(title: 'Trang chủ'),
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(bottom: AppSpacing.listBottomPadding),
          child: EmptyStateView(
            icon: Icons.home_rounded,
            title: 'Trang chủ học tập',
            description:
                'Khung trang Sprint 1. Danh sách môn học, lối tắt Gia sư AI và ôn tập hôm nay sẽ được tích hợp ở Sprint 2–3.',
          ),
        ),
      ),
    );
  }
}
