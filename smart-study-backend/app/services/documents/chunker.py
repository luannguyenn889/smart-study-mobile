from __future__ import annotations

import re
from dataclasses import dataclass

from app.services.documents.pdf_extractor import ExtractedPage


@dataclass
class TextChunk:
    page_number: int
    chunk_index: int
    content: str


# Matches Markdown headings, Vietnamese/English named sections, and numbered headings.
_MD_HEADING_RE = re.compile(r"^#{1,6}\s+\S")
_NAMED_SECTION_RE = re.compile(
    r"^(?:chương|phần|bài|mục|chủ đề|chapter|section|part|unit|lesson|topic|appendix|phụ lục)\s+"
    r"(?:\d+(?:\.\d+)*|[IVXLCDM]+)\b",
    re.IGNORECASE,
)
_NUMBERED_HEADING_RE = re.compile(
    r"^(?:\d+(?:\.\d+){0,3}\.?|[IVXLCDM]+\.)\s+\S"
)
# Split sentences on terminal punctuation followed by whitespace (avoiding decimals like 3.14).
_SENTENCE_SPLIT_RE = re.compile(r"(?<=[.!?…])\s+|(?<=;)\s+")
_ABBREVIATION_END_RE = re.compile(
    r"\b(?:vd|tp|ts|pgs|gs|ths|bs|mr|mrs|ms|dr|prof|e\.g|i\.e|etc|vs|fig|ch|no|vol|p|pp|v\.v)\.$",
    re.IGNORECASE,
)


def _is_heading_line(line: str) -> bool:
    """Return True if a single stripped line looks like a document/section heading."""
    s = line.strip()
    if not s or len(s) > 120:
        return False
    # Exclude lines that clearly look like normal prose sentences ending in punctuation
    # or list items with long explanations.
    if _MD_HEADING_RE.match(s):
        return True
    if s.endswith((",", ";", "?", "!")):
        return False
    if _NAMED_SECTION_RE.match(s):
        return len(s) <= 100
    if _NUMBERED_HEADING_RE.match(s):
        # Short numbered title (not a long numbered sentence ending with a period)
        if s.endswith(".") and len(s.split()) > 6:
            return False
        return len(s) <= 90 and len(s.split()) <= 14
    # Short ALL-CAPS headings (e.g., "TỔNG QUAN HỆ ĐIỀU HÀNH", "DEADLOCK CONDITIONS")
    letters = [ch for ch in s if ch.isalpha()]
    if len(letters) >= 4 and len(s) <= 80 and not s.endswith("."):
        upper_ratio = sum(1 for ch in letters if ch.isupper()) / len(letters)
        if upper_ratio >= 0.85:
            return True
    return False


def _split_sentences(text: str) -> list[str]:
    """Split text into sentences without breaking common abbreviations or decimals."""
    cleaned = text.strip()
    if not cleaned:
        return []
    raw_parts = _SENTENCE_SPLIT_RE.split(cleaned)
    sentences: list[str] = []
    for part in raw_parts:
        part = part.strip()
        if not part:
            continue
        if sentences and (
            _ABBREVIATION_END_RE.search(sentences[-1])
            or re.match(r"^\d+(?:\.\d+)*$", sentences[-1])
        ):
            sentences[-1] = f"{sentences[-1]} {part}"
        else:
            sentences.append(part)
    return sentences


def _split_oversized_unit(unit: str, chunk_size: int) -> list[str]:
    """Recursively split a single unit larger than chunk_size: paragraph -> line -> sentence -> word -> char."""
    text = unit.strip()
    if not text:
        return []
    if len(text) <= chunk_size:
        return [text]

    # Try progressively finer separators.
    for separator_kind in ("paragraph", "line", "sentence", "word"):
        if separator_kind == "paragraph":
            if "\n\n" not in text:
                continue
            pieces = [p.strip() for p in re.split(r"\n{2,}", text) if p.strip()]
            joiner = "\n\n"
        elif separator_kind == "line":
            if "\n" not in text:
                continue
            pieces = [p.strip() for p in text.splitlines() if p.strip()]
            joiner = "\n"
        elif separator_kind == "sentence":
            pieces = _split_sentences(text)
            joiner = " "
        else:
            pieces = [p for p in text.split(" ") if p]
            joiner = " "

        if len(pieces) <= 1:
            continue

        result: list[str] = []
        current = ""
        for piece in pieces:
            if len(piece) > chunk_size:
                if current:
                    result.append(current)
                    current = ""
                result.extend(_split_oversized_unit(piece, chunk_size))
                continue

            candidate = piece if not current else f"{current}{joiner}{piece}"
            if len(candidate) <= chunk_size:
                current = candidate
            else:
                if current:
                    result.append(current)
                current = piece
        if current:
            result.append(current)
        return result

    # Hard character split fallback for unbroken strings exceeding chunk_size.
    return [text[i : i + chunk_size] for i in range(0, len(text), chunk_size)]


def _split_into_sections(text: str) -> list[tuple[str | None, str]]:
    """Split page text into (heading, body) sections using heading heuristics."""
    lines = [line.strip() for line in text.replace("\r\n", "\n").splitlines()]
    sections: list[tuple[str | None, str]] = []
    current_heading: str | None = None
    body_lines: list[str] = []

    def flush() -> None:
        body = "\n".join(body_lines).strip()
        # Preserve blank lines between paragraphs if present inside body_lines
        body = re.sub(r"\n{3,}", "\n\n", body)
        if body or current_heading:
            sections.append((current_heading, body))
        body_lines.clear()

    for line in lines:
        if not line:
            if body_lines and body_lines[-1] != "":
                body_lines.append("")
            continue
        if _is_heading_line(line):
            # Flush previous section before starting a new heading section.
            if current_heading is not None or any(l for l in body_lines):
                flush()
            current_heading = line
        else:
            body_lines.append(line)

    if current_heading is not None or any(l for l in body_lines):
        flush()

    return sections


def _build_overlap_units(units: list[str], max_overlap: int) -> list[str]:
    """Keep trailing whole units (sentences/lines) whose combined length fits within max_overlap."""
    if max_overlap <= 0 or not units:
        return []
    overlap: list[str] = []
    total = 0
    for unit in reversed(units):
        added = len(unit) if not overlap else len(unit) + 1
        if overlap and total + added > max_overlap:
            break
        if total + added > max_overlap:
            break
        overlap.insert(0, unit)
        total += added
    return overlap


def _chunk_section(
    heading: str | None,
    body: str,
    chunk_size: int,
    chunk_overlap: int,
) -> list[str]:
    """Pack a single section into chunks using recursive paragraph -> line -> sentence splits."""
    effective_heading = (
        heading if heading and len(heading) < int(chunk_size * 0.4) else None
    )
    prefix = f"{effective_heading}\n" if effective_heading else ""
    body_budget = max(1, chunk_size - len(prefix))

    if not body:
        return [heading] if heading else []

    if heading and not effective_heading:
        # Heading itself is long; treat it as part of body text.
        body = f"{heading}\n{body}"

    # Break body into semantic units: paragraphs -> lines -> sentences (splitting oversized recursively).
    paragraphs = [p.strip() for p in re.split(r"\n{2,}", body) if p.strip()]
    units: list[str] = []
    for para in paragraphs:
        if len(para) <= body_budget:
            units.append(para)
        else:
            for line in (ln.strip() for ln in para.splitlines() if ln.strip()):
                if len(line) <= body_budget:
                    units.append(line)
                else:
                    for sent in _split_sentences(line):
                        if len(sent) <= body_budget:
                            units.append(sent)
                        else:
                            units.extend(_split_oversized_unit(sent, body_budget))

    if not units:
        return [f"{prefix}{body}".strip()] if body else []

    chunks: list[str] = []
    current_units: list[str] = []
    current_len = 0
    effective_overlap = min(max(0, chunk_overlap), max(0, body_budget // 2))

    for unit in units:
        sep_len = 0 if not current_units else 1
        if current_units and current_len + sep_len + len(unit) > body_budget:
            chunks.append(f"{prefix}{' '.join(current_units)}".strip())
            overlap_units = _build_overlap_units(current_units, effective_overlap)
            current_units = overlap_units
            current_len = sum(len(u) for u in current_units) + max(
                0, len(current_units) - 1
            )
            # Ensure adding the next unit still fits after overlap; drop oldest overlap if needed.
            while (
                current_units
                and current_len + 1 + len(unit) > body_budget
            ):
                dropped = current_units.pop(0)
                current_len = max(
                    0,
                    sum(len(u) for u in current_units)
                    + max(0, len(current_units) - 1),
                )
                if not dropped:
                    break

        current_units.append(unit)
        current_len = sum(len(u) for u in current_units) + max(
            0, len(current_units) - 1
        )

    if current_units:
        chunks.append(f"{prefix}{' '.join(current_units)}".strip())

    return chunks


def chunk_pages(
    pages: list[ExtractedPage],
    chunk_size: int = 700,
    chunk_overlap: int = 120,
) -> list[TextChunk]:
    """
    Recursively split extracted pages into overlapping chunks by:
    heading -> paragraph -> line -> sentence -> word -> char,
    while preserving exact page_number and carrying forward active headings.
    """
    if chunk_size <= 0:
        raise ValueError("chunk_size must be positive")
    overlap = max(0, min(chunk_overlap, chunk_size - 1))

    chunks: list[TextChunk] = []
    global_index = 0
    carry_heading: str | None = None

    for page in pages:
        text = page.text.strip()
        if not text:
            continue

        sections = _split_into_sections(text)
        page_chunks: list[str] = []

        for idx, (heading, body) in enumerate(sections):
            if heading is not None:
                carry_heading = heading
                section_heading = heading
            else:
                section_heading = carry_heading

            if not body and idx < len(sections) - 1:
                continue

            section_chunks = _chunk_section(
                heading=section_heading,
                body=body,
                chunk_size=chunk_size,
                chunk_overlap=overlap,
            )
            page_chunks.extend(section_chunks)

        # Avoid emitting a lone tiny heading chunk when followed by nothing useful
        # (unless it's the only content on the page).
        for snippet in page_chunks:
            cleaned = snippet.strip()
            if not cleaned:
                continue
            chunks.append(
                TextChunk(
                    page_number=page.page_number,
                    chunk_index=global_index,
                    content=cleaned,
                )
            )
            global_index += 1

    return chunks
