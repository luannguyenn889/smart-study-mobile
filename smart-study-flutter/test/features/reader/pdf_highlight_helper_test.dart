import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_flutter/features/reader/presentation/pdf_highlight_helper.dart';

void main() {
  test('returns empty list for null or blank excerpt', () {
    expect(buildPdfHighlightPatterns(null), isEmpty);
    expect(buildPdfHighlightPatterns('   ...  '), isEmpty);
    expect(findPdfHighlightSpans('Some text', null), isEmpty);
  });

  test('builds whitespace-tolerant patterns and strips trailing ellipsis', () {
    final patterns = buildPdfHighlightPatterns(
      'Tinh da hinh trong Java cho phep doi tuong the hien nhieu hinh thai...',
    );

    expect(patterns, isNotEmpty);
    const pdfPageText =
        '1.2 Khai niem:\nTinh da hinh trong Java\ncho phep   doi tuong the hien nhieu hinh thai khac nhau.';
    expect(patterns.any((pattern) => pattern.hasMatch(pdfPageText)), isTrue);
  });

  test('highlights body even when line 1 is a carried-forward heading', () {
    const pageText =
        '43\nTránh việc xung đột khi đặt tên lớp.\nVì các lớp không cùng package thì có thể đặt tên trùng nhau.';
    const excerptWithCarriedHeading =
        '3.2 Package trong Java\nTránh việc xung đột khi đặt tên lớp. Vì các lớp không cùng package thì có thể đặt tên trùng nhau...';

    final spans = findPdfHighlightSpans(pageText, excerptWithCarriedHeading);
    expect(spans, isNotEmpty);
    final matched = spans
        .map((span) => pageText.substring(span.start, span.end))
        .join(' ');
    expect(matched, contains('Tránh việc xung đột khi đặt tên lớp.'));
    expect(matched, contains('trùng nhau'));
  });

  test('falls back to sliding word windows across noisy text', () {
    const pageText =
        'Encapsulation helps hide internal object state safely in Java.';
    const excerpt = '12. Encapsulation helps hide internal object state.';

    final spans = findPdfHighlightSpans(pageText, excerpt);
    expect(spans, isNotEmpty);
    final matched = pageText.substring(spans.first.start, spans.first.end);
    expect(matched, contains('Encapsulation helps hide internal object state'));
  });
}
