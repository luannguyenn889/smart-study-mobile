import 'package:flutter/material.dart';

import '../../../core/designsystem/designsystem.dart';

/// Khung trang Tiến độ ở Sprint 1.
/// Sprint 3 sẽ bổ sung biểu đồ 7 ngày gần nhất và chủ đề cần cải thiện.
class ProgressPlaceholderScreen extends StatelessWidget {
  const ProgressPlaceholderScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      appBar: SmartStudyTopBar(title: 'Tiến độ học tập'),
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(bottom: AppSpacing.listBottomPadding),
          child: EmptyStateView(
            icon: Icons.bar_chart_rounded,
            title: 'Theo dõi tiến độ học tập',
            description:
                'Khung trang Sprint 1. Thống kê điểm số, hoạt động 7 ngày gần nhất và chủ đề yếu sẽ được triển khai ở Sprint 3.',
          ),
        ),
      ),
    );
  }
}
