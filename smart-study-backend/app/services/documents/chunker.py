from dataclasses import dataclass

from app.services.documents.pdf_extractor import ExtractedPage


@dataclass
class TextChunk:
    page_number: int
    chunk_index: int
    content: str


def chunk_pages(
    pages: list[ExtractedPage],
    chunk_size: int = 700,
    chunk_overlap: int = 120,
) -> list[TextChunk]:
    """Split extracted pages into overlapping chunks while preserving exact page_number."""
    if chunk_size <= 0:
        raise ValueError("chunk_size must be positive")
    step = max(1, chunk_size - max(0, chunk_overlap))

    chunks: list[TextChunk] = []
    global_index = 0

    for page in pages:
        text = page.text.strip()
        if not text:
            continue

        start = 0
        length = len(text)
        while start < length:
            end = min(length, start + chunk_size)
            # Prefer breaking on whitespace near the end to avoid mid-word cuts
            if end < length:
                split_pos = text.rfind(" ", start + int(chunk_size * 0.6), end)
                if split_pos != -1:
                    end = split_pos

            snippet = text[start:end].strip()
            if snippet:
                chunks.append(
                    TextChunk(
                        page_number=page.page_number,
                        chunk_index=global_index,
                        content=snippet,
                    )
                )
                global_index += 1

            if end >= length:
                break
            start = max(start + 1, end - chunk_overlap)

    return chunks
