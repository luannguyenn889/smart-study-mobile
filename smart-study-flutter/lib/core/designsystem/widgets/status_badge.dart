import 'package:flutter/material.dart';

import '../smart_study_tokens.dart';

/// 4 trạng thái chuẩn của tài liệu PDF trên toàn ứng dụng.
enum DocumentBadgeStatus { uploaded, processing, ready, failed }

/// Badge hiển thị trạng thái PDF kèm cả màu ngữ nghĩa, icon và nhãn chữ
/// (đảm bảo accessibility, không chỉ phụ thuộc vào màu sắc).
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.status});

  /// Tạo badge trực tiếp từ chuỗi API (`UPLOADED`, `PROCESSING`, `READY`, `FAILED`).
  factory StatusBadge.fromApiValue(String value, {Key? key}) {
    final normalized = value.trim().toUpperCase();
    final status = switch (normalized) {
      'PROCESSING' => DocumentBadgeStatus.processing,
      'READY' => DocumentBadgeStatus.ready,
      'FAILED' => DocumentBadgeStatus.failed,
      _ => DocumentBadgeStatus.uploaded,
    };
    return StatusBadge(key: key, status: status);
  }

  final DocumentBadgeStatus status;

  @override
  Widget build(BuildContext context) {
    final semantic = SmartStudySemanticColors.of(context);
    final textTheme = Theme.of(context).textTheme;

    final (Color bg, Color fg, IconData icon, String label) = switch (status) {
      DocumentBadgeStatus.uploaded => (
        semantic.infoContainer,
        semantic.onInfoContainer,
        Icons.cloud_upload_outlined,
        'Đã tải lên',
      ),
      DocumentBadgeStatus.processing => (
        semantic.warningContainer,
        semantic.onWarningContainer,
        Icons.hourglass_top_rounded,
        'Đang phân tích',
      ),
      DocumentBadgeStatus.ready => (
        semantic.successContainer,
        semantic.onSuccessContainer,
        Icons.check_circle_outline_rounded,
        'Đã phân tích',
      ),
      DocumentBadgeStatus.failed => (
        semantic.errorContainer,
        semantic.onErrorContainer,
        Icons.error_outline_rounded,
        'Lỗi xử lý',
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: AppSpacing.xs),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelSmall?.copyWith(
                color: fg,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
