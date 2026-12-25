import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/widgets/ai/ai_widgets.dart';
import 'package:smart_study_flutter/features/tutor/data/models/chat_models.dart';
import 'package:smart_study_flutter/features/tutor/presentation/tutor_sessions_screen.dart';
import 'package:smart_study_flutter/features/tutor/presentation/tutor_sessions_view_model.dart';

import '../../helpers/widget_test_harness.dart';

void main() {
  final fixedNow = DateTime(2026, 12, 25, 15, 0);

  final sampleSessions = [
    ChatSessionModel(
      id: 's0',
      courseId: 'c1',
      title: 'Tổng ôn cuối kỳ Java OOP',
      lastMessagePreview: 'Đa hình và kế thừa là 2 trụ cột quan trọng của OOP.',
      messageCount: 6,
      isPinned: true,
      createdAt: DateTime(2026, 12, 12, 9, 0),
      updatedAt: DateTime(2026, 12, 12, 9, 0),
    ),
    ChatSessionModel(
      id: 's1',
      courseId: 'c1',
      title: 'Ôn tập Đa hình Java',
      lastMessagePreview: 'Dynamic Method Dispatch xác định phương thức chạy lúc runtime.',
      messageCount: 4,
      createdAt: fixedNow.subtract(const Duration(seconds: 30)),
      updatedAt: fixedNow.subtract(const Duration(seconds: 30)),
    ),
    ChatSessionModel(
      id: 's2',
      courseId: 'c2',
      title: 'Cây nhị phân tìm kiếm',
      lastMessagePreview: 'Độ phức tạp tìm kiếm trung bình là O(log n).',
      messageCount: 2,
      createdAt: fixedNow.subtract(const Duration(days: 1, hours: 2)),
      updatedAt: fixedNow.subtract(const Duration(days: 1, hours: 2)),
    ),
    ChatSessionModel(
      id: 's3',
      courseId: 'c1',
      title: 'Lập trình hướng đối tượng cơ bản',
      createdAt: DateTime(2026, 12, 10, 9, 0),
      updatedAt: DateTime(2026, 12, 10, 9, 0),
    ),
  ];

  test('formatRelativeSessionTime formats Vietnamese labels accurately', () {
    expect(
      formatRelativeSessionTime(
        fixedNow.subtract(const Duration(seconds: 20)),
        fixedNow,
      ),
      'Vừa xong',
    );
    expect(
      formatRelativeSessionTime(
        fixedNow.subtract(const Duration(minutes: 15)),
        fixedNow,
      ),
      '15 phút trước',
    );
    expect(
      formatRelativeSessionTime(
        fixedNow.subtract(const Duration(hours: 3)),
        fixedNow,
      ),
      '3 giờ trước',
    );
    expect(
      formatRelativeSessionTime(DateTime(2026, 12, 24, 10, 0), fixedNow),
      'Hôm qua',
    );
    expect(
      formatRelativeSessionTime(DateTime(2026, 12, 10, 9, 0), fixedNow),
      '10/12/2026',
    );
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'TutorSessionsView groups sessions and supports search (${brightness.name}, 360dp, 1.3x)',
      (tester) async {
        final searchController = TextEditingController();
        addTearDown(searchController.dispose);
        var cleared = false;
        String? pinnedId;
        String? renamedId;
        String? deletedId;

        final state = TutorSessionsUiState(
          sessions: sampleSessions,
          courses: const [
            SelectableCourse(
              id: 'c1',
              name: 'Java OOP',
              documentCount: 2,
              colorHex: '#0B63CE',
            ),
            SelectableCourse(
              id: 'c2',
              name: 'CTDL',
              documentCount: 1,
              colorHex: '#15803D',
            ),
          ],
        );

        await pumpThemedWidget(
          tester,
          TutorSessionsView(
            uiState: state,
            searchController: searchController,
            now: fixedNow,
            onRefresh: () async {},
            onSelectCourseFilter: (_) {},
            onSearchChanged: (_) {},
            onClearFilters: () => cleared = true,
            onStartNewSession: () {},
            onOpenSession: (_) {},
            onTogglePinSession: (s) => pinnedId = s.id,
            onRenameSession: (s) => renamedId = s.id,
            onDeleteSession: (s) => deletedId = s.id,
          ),
          brightness: brightness,
          surfaceSize: const Size(360, 800),
          textScale: 1.3,
          wrapInScaffold: false,
        );

        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('session_group_pinned')), findsOneWidget);
        expect(find.byKey(const ValueKey('session_group_today')), findsOneWidget);
        expect(find.text('Đã ghim'), findsOneWidget);
        expect(find.text('Hôm nay'), findsOneWidget);
        expect(find.textContaining('6 tin nhắn'), findsOneWidget);
        expect(
          find.textContaining('Đa hình và kế thừa'),
          findsOneWidget,
        );

        // Action menu meets >= 48dp touch target and invokes Pin / Rename / Delete
        final menuBtn = find.byKey(const ValueKey('session_menu_s0'));
        expect(menuBtn, findsOneWidget);
        expectMinTouchTarget(tester, menuBtn);

        await tester.tap(menuBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bỏ ghim'));
        await tester.pumpAndSettle();
        expect(pinnedId, 's0');

        await tester.tap(menuBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Đổi tên'));
        await tester.pumpAndSettle();
        expect(renamedId, 's0');

        await tester.tap(menuBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Xóa cuộc trò chuyện'));
        await tester.pumpAndSettle();
        expect(deletedId, 's0');

        // Scroll down to verify lazy ListView.builder renders 7 ngày qua & Cũ hơn
        await tester.drag(find.byType(ListView).last, const Offset(0, -400));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('session_group_week')), findsOneWidget);
        expect(find.byKey(const ValueKey('session_group_older')), findsOneWidget);

        // No-results state with clear filters CTA
        await pumpThemedWidget(
          tester,
          TutorSessionsView(
            uiState: state.copyWith(searchQuery: 'khong_co_ket_qua'),
            searchController: searchController,
            now: fixedNow,
            onRefresh: () async {},
            onSelectCourseFilter: (_) {},
            onSearchChanged: (_) {},
            onClearFilters: () => cleared = true,
            onStartNewSession: () {},
            onOpenSession: (_) {},
          ),
          brightness: brightness,
          surfaceSize: const Size(360, 800),
          textScale: 1.3,
          wrapInScaffold: false,
        );

        expect(
          find.byKey(const ValueKey('tutor_sessions_no_results')),
          findsOneWidget,
        );
        await tester.tap(find.text('Xóa bộ lọc'));
        await tester.pumpAndSettle();
        expect(cleared, isTrue);
      },
    );
  }
}
