import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/core/widgets/ai/ai_widgets.dart';
import 'package:smart_study_flutter/features/tutor/data/models/citation_item.dart';

import '../../../helpers/widget_test_harness.dart';

void main() {
  const sampleCitation = CitationItem(
    documentId: 'doc-java-oop-001',
    documentName: 'Giao_trinh_Lap_trinh_Huong_doi_tuong_Java_PTIT_Phien_ban_rat_dai_de_kiem_tra_ellipsis.pdf',
    page: 42,
    chunkId: 'chunk-java-p42-01',
    excerpt:
        'Tính đa hình cho phép một biến tham chiếu kiểu lớp cha trỏ tới đối '
        'tượng của lớp con tại thời điểm chạy thông qua Dynamic Method Dispatch.',
  );

  for (final brightness in Brightness.values) {
    testWidgets(
      'CitationChip & CitationBottomSheet work cleanly (${brightness.name}, 360dp, 1.3x)',
      (tester) async {
        String? receivedDocId;
        int? receivedPage;
        String? receivedExcerpt;

        await pumpThemedWidget(
          tester,
          Builder(
            builder: (context) => Padding(
              padding: const EdgeInsets.all(16),
              child: Align(
                alignment: Alignment.topLeft,
                child: CitationChip(
                  citation: sampleCitation,
                  onTap: () {
                    showCitationBottomSheet(
                      context,
                      citation: sampleCitation,
                      onOpenPage: (docId, page, excerpt) {
                        receivedDocId = docId;
                        receivedPage = page;
                        receivedExcerpt = excerpt;
                      },
                    );
                  },
                ),
              ),
            ),
          ),
          brightness: brightness,
          surfaceSize: const Size(360, 800),
          textScale: 1.3,
        );

        expect(tester.takeException(), isNull);
        final chipFinder = find.byType(CitationChip);
        expect(find.textContaining('Tr. 42'), findsOneWidget);
        expectMinTouchTarget(tester, chipFinder);

        await tester.tap(chipFinder);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          find.descendant(
            of: find.byType(CitationBottomSheet),
            matching: find.text(sampleCitation.documentName),
          ),
          findsOneWidget,
        );
        expect(find.text('Trang 42'), findsOneWidget);
        expect(find.text(sampleCitation.excerpt), findsOneWidget);

        final openBtn = find.byKey(const ValueKey('citation_open_page_button'));
        expectMinTouchTarget(tester, openBtn);
        await tester.tap(openBtn);
        await tester.pumpAndSettle();

        expect(receivedDocId, sampleCitation.documentId);
        expect(receivedPage, 42);
        expect(receivedExcerpt, sampleCitation.excerpt);
      },
    );
  }

  testWidgets('CitationChip card mode displays direct source subtitle', (tester) async {
    await pumpThemedWidget(
      tester,
      Padding(
        padding: const EdgeInsets.all(16),
        child: CitationChip(
          citation: sampleCitation,
          showDirectSourceSubtitle: true,
          onTap: () {},
        ),
      ),
    );

    expect(find.text('Nguồn trích dẫn trực tiếp'), findsOneWidget);
    expect(find.textContaining('Tr. 42'), findsOneWidget);
    expectMinTouchTarget(tester, find.byType(CitationChip));
  });
}
