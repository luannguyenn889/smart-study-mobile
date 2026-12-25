import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/widgets/ai/ai_widgets.dart';
import 'package:smart_study_flutter/features/tutor/data/fake_tutor_repository.dart';
import 'package:smart_study_flutter/features/tutor/data/models/chat_models.dart';
import 'package:smart_study_flutter/features/tutor/data/models/citation_item.dart';
import 'package:smart_study_flutter/features/tutor/presentation/tutor_chat_screen.dart';
import 'package:smart_study_flutter/features/tutor/presentation/tutor_chat_view_model.dart';

import '../../helpers/widget_test_harness.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets(
      'TutorChatView renders citations, fallback, feedback (${brightness.name}, 360dp, 1.3x)',
      (tester) async {
        final controller = TextEditingController();
        addTearDown(controller.dispose);

        ChatFeedbackType? sentFeedback;
        String? openedDocId;
        int? openedPage;
        var retried = false;

        final state = TutorChatUiState(
          sessionId: 'sess-1',
          courses: const [
            SelectableCourse(id: 'c1', name: 'Java OOP', documentCount: 2),
          ],
          documents: const [
            SelectableDocument(
              id: 'doc-java-oop-001',
              courseId: 'c1',
              filename: 'Giao_trinh_Java_OOP_PTIT.pdf',
              status: AiDocumentStatus.ready,
              pageCount: 84,
            ),
          ],
          selectedCourseId: 'c1',
          fallbackMessageIds: const {'msg-ai-1'},
          errorMessage: 'Mất kết nối tạm thời.',
          messages: [
            ChatMessageModel(
              id: 'msg-u-1',
              sessionId: 'sess-1',
              role: 'user',
              content: 'Đa hình là gì?',
              createdAt: DateTime.utc(2026, 12, 25),
            ),
            ChatMessageModel(
              id: 'msg-ai-1',
              sessionId: 'sess-1',
              role: 'assistant',
              content:
                  '### Đa hình trong Java\n**Đa hình** cho phép gọi phương thức ghi đè bằng `Dynamic Dispatch`.\n\n- Overloading\n- Overriding',
              citations: [
                FakeTutorRepository.sampleCitations.first,
                FakeTutorRepository.sampleCitations.last,
                const CitationItem(
                  documentId: 'doc-java-oop-003',
                  documentName: 'Bai_tap_Da_hinh.pdf',
                  page: 9,
                  chunkId: 'chunk-extra-03',
                  excerpt: 'Ví dụ mở rộng về đa hình.',
                ),
              ],
              createdAt: DateTime.utc(2026, 12, 25, 0, 0, 2),
            ),
          ],
        );

        await pumpThemedWidget(
          tester,
          Builder(
            builder: (context) => TutorChatView(
              uiState: state,
              inputController: controller,
              onSend: (_) {},
              onOpenDocumentPicker: () {},
              onTapCitation: (citation) {
                showCitationBottomSheet(
                  context,
                  citation: citation,
                  onOpenPage: (docId, page, _) {
                    openedDocId = docId;
                    openedPage = page;
                  },
                );
              },
              onFeedback: (_, fb) => sentFeedback = fb,
              onRetryLastFailed: () => retried = true,
            ),
          ),
          brightness: brightness,
          surfaceSize: const Size(360, 800),
          textScale: 1.3,
          wrapInScaffold: false,
        );

        expect(tester.takeException(), isNull);
        expect(find.text('Chế độ dự phòng: giữ lại đoạn trích tìm được.'), findsOneWidget);
        expect(find.textContaining('**'), findsNothing);
        expect(find.textContaining('###'), findsNothing);

        // Verify touch targets >= 48dp
        expectMinTouchTarget(tester, find.byKey(const ValueKey('chat_send_button')));
        expectMinTouchTarget(tester, find.byKey(const ValueKey('copy_msg-ai-1')));
        expectMinTouchTarget(tester, find.byKey(const ValueKey('fb_up_msg-ai-1')));
        expectMinTouchTarget(tester, find.byKey(const ValueKey('fb_down_msg-ai-1')));

        // Collapsible citations: only first 2 visible initially, 3rd revealed on tap
        expect(find.byKey(const ValueKey('cit_msg-ai-1_chunk-extra-03')), findsNothing);
        final toggleBtn = find.byKey(const ValueKey('cit_toggle_msg-ai-1'));
        expect(toggleBtn, findsOneWidget);
        expectMinTouchTarget(tester, toggleBtn);
        await tester.drag(find.byType(ListView).first, const Offset(0, -300));
        await tester.pumpAndSettle();
        await tester.tap(toggleBtn);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('cit_msg-ai-1_chunk-extra-03')), findsOneWidget);

        await tester.drag(find.byType(ListView).first, const Offset(0, -300));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('fb_up_msg-ai-1')));
        await tester.pumpAndSettle();
        expect(sentFeedback, ChatFeedbackType.helpful);

        // Open citation bottom sheet and verify callback
        await tester.drag(find.byType(ListView).first, const Offset(0, 200));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('cit_msg-ai-1_chunk-java-p42-01')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('citation_open_page_button')));
        await tester.pumpAndSettle();
        expect(openedDocId, 'doc-java-oop-001');
        expect(openedPage, 42);

        // Retry button
        await tester.drag(find.byType(ListView).first, const Offset(0, -400));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('chat_retry_button')));
        await tester.pumpAndSettle();
        expect(retried, isTrue);
      },
    );
  }

  testWidgets(
    'TutorChatView shows source badges, context strip, smart send, follow-ups, scroll-to-bottom',
    (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      String? sentText;
      var scrolledDown = false;
      var openedPicker = false;

      final state = TutorChatUiState(
        sessionId: 'sess-2',
        courses: const [
          SelectableCourse(id: 'c1', name: 'Cấu trúc dữ liệu', documentCount: 2),
        ],
        documents: const [
          SelectableDocument(
            id: 'd1',
            courseId: 'c1',
            filename: 'Giao_trinh_CTDL_Chuong_1.pdf',
            status: AiDocumentStatus.ready,
            pageCount: 40,
          ),
          SelectableDocument(
            id: 'd2',
            courseId: 'c1',
            filename: 'Slide_Tree.pdf',
            status: AiDocumentStatus.ready,
            pageCount: 20,
          ),
        ],
        selectedCourseId: 'c1',
        selectedDocumentIds: const ['d1'],
        messages: [
          ChatMessageModel(
            id: 'u1',
            sessionId: 'sess-2',
            role: 'user',
            content: 'Quicksort là gì?',
            createdAt: DateTime.utc(2026, 12, 25),
          ),
          ChatMessageModel(
            id: 'a1',
            sessionId: 'sess-2',
            role: 'assistant',
            content: 'Quicksort là thuật toán sắp xếp chia để trị.',
            citations: const [],
            createdAt: DateTime.utc(2026, 12, 25, 0, 0, 1),
          ),
        ],
      );

      await pumpThemedWidget(
        tester,
        TutorChatView(
          uiState: state,
          inputController: controller,
          showScrollToBottom: true,
          onScrollToBottom: () => scrolledDown = true,
          onSend: (text) => sentText = text,
          onOpenDocumentPicker: () => openedPicker = true,
          onTapCitation: (_) {},
          onFeedback: (_, __) {},
          onRetryLastFailed: () {},
        ),
        brightness: Brightness.light,
        surfaceSize: const Size(360, 800),
        textScale: 1.3,
        wrapInScaffold: false,
      );

      // Source badge for general AI knowledge when citations empty
      expect(find.byKey(const ValueKey('src_ai_a1')), findsOneWidget);
      expect(find.text('Kiến thức chung AI'), findsOneWidget);

      // Context strip shows selected filename and working Change button
      expect(find.text('Giao_trinh_CTDL_Chuong_1.pdf'), findsOneWidget);
      final changeBtn = find.byKey(const ValueKey('chat_context_change_chip'));
      expectMinTouchTarget(tester, changeBtn);
      await tester.tap(changeBtn);
      await tester.pumpAndSettle();
      expect(openedPicker, isTrue);

      // Send button is disabled when input is empty, enabled when text entered
      final sendBtnFinder = find.byKey(const ValueKey('chat_send_button'));
      expect(tester.widget<IconButton>(sendBtnFinder).onPressed, isNull);
      await tester.enterText(
        find.byKey(const ValueKey('chat_input_field')),
        'Độ phức tạp trung bình?',
      );
      await tester.pump();
      expect(tester.widget<IconButton>(sendBtnFinder).onPressed, isNotNull);

      // Scroll-to-bottom button works
      final scrollBtn = find.byKey(const ValueKey('chat_scroll_to_bottom_button'));
      expect(scrollBtn, findsOneWidget);
      expectMinTouchTarget(tester, scrollBtn);
      await tester.tap(scrollBtn);
      await tester.pumpAndSettle();
      expect(scrolledDown, isTrue);

      // Follow-up chips appear after last assistant message
      expect(find.byKey(const ValueKey('chat_followup_chips')), findsOneWidget);
      await tester.tap(find.text('Giải thích dễ hiểu hơn'));
      await tester.pumpAndSettle();
      expect(sentText, 'Giải thích dễ hiểu hơn');
    },
  );

  testWidgets('ThinkingBubble cycles through friendly stages', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    final state = TutorChatUiState(
      courses: const [
        SelectableCourse(id: 'c1', name: 'CTDL', documentCount: 1),
      ],
      selectedCourseId: 'c1',
      isSending: true,
      messages: [
        ChatMessageModel(
          id: 'u1',
          sessionId: 'sess-3',
          role: 'user',
          content: 'Hỏi thử',
          createdAt: DateTime.utc(2026, 12, 25),
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildSmartStudyTestTheme(Brightness.dark),
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 800),
            disableAnimations: true,
          ),
          child: TutorChatView(
            uiState: state,
            inputController: controller,
            onSend: (_) {},
            onOpenDocumentPicker: () {},
            onTapCitation: (_) {},
            onFeedback: (_, __) {},
            onRetryLastFailed: () {},
          ),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.text('Đang tìm đoạn liên quan trong giáo trình...'),
      findsOneWidget,
    );
    await tester.pump(const Duration(milliseconds: 1900));
    expect(find.text('Đang đối chiếu trang gốc...'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1900));
    expect(find.text('Đang soạn câu trả lời...'), findsOneWidget);
  });
}
