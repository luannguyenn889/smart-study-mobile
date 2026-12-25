import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Hiển thị nội dung trả lời Markdown từ LLM theo chuẩn Clean Academic Material 3.
///
/// Không phụ thuộc package ngoài (`pubspec.yaml` giữ nguyên), dùng 100%
/// `Theme.of(context)` tokens (không hardcode mã màu hex).
/// Hỗ trợ:
/// - Tiêu đề (`#`, `##`, `###`)
/// - Đoạn văn (`15px`, `line-height: 1.6` dễ đọc tiếng Việt)
/// - In đậm (`**...**`, `__...__`), in nghiêng (`*...*`), inline code (`` `...` ``)
/// - Danh sách chấm (`- `, `* `, `• `) và danh sách đánh số (`1. `, `2. `)
/// - Trích dẫn khối (`> ...`), đường kẻ ngang (`---`, `***`)
/// - Khối mã (```` ```lang ... ``` ````) có cuộn ngang và nút sao chép `48×48dp`
class AiMarkdownBody extends StatelessWidget {
  const AiMarkdownBody({
    super.key,
    required this.content,
    this.textColor,
  });

  final String content;
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    final blocks = _parseMarkdownBlocks(content);
    if (blocks.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < blocks.length; i++) ...[
          if (i > 0) SizedBox(height: _gapBefore(blocks[i], blocks[i - 1])),
          _buildBlock(context, blocks[i]),
        ],
      ],
    );
  }

  double _gapBefore(_MdBlock current, _MdBlock previous) {
    if (current is _MdHeadingBlock) return 14;
    if (current is _MdCodeBlock || previous is _MdCodeBlock) return 12;
    if (current is _MdDividerBlock || previous is _MdDividerBlock) return 12;
    if (current is _MdQuoteBlock || previous is _MdQuoteBlock) return 10;
    if ((current is _MdBulletBlock && previous is _MdBulletBlock) ||
        (current is _MdNumberedBlock && previous is _MdNumberedBlock)) {
      return 6;
    }
    if (previous is _MdHeadingBlock) return 6;
    return 10;
  }

  Widget _buildBlock(BuildContext context, _MdBlock block) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final resolvedColor = textColor ?? colorScheme.onSurface;
    final bodyStyle = (textTheme.bodyMedium ?? const TextStyle(fontSize: 15))
        .copyWith(fontSize: 15, height: 1.6, color: resolvedColor);

    switch (block) {
      case _MdHeadingBlock(:final level, :final text):
        final headingStyle = (switch (level) {
                  1 => textTheme.titleMedium,
                  2 => textTheme.titleSmall,
                  _ => textTheme.bodyLarge,
                } ??
                bodyStyle)
            .copyWith(
              fontWeight: FontWeight.w700,
              height: 1.35,
              color: colorScheme.onSurface,
            );
        return Text.rich(
          TextSpan(
            children: _parseInlineSpans(text, headingStyle, colorScheme),
          ),
        );

      case _MdParagraphBlock(:final text):
        return Text.rich(
          TextSpan(
            children: _parseInlineSpans(text, bodyStyle, colorScheme),
          ),
        );

      case _MdBulletBlock(:final text):
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.only(top: 9, right: 10, left: 4),
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: colorScheme.primary,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: _parseInlineSpans(text, bodyStyle, colorScheme),
                ),
              ),
            ),
          ],
        );

      case _MdNumberedBlock(:final marker, :final text):
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 8, left: 2),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 22),
                child: Text(
                  marker,
                  style: bodyStyle.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colorScheme.primary,
                  ),
                ),
              ),
            ),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: _parseInlineSpans(text, bodyStyle, colorScheme),
                ),
              ),
            ),
          ],
        );

      case _MdQuoteBlock(:final text):
        return Container(
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerLow,
            borderRadius: const BorderRadius.horizontal(
              right: Radius.circular(8),
            ),
            border: Border(
              left: BorderSide(color: colorScheme.primary, width: 3),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Text.rich(
            TextSpan(
              children: _parseInlineSpans(
                text,
                bodyStyle.copyWith(color: colorScheme.onSurfaceVariant),
                colorScheme,
              ),
            ),
          ),
        );

      case _MdDividerBlock():
        return Divider(
          height: 16,
          thickness: 1,
          color: colorScheme.outlineVariant,
        );

      case _MdCodeBlock(:final language, :final code):
        return _MarkdownCodeCard(language: language, code: code);
    }
  }
}

class _MarkdownCodeCard extends StatelessWidget {
  const _MarkdownCodeCard({required this.language, required this.code});

  final String language;
  final String code;

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Đã sao chép đoạn mã'),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final label = language.trim().isEmpty ? 'code' : language.trim();

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
              padding: const EdgeInsets.only(left: 12, right: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Sao chép đoạn mã',
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    onPressed: () => _copy(context),
                    icon: Icon(
                      Icons.content_copy_rounded,
                      size: 18,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: colorScheme.outlineVariant),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.all(12),
              child: Text(
                code,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 13,
                  height: 1.5,
                  color: colorScheme.onSurface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

sealed class _MdBlock {
  const _MdBlock();
}

final class _MdHeadingBlock extends _MdBlock {
  const _MdHeadingBlock({required this.level, required this.text});

  final int level;
  final String text;
}

final class _MdParagraphBlock extends _MdBlock {
  const _MdParagraphBlock(this.text);

  final String text;
}

final class _MdBulletBlock extends _MdBlock {
  const _MdBulletBlock(this.text);

  final String text;
}

final class _MdNumberedBlock extends _MdBlock {
  const _MdNumberedBlock({required this.marker, required this.text});

  final String marker;
  final String text;
}

final class _MdQuoteBlock extends _MdBlock {
  const _MdQuoteBlock(this.text);

  final String text;
}

final class _MdDividerBlock extends _MdBlock {
  const _MdDividerBlock();
}

final class _MdCodeBlock extends _MdBlock {
  const _MdCodeBlock({required this.language, required this.code});

  final String language;
  final String code;
}

final RegExp _headingRe = RegExp(r'^(#{1,3})\s+(.+)$');
final RegExp _bulletRe = RegExp(r'^[-*•]\s+(.+)$');
final RegExp _numberedRe = RegExp(r'^(\d+[.)])\s+(.+)$');
final RegExp _dividerRe = RegExp(r'^(-{3,}|\*{3,}|_{3,})$');

List<_MdBlock> _parseMarkdownBlocks(String raw) {
  final lines = raw.replaceAll('\r\n', '\n').split('\n');
  final blocks = <_MdBlock>[];
  final paragraphBuf = <String>[];
  final quoteBuf = <String>[];
  var inCode = false;
  var codeLang = '';
  final codeBuf = <String>[];

  void flushParagraph() {
    if (paragraphBuf.isNotEmpty) {
      blocks.add(_MdParagraphBlock(paragraphBuf.join('\n').trim()));
      paragraphBuf.clear();
    }
  }

  void flushQuote() {
    if (quoteBuf.isNotEmpty) {
      blocks.add(_MdQuoteBlock(quoteBuf.join('\n').trim()));
      quoteBuf.clear();
    }
  }

  for (final rawLine in lines) {
    final trimmed = rawLine.trim();

    if (trimmed.startsWith('```')) {
      if (inCode) {
        blocks.add(
          _MdCodeBlock(
            language: codeLang,
            code: codeBuf.join('\n'),
          ),
        );
        codeBuf.clear();
        codeLang = '';
        inCode = false;
      } else {
        flushParagraph();
        flushQuote();
        inCode = true;
        codeLang = trimmed.substring(3).trim();
      }
      continue;
    }

    if (inCode) {
      codeBuf.add(rawLine);
      continue;
    }

    if (trimmed.isEmpty) {
      flushParagraph();
      flushQuote();
      continue;
    }

    if (_dividerRe.hasMatch(trimmed)) {
      flushParagraph();
      flushQuote();
      blocks.add(const _MdDividerBlock());
      continue;
    }

    if (trimmed.startsWith('>')) {
      flushParagraph();
      quoteBuf.add(trimmed.substring(1).trim());
      continue;
    } else {
      flushQuote();
    }

    final headingMatch = _headingRe.firstMatch(trimmed);
    if (headingMatch != null) {
      flushParagraph();
      final level = headingMatch.group(1)!.length;
      blocks.add(
        _MdHeadingBlock(level: level, text: headingMatch.group(2)!.trim()),
      );
      continue;
    }

    final bulletMatch = _bulletRe.firstMatch(trimmed);
    if (bulletMatch != null) {
      flushParagraph();
      blocks.add(_MdBulletBlock(bulletMatch.group(1)!.trim()));
      continue;
    }

    final numMatch = _numberedRe.firstMatch(trimmed);
    if (numMatch != null) {
      flushParagraph();
      blocks.add(
        _MdNumberedBlock(
          marker: numMatch.group(1)!,
          text: numMatch.group(2)!.trim(),
        ),
      );
      continue;
    }

    paragraphBuf.add(rawLine.trimRight());
  }

  if (inCode && codeBuf.isNotEmpty) {
    blocks.add(_MdCodeBlock(language: codeLang, code: codeBuf.join('\n')));
  }
  flushParagraph();
  flushQuote();
  return blocks;
}

final RegExp _inlineRe = RegExp(
  r'`([^`\n]+)`|\*\*([^*\n]+?)\*\*|__([^_\n]+?)__|\*([^*\n]+?)\*',
);

List<InlineSpan> _parseInlineSpans(
  String text,
  TextStyle baseStyle,
  ColorScheme colorScheme,
) {
  final spans = <InlineSpan>[];
  var cursor = 0;

  for (final match in _inlineRe.allMatches(text)) {
    if (match.start > cursor) {
      spans.add(
        TextSpan(text: text.substring(cursor, match.start), style: baseStyle),
      );
    }

    final code = match.group(1);
    final boldStar = match.group(2);
    final boldUnder = match.group(3);
    final italic = match.group(4);

    if (code != null) {
      spans.add(
        TextSpan(
          text: ' $code ',
          style: baseStyle.copyWith(
            fontFamily: 'monospace',
            fontSize: (baseStyle.fontSize ?? 15) - 1.5,
            backgroundColor: colorScheme.surfaceContainerHighest,
            color: colorScheme.primary,
            fontWeight: FontWeight.w500,
          ),
        ),
      );
    } else if (boldStar != null || boldUnder != null) {
      spans.add(
        TextSpan(
          text: boldStar ?? boldUnder,
          style: baseStyle.copyWith(fontWeight: FontWeight.w700),
        ),
      );
    } else if (italic != null) {
      spans.add(
        TextSpan(
          text: italic,
          style: baseStyle.copyWith(fontStyle: FontStyle.italic),
        ),
      );
    }

    cursor = match.end;
  }

  if (cursor < text.length) {
    spans.add(TextSpan(text: text.substring(cursor), style: baseStyle));
  }

  return spans;
}
