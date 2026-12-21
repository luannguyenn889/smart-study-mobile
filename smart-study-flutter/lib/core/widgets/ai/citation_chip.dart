import 'package:flutter/material.dart';

import '../../../features/tutor/data/models/citation_item.dart';

/// Chip / thẻ trích dẫn nguồn (`Tên file • Tr. X`) đồng bộ `04-ai-tutor-chat.png`.
///
/// Tuân thủ `ui-ux-pro-max`: tên tệp dài co gọn bằng `TextOverflow.ellipsis`,
/// còn hậu tố số trang `• Tr. X` **không bao giờ bị cắt mất**. Touch target ≥ 48dp.
class CitationChip extends StatelessWidget {
  const CitationChip({
    super.key,
    required this.citation,
    required this.onTap,
    this.showDirectSourceSubtitle = false,
  });

  final CitationItem citation;
  final VoidCallback onTap;

  /// `true` hiển thị dạng thẻ 2 dòng kèm phụ đề *"Nguồn trích dẫn trực tiếp"*
  /// giống màn `04-ai-tutor-chat.png`. `false` hiển thị dạng chip gọn 1 dòng.
  final bool showDirectSourceSubtitle;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final borderRadius = BorderRadius.circular(12);

    return Semantics(
      button: true,
      label:
          'Xem trích dẫn ${citation.documentName}, trang ${citation.page}',
      child: Material(
        color: colorScheme.primaryContainer,
        shape: RoundedRectangleBorder(
          borderRadius: borderRadius,
          side: BorderSide(
            color: colorScheme.primary.withValues(alpha: 0.18),
            width: 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 12,
                vertical: showDirectSourceSubtitle ? 10 : 8,
              ),
              child: Row(
                mainAxisSize: showDirectSourceSubtitle
                    ? MainAxisSize.max
                    : MainAxisSize.min,
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      Icons.description_outlined,
                      size: 20,
                      color: colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (showDirectSourceSubtitle)
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _NonTruncatingPageLabel(
                            filename: citation.documentName,
                            pageText: ' • Tr. ${citation.page}',
                            style: textTheme.labelLarge?.copyWith(
                              color: colorScheme.onPrimaryContainer,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Nguồn trích dẫn trực tiếp',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelSmall?.copyWith(
                              color: colorScheme.onPrimaryContainer.withValues(
                                alpha: 0.78,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Flexible(
                      child: _NonTruncatingPageLabel(
                        filename: citation.documentName,
                        pageText: ' • Tr. ${citation.page}',
                        style: textTheme.labelLarge?.copyWith(
                          color: colorScheme.onPrimaryContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  const SizedBox(width: 8),
                  ExcludeSemantics(
                    child: Icon(
                      Icons.open_in_new_rounded,
                      size: 18,
                      color: colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NonTruncatingPageLabel extends StatelessWidget {
  const _NonTruncatingPageLabel({
    required this.filename,
    required this.pageText,
    required this.style,
  });

  final String filename;
  final String pageText;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            filename,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
        Flexible(
          flex: 0,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              pageText,
              maxLines: 1,
              softWrap: false,
              style: style,
            ),
          ),
        ),
      ],
    );
  }
}
