from dataclasses import dataclass

import fitz  # PyMuPDF


@dataclass
class ExtractedPage:
    page_number: int  # 1-based
    text: str


def extract_pdf_pages(file_path: str) -> list[ExtractedPage]:
    """Extract clean text page-by-page from a PDF using PyMuPDF."""
    pages: list[ExtractedPage] = []
    with fitz.open(file_path) as pdf:
        for idx, page in enumerate(pdf, start=1):
            raw_text = page.get_text("text") or ""
            cleaned = "\n".join(line.strip() for line in raw_text.splitlines() if line.strip())
            if cleaned:
                pages.append(ExtractedPage(page_number=idx, text=cleaned))
    return pages
