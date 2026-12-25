import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/widgets/ai/ai_widgets.dart';

import '../../../helpers/widget_test_harness.dart';

void main() {
  const courses = [
    SelectableCourse(id: 'c1', name: 'Java OOP', documentCount: 4),
    SelectableCourse(id: 'c2', name: 'Hệ điều hành', documentCount: 1),
  ];

  const documents = [
    SelectableDocument(
      id: 'd-ready-1',
      courseId: 'c1',
      filename: 'Giao_trinh_Java_OOP_PTIT.pdf',
      status: AiDocumentStatus.ready,
      pageCount: 84,
    ),
    SelectableDocument(
      id: 'd-ready-2',
      courseId: 'c1',
      filename: 'Slide_Chuong_4_Da_hinh.pdf',
      status: AiDocumentStatus.ready,
      pageCount: 32,
    ),
    SelectableDocument(
      id: 'd-processing',
      courseId: 'c1',
      filename: 'Bai_tap_Ke_thua.pdf',
      status: AiDocumentStatus.processing,
      pageCount: 18,
    ),
    SelectableDocument(
      id: 'd-uploaded',
      courseId: 'c1',
      filename: 'De_cuong_OOP.pdf',
      status: AiDocumentStatus.uploaded,
      pageCount: 10,
    ),
    SelectableDocument(
      id: 'd-failed',
      courseId: 'c1',
      filename: 'Ban_scan_loi.pdf',
      status: AiDocumentStatus.failed,
      pageCount: 12,
      errorMessage: 'Không trích xuất được văn bản từ PDF scan.',
    ),
    SelectableDocument(
      id: 'd-os-processing',
      courseId: 'c2',
      filename: 'Chuong_3_Deadlock.pdf',
      status: AiDocumentStatus.processing,
      pageCount: 40,
    ),
  ];

  for (final brightness in Brightness.values) {
    testWidgets(
      'selects READY docs, locks non-READY docs (${brightness.name}, 360dp, 1.3x)',
      (tester) async {
        CourseDocumentSelection? applied;

        await pumpThemedWidget(
          tester,
          CourseDocumentPickerSheet(
            courses: courses,
            documents: documents,
            onApply: (selection) => applied = selection,
          ),
          brightness: brightness,
          surfaceSize: const Size(360, 800),
          textScale: 1.3,
        );

        expect(tester.takeException(), isNull);
        expect(find.text('Đã phân tích'), findsNWidgets(2));
        expect(find.text('Đang phân tích'), findsOneWidget);
        expect(find.text('Đã tải lên'), findsOneWidget);
        expect(find.text('Thất bại'), findsOneWidget);

        // Tap non-READY docs -> should NOT select them.
        await tester.ensureVisible(find.byKey(const ValueKey('doc_d-processing')));
        await tester.tap(find.byKey(const ValueKey('doc_d-processing')));
        await tester.ensureVisible(find.byKey(const ValueKey('doc_d-uploaded')));
        await tester.tap(find.byKey(const ValueKey('doc_d-uploaded')));
        await tester.ensureVisible(find.byKey(const ValueKey('doc_d-failed')));
        await tester.tap(find.byKey(const ValueKey('doc_d-failed')));
        await tester.pumpAndSettle();

        // Tap READY doc -> should select it.
        await tester.ensureVisible(find.byKey(const ValueKey('doc_d-ready-1')));
        await tester.tap(find.byKey(const ValueKey('doc_d-ready-1')));
        await tester.pumpAndSettle();

        final applyBtn = find.byKey(const ValueKey('picker_apply_button'));
        expectMinTouchTarget(tester, applyBtn);
        await tester.tap(applyBtn);
        await tester.pumpAndSettle();

        expect(applied, isNotNull);
        expect(applied!.courseId, 'c1');
        expect(applied!.documentIds, ['d-ready-1']);
      },
    );
  }

  testWidgets('disables Apply when selected course has no READY docs', (tester) async {
    await pumpThemedWidget(
      tester,
      CourseDocumentPickerSheet(
        courses: courses,
        documents: documents,
        onApply: (_) {},
      ),
    );

    await tester.tap(find.byKey(const ValueKey('course_c2')));
    await tester.pumpAndSettle();

    final button = tester.widget<FilledButton>(
      find.byKey(const ValueKey('picker_apply_button')),
    );
    expect(button.onPressed, isNull);
    expect(
      find.text('Môn học này chưa có tài liệu đã phân tích xong.'),
      findsOneWidget,
    );
  });

  testWidgets('renders Loading, Empty and Error states with retry callback', (tester) async {
    var retried = false;

    await pumpThemedWidget(
      tester,
      CourseDocumentPickerSheet(
        courses: courses,
        documents: documents,
        isLoading: true,
        onApply: (_) {},
      ),
    );
    expect(find.text('Đang tải danh sách tài liệu...'), findsOneWidget);

    await pumpThemedWidget(
      tester,
      CourseDocumentPickerSheet(
        courses: const [],
        documents: const [],
        onApply: (_) {},
      ),
    );
    expect(find.text('Chưa có môn học nào'), findsOneWidget);

    await pumpThemedWidget(
      tester,
      CourseDocumentPickerSheet(
        courses: courses,
        documents: documents,
        errorMessage: 'Mất kết nối máy chủ.',
        onRetry: () => retried = true,
        onApply: (_) {},
      ),
    );
    expect(find.text('Mất kết nối máy chủ.'), findsOneWidget);
    final retryBtn = find.byKey(const ValueKey('picker_retry_button'));
    expectMinTouchTarget(tester, retryBtn);
    await tester.tap(retryBtn);
    await tester.pumpAndSettle();
    expect(retried, isTrue);
  });

  testWidgets('shows RAG chunk count metadata cleanly at 360dp and 1.3x', (tester) async {
    const ragDocs = [
      SelectableDocument(
        id: 'd-rag-1',
        courseId: 'c1',
        filename: 'Introduction_to_Software_Design_Java.pdf',
        status: AiDocumentStatus.ready,
        pageCount: 303,
        chunkCount: 1297,
      ),
    ];

    await pumpThemedWidget(
      tester,
      CourseDocumentPickerSheet(
        courses: courses,
        documents: ragDocs,
        onApply: (_) {},
      ),
      surfaceSize: const Size(360, 800),
      textScale: 1.3,
    );

    expect(tester.takeException(), isNull);
    expect(find.text('303 trang · 1297 đoạn RAG'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'renders reindex button (>=48dp) and spinner (${brightness.name}, 360dp, 1.3x)',
      (tester) async {
        SelectableDocument? reindexed;
        const docs = [
          SelectableDocument(
            id: 'd-reindex-1',
            courseId: 'c1',
            filename: 'Introduction_to_Software_Design_Java.pdf',
            status: AiDocumentStatus.ready,
            pageCount: 303,
            chunkCount: 1297,
          ),
          SelectableDocument(
            id: 'd-reindex-2',
            courseId: 'c1',
            filename: 'Slide_Chuong_2.pdf',
            status: AiDocumentStatus.ready,
            pageCount: 40,
            chunkCount: 85,
          ),
        ];

        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          MaterialApp(
            theme: buildSmartStudyTestTheme(brightness),
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(360, 800),
                textScaler: TextScaler.linear(1.3),
              ),
              child: Scaffold(
                body: CourseDocumentPickerSheet(
                  courses: courses,
                  documents: docs,
                  reindexingDocumentIds: const {'d-reindex-2'},
                  onReindexDocument: (doc) => reindexed = doc,
                  onApply: (_) {},
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        final btn = find.byKey(const ValueKey('reindex_d-reindex-1'));
        expect(btn, findsOneWidget);
        expectMinTouchTarget(tester, btn);
        await tester.tap(btn);
        await tester.pump();
        expect(reindexed?.id, 'd-reindex-1');

        expect(find.byType(CircularProgressIndicator), findsOneWidget);
      },
    );
  }
}
