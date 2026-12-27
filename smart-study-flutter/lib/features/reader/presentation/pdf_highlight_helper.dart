typedef TextMatchSpan = ({int start, int end});

/// Builds ordered regex search patterns from a RAG citation excerpt so text
/// matching succeeds even when line breaks differ or when the backend chunker
/// prepended a carried-forward section heading on line 1.
List<RegExp> buildPdfHighlightPatterns(String? rawExcerpt) {
  final cleaned = _cleanExcerpt(rawExcerpt);
  if (cleaned.isEmpty) return const <RegExp>[];

  final lines = cleaned
      .split(RegExp(r'\r?\n'))
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList(growable: false);

  final seen = <String>{};
  final patterns = <RegExp>[];

  void addWords(List<String> words) {
    if (words.isEmpty) return;
    final source = words.map(RegExp.escape).join(r'[\s\u00A0]+');
    if (source.isNotEmpty && seen.add(source)) {
      patterns.add(RegExp(source, caseSensitive: false));
    }
  }

  // 1. Try body without line 1 first (line 1 may be a carried heading from
  // an earlier page injected by the backend chunker).
  if (lines.length > 1) {
    addWords(_splitWords(lines.skip(1).join(' ')));
    for (final line in lines) {
      final lineWords = _splitWords(line);
      if (lineWords.length >= 3) {
        addWords(lineWords);
      }
    }
  }

  final allWords = _splitWords(cleaned);
  addWords(allWords);

  // 2. Try progressive prefix slices and sliding windows across the excerpt.
  if (allWords.length > 12) {
    addWords(allWords.sublist(0, 12));
  }
  for (final windowSize in <int>[8, 5, 4]) {
    if (allWords.length <= windowSize) continue;
    final step = windowSize >= 8 ? 3 : 2;
    for (var start = 0; start + windowSize <= allWords.length; start += step) {
      addWords(allWords.sublist(start, start + windowSize));
    }
  }
  if (allWords.length >= 3) {
    addWords(allWords.sublist(0, 3));
  }

  return List<RegExp>.unmodifiable(patterns);
}

/// Finds merged character spans on [pageText] matching parts of [rawExcerpt].
List<TextMatchSpan> findPdfHighlightSpans(String pageText, String? rawExcerpt) {
  if (pageText.isEmpty) return const <TextMatchSpan>[];
  final cleaned = _cleanExcerpt(rawExcerpt);
  if (cleaned.isEmpty) return const <TextMatchSpan>[];

  final lines = cleaned
      .split(RegExp(r'\r?\n'))
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList(growable: false);

  final collected = <TextMatchSpan>[];

  bool collectMatches(List<String> words) {
    if (words.isEmpty) return false;
    final pattern = RegExp(
      words.map(RegExp.escape).join(r'[\s\u00A0]+'),
      caseSensitive: false,
    );
    var matched = false;
    for (final match in pattern.allMatches(pageText)) {
      if (match.end > match.start) {
        collected.add((start: match.start, end: match.end));
        matched = true;
      }
    }
    return matched;
  }

  // First try the whole excerpt (or body without carried heading on line 1).
  final allWords = _splitWords(cleaned);
  if (collectMatches(allWords)) {
    return _mergeSpans(collected);
  }
  if (lines.length > 1 && collectMatches(_splitWords(lines.skip(1).join(' ')))) {
    return _mergeSpans(collected);
  }

  // Try matching individual lines/sentences so carried headings or single noisy
  // lines do not prevent the rest of the excerpt from highlighting.
  if (lines.length > 1) {
    for (final line in lines) {
      final lineWords = _splitWords(line);
      if (lineWords.length >= 3) {
        collectMatches(lineWords);
      }
    }
    if (collected.isNotEmpty) {
      return _mergeSpans(collected);
    }
  }

  // Fallback: sliding word windows across the excerpt (handles mid-word cuts,
  // slightly differing line wraps, or partial OCR/extraction differences).
  for (final windowSize in <int>[6, 4, 3]) {
    if (allWords.length < windowSize) continue;
    for (var start = 0; start + windowSize <= allWords.length; start += 2) {
      collectMatches(allWords.sublist(start, start + windowSize));
    }
    if (collected.isNotEmpty) {
      return _mergeSpans(collected);
    }
  }

  if (allWords.length <= 2) {
    collectMatches(allWords);
  }
  return _mergeSpans(collected);
}

String _cleanExcerpt(String? rawExcerpt) {
  if (rawExcerpt == null) return '';
  var cleaned = rawExcerpt.trim();
  while (cleaned.endsWith('...') || cleaned.endsWith('…')) {
    cleaned = cleaned.endsWith('...')
        ? cleaned.substring(0, cleaned.length - 3).trimRight()
        : cleaned.substring(0, cleaned.length - 1).trimRight();
  }
  return cleaned;
}

List<String> _splitWords(String text) => text
    .split(RegExp(r'\s+'))
    .where((word) => word.isNotEmpty)
    .toList(growable: false);

List<TextMatchSpan> _mergeSpans(List<TextMatchSpan> spans) {
  if (spans.isEmpty) return const <TextMatchSpan>[];
  final sorted = List<TextMatchSpan>.of(spans)
    ..sort((a, b) => a.start.compareTo(b.start));

  final merged = <TextMatchSpan>[sorted.first];
  for (var i = 1; i < sorted.length; i++) {
    final next = sorted[i];
    final prev = merged.last;
    if (next.start <= prev.end + 2) {
      merged[merged.length - 1] = (
        start: prev.start,
        end: next.end > prev.end ? next.end : prev.end,
      );
    } else {
      merged.add(next);
    }
  }
  return List<TextMatchSpan>.unmodifiable(merged);
}
