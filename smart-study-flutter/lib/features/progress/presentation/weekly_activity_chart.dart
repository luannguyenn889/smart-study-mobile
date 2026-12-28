import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/designsystem/designsystem.dart';
import '../data/progress_models.dart';

/// Biểu đồ cột 7 ngày gần nhất vẽ bằng `CustomPaint` dùng màu từ `SmartStudyTheme`.
/// Nếu chưa có dữ liệu thời lượng hợp lệ (`studyMinutes == null`), hiển thị rõ
/// trạng thái chưa có dữ liệu và tuyệt đối không suy diễn phút từ số lượt làm bài.
class WeeklyActivityChart extends StatelessWidget {
  const WeeklyActivityChart({super.key, required this.summary});

  final ProgressSummaryModel summary;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final semantic = SmartStudySemanticColors.of(context);
    final days = summary.weeklyActivity;
    final hasDuration = summary.hasWeeklyStudyDuration;
    final weeklyMinutes = summary.weeklyStudyMinutes;

    return SmartStudyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('Thời gian học 7 ngày gần nhất', style: textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xs),
          Text(
            hasDuration && weeklyMinutes != null
                ? _formatDurationSummary(weeklyMinutes)
                : 'Chưa có dữ liệu thời lượng học trong 7 ngày gần nhất',
            style: textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (!hasDuration || days.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(
                        Icons.schedule_outlined,
                        size: AppIconSize.sm,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          'Chưa có dữ liệu thời lượng',
                          style: textTheme.labelLarge,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    summary.weeklyActivitiesCount > 0
                        ? 'Bạn đã có ${summary.weeklyActivitiesCount} lượt hoạt động trong 7 ngày qua, nhưng hệ thống chưa ghi nhận số phút học thực tế.'
                        : 'Hoàn thành phiên học có ghi nhận thời lượng để xem biểu đồ phút học theo từng ngày.',
                    style: textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            )
          else ...<Widget>[
            SizedBox(
              key: const ValueKey<String>('weekly_activity_custom_paint'),
              height: 140,
              width: double.infinity,
              child: CustomPaint(
                painter: _WeeklyBarPainter(
                  values: days
                      .map((d) => (d.studyMinutes ?? 0).toDouble())
                      .toList(growable: false),
                  todayColor: colorScheme.primary,
                  peakColor: semantic.onSuccessContainer,
                  normalColor: colorScheme.primary.withValues(alpha: 0.55),
                  emptyColor: colorScheme.outlineVariant,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: <Widget>[
                for (var i = 0; i < days.length; i++)
                  Expanded(
                    child: Text(
                      days[i].dayLabel,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelSmall?.copyWith(
                        fontWeight: i == days.length - 1
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: i == days.length - 1
                            ? colorScheme.primary
                            : colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _formatDurationSummary(int totalMinutes) {
    if (totalMinutes < 60) {
      return 'Tổng cộng $totalMinutes phút trong 7 ngày gần nhất';
    }
    final hours = (totalMinutes / 60).toStringAsFixed(1);
    return 'Tổng cộng $hours giờ ($totalMinutes phút) trong 7 ngày gần nhất';
  }
}

class _WeeklyBarPainter extends CustomPainter {
  const _WeeklyBarPainter({
    required this.values,
    required this.todayColor,
    required this.peakColor,
    required this.normalColor,
    required this.emptyColor,
  });

  final List<double> values;
  final Color todayColor;
  final Color peakColor;
  final Color normalColor;
  final Color emptyColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;

    final maxValue = values.reduce(math.max);
    final slotWidth = size.width / values.length;
    final barWidth = math.min(slotWidth * 0.52, 28.0);
    final radius = Radius.circular(math.min(barWidth / 2, AppRadius.sm));

    for (var i = 0; i < values.length; i++) {
      final value = values[i];
      final ratio = maxValue > 0 ? (value / maxValue).clamp(0.0, 1.0) : 0.0;
      final minBarHeight = value > 0 ? 14.0 : 8.0;
      final barHeight = value > 0
          ? math.max(minBarHeight, ratio * (size.height - 8))
          : minBarHeight;

      final left = i * slotWidth + (slotWidth - barWidth) / 2;
      final top = size.height - barHeight;
      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(left, top, barWidth, barHeight),
        topLeft: radius,
        topRight: radius,
        bottomLeft: const Radius.circular(4),
        bottomRight: const Radius.circular(4),
      );

      final Color color;
      if (value <= 0) {
        color = emptyColor;
      } else if (i == values.length - 1) {
        color = todayColor;
      } else if (value == maxValue) {
        color = peakColor;
      } else {
        color = normalColor;
      }

      canvas.drawRRect(rect, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _WeeklyBarPainter oldDelegate) {
    return oldDelegate.values != values ||
        oldDelegate.todayColor != todayColor ||
        oldDelegate.peakColor != peakColor ||
        oldDelegate.normalColor != normalColor ||
        oldDelegate.emptyColor != emptyColor;
  }
}
