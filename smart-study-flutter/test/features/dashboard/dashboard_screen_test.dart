import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/designsystem/designsystem.dart';
import 'package:smart_study_flutter/features/courses/data/course_model.dart';
import 'package:smart_study_flutter/features/dashboard/presentation/dashboard_screen.dart';
import 'package:smart_study_flutter/features/dashboard/presentation/dashboard_ui_state.dart';
import 'package:smart_study_flutter/features/progress/data/progress_models.dart';

import '../../helpers/widget_test_harness.dart';

CourseModel _course(int id) {
  final time = DateTime.utc(2026, 4, id);
  return CourseModel(
    id: 'c-$id',
    userId: 'u-1',
    name: 'Môn học $id',
    description: 'Chương $id',
    colorHex: '#0B63CE',
    createdAt: time,
    updatedAt: time,
  );
}

Future<void> _pumpDashboard(
  WidgetTester tester, {
  required Brightness brightness,
  required DashboardUiState uiState,
  bool settle = true,
  VoidCallback? onOpenTutor,
  VoidCallback? onOpenQuiz,
  VoidCallback? onOpenLibrary,
  VoidCallback? onOpenFlashcards,
  VoidCallback? onOpenProgress,
  ValueChanged<String>? onOpenCourse,
  Future<void> Function()? onRefresh,
}) async {
  const surfaceSize = Size(360, 800);
  tester.view.physicalSize = surfaceSize;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: brightness == Brightness.dark
          ? SmartStudyTheme.dark
          : SmartStudyTheme.light,
      home: MediaQuery(
        data: const MediaQueryData(
          size: surfaceSize,
          textScaler: TextScaler.linear(1.3),
        ),
        child: DashboardContent(
          userName: 'Lê Minh Khoa',
          uiState: uiState,
          onRefresh: onRefresh ?? () async {},
          onOpenTutor: onOpenTutor ?? () {},
          onOpenQuiz: onOpenQuiz ?? () {},
          onOpenLibrary: onOpenLibrary ?? () {},
          onOpenFlashcards: onOpenFlashcards ?? () {},
          onOpenProgress: onOpenProgress ?? () {},
          onOpenCourse: onOpenCourse ?? (_) {},
        ),
      ),
    ),
  );

  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

void main() {
  for (final brightness in Brightness.values) {
    group('DashboardContent (${brightness.name}, 360dp, 1.3x)', () {
      testWidgets('renders Loading state with LoadingSkeleton', (tester) async {
        await _pumpDashboard(
          tester,
          brightness: brightness,
          uiState: const DashboardUiState(isLoading: true, hasLoaded: false),
          settle: false,
        );

        expect(tester.takeException(), isNull);
        expect(find.text('Xin chào, Khoa'), findsOneWidget);
        expect(find.byType(LoadingSkeleton), findsNWidgets(3));
      });

      testWidgets('renders Empty state (0 courses) and triggers Library CTA',
          (tester) async {
        var openedLibrary = false;
        await _pumpDashboard(
          tester,
          brightness: brightness,
          uiState: const DashboardUiState(hasLoaded: true),
          onOpenLibrary: () => openedLibrary = true,
        );

        expect(tester.takeException(), isNull);
        expect(find.text('Chưa có môn học nào'), findsOneWidget);

        final openLibraryBtn = find.text('Mở Thư viện');
        await tester.ensureVisible(openLibraryBtn);
        await tester.pumpAndSettle();
        await tester.tap(openLibraryBtn);
        await tester.pump();
        expect(openedLibrary, isTrue);
      });

      testWidgets('renders Error state and triggers retry', (tester) async {
        var retried = false;
        await _pumpDashboard(
          tester,
          brightness: brightness,
          uiState: const DashboardUiState(
            hasLoaded: true,
            errorMessage: 'Không thể kết nối máy chủ.',
          ),
          onRefresh: () async => retried = true,
        );

        expect(tester.takeException(), isNull);
        expect(find.text('Không tải được môn học'), findsOneWidget);

        final retryBtn = find.text('Thử lại');
        await tester.ensureVisible(retryBtn);
        await tester.pumpAndSettle();
        await tester.tap(retryBtn);
        await tester.pump();
        expect(retried, isTrue);
      });

      testWidgets(
        'renders at most 3 courses when given 5, shows real streak/due cards, and triggers actions',
        (tester) async {
          var tutorTapped = false;
          var quizTapped = false;
          var flashcardsTapped = false;
          var progressTapped = false;
          String? openedCourseId;

          await _pumpDashboard(
            tester,
            brightness: brightness,
            uiState: DashboardUiState(
              hasLoaded: true,
              courses: List<CourseModel>.generate(5, (i) => _course(i + 1)),
              documentCounts: const <String, int>{'c-1': 2, 'c-2': 1},
              progressSummary: const ProgressSummaryModel(
                streakDays: 6,
                averageQuizScore: 85.0,
                totalQuizzesTaken: 3,
                totalStudyHours: 1.5,
                dueFlashcardsCount: 4,
              ),
              dueFlashcardsCount: 4,
            ),
            onOpenTutor: () => tutorTapped = true,
            onOpenQuiz: () => quizTapped = true,
            onOpenFlashcards: () => flashcardsTapped = true,
            onOpenProgress: () => progressTapped = true,
            onOpenCourse: (id) => openedCourseId = id,
          );

          expect(tester.takeException(), isNull);
          expect(find.text('6 ngày streak'), findsOneWidget);
          expect(find.text('85%'), findsOneWidget);

          await tester.tap(
            find.byKey(const ValueKey<String>('dashboard_progress_card')),
          );
          await tester.pump();
          expect(progressTapped, isTrue);

          // Kiểm tra touch target nút Hỏi ngay ≥ 48dp.
          final tutorButton = find.byKey(
            const ValueKey<String>('dashboard_open_tutor_button'),
          );
          expectMinTouchTarget(tester, tutorButton);
          await tester.tap(tutorButton);
          await tester.pump();
          expect(tutorTapped, isTrue);

          // Chỉ hiển thị tối đa 3 môn (Môn 1, 2, 3), không hiển thị Môn 4, 5.
          await tester.ensureVisible(find.text('Môn học 1'));
          await tester.pumpAndSettle();
          expect(find.text('Môn học 1'), findsOneWidget);
          expect(find.text('Môn học 2'), findsOneWidget);
          expect(find.text('Môn học 3'), findsOneWidget);
          expect(find.text('Môn học 4'), findsNothing);
          expect(find.text('Môn học 5'), findsNothing);

          // Bấm vào môn học đầu tiên.
          await tester.tap(find.text('Môn học 1'));
          await tester.pump();
          expect(openedCourseId, 'c-1');

          // Cuộn xuống bấm Quiz nhanh & Flashcards.
          final quizCard = find.byKey(
            const ValueKey<String>('dashboard_open_quiz_card'),
          );
          await tester.scrollUntilVisible(quizCard, 200);
          await tester.ensureVisible(quizCard);
          await tester.pumpAndSettle();
          await tester.tap(quizCard);
          await tester.pump();
          expect(quizTapped, isTrue);

          final flashcardsCard = find.byKey(
            const ValueKey<String>('dashboard_open_flashcards_card'),
          );
          await tester.scrollUntilVisible(flashcardsCard, 200);
          await tester.ensureVisible(flashcardsCard);
          await tester.pumpAndSettle();
          expect(find.text('4 thẻ đến hạn hôm nay'), findsOneWidget);
          await tester.tap(flashcardsCard);
          await tester.pump();
          expect(flashcardsTapped, isTrue);
        },
      );
    });
  }
}
