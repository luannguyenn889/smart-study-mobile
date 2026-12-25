from __future__ import annotations

import hashlib
import json
import logging
import shutil
import subprocess
import tempfile
from dataclasses import asdict, dataclass, field
from pathlib import Path

import fitz  # PyMuPDF

from app.core.config import get_settings

logger = logging.getLogger(__name__)


@dataclass
class TextBox:
    """Normalized word/block bounding box (0..1 relative to page width/height)."""

    text: str
    x0: float
    y0: float
    x1: float
    y1: float


@dataclass
class ExtractedPage:
    page_number: int  # 1-based
    text: str
    boxes: list[TextBox] = field(default_factory=list)
    used_ocr: bool = False


def _file_cache_key(file_path: str) -> str:
    hasher = hashlib.sha256()
    path = Path(file_path)
    if path.exists():
        hasher.update(path.read_bytes())
    else:
        hasher.update(file_path.encode("utf-8"))
    return hasher.hexdigest()[:16]


def get_ocr_cache_path(file_path: str, cache_dir: str | None = None) -> Path:
    settings = get_settings()
    root = Path(cache_dir or settings.ocr_cache_dir)
    root.mkdir(parents=True, exist_ok=True)
    return root / f"{_file_cache_key(file_path)}.json"


def save_ocr_coordinate_cache(
    file_path: str,
    pages: list[ExtractedPage],
    cache_dir: str | None = None,
) -> Path:
    cache_path = get_ocr_cache_path(file_path, cache_dir=cache_dir)
    payload = [
        {
            "page_number": p.page_number,
            "text": p.text,
            "used_ocr": p.used_ocr,
            "boxes": [asdict(b) for b in p.boxes],
        }
        for p in pages
    ]
    cache_path.write_text(json.dumps(payload, ensure_ascii=False), encoding="utf-8")
    return cache_path


def load_ocr_coordinate_cache(
    file_path: str,
    cache_dir: str | None = None,
) -> list[ExtractedPage] | None:
    cache_path = get_ocr_cache_path(file_path, cache_dir=cache_dir)
    if not cache_path.exists():
        return None
    try:
        raw = json.loads(cache_path.read_text(encoding="utf-8"))
        pages: list[ExtractedPage] = []
        for item in raw:
            boxes = [TextBox(**b) for b in (item.get("boxes") or [])]
            pages.append(
                ExtractedPage(
                    page_number=int(item["page_number"]),
                    text=str(item.get("text", "")),
                    boxes=boxes,
                    used_ocr=bool(item.get("used_ocr", False)),
                )
            )
        return pages
    except Exception as exc:
        logger.warning("Failed to load OCR coordinate cache %s: %s", cache_path, exc)
        return None


def _run_tesseract_ocr(page: fitz.Page, languages: str) -> tuple[str, list[TextBox]]:
    """Run Tesseract OCR on a scanned PDF page and capture normalized word bounding boxes."""
    pixmap = page.get_pixmap(dpi=200, colorspace=fitz.csGRAY)
    img_width = max(1, pixmap.width)
    img_height = max(1, pixmap.height)

    # Prefer pytesseract if installed
    try:
        import io

        import pytesseract
        from PIL import Image

        image = Image.open(io.BytesIO(pixmap.tobytes("png")))
        data = pytesseract.image_to_data(
            image,
            lang=languages,
            output_type=pytesseract.Output.DICT,
        )
        words: list[str] = []
        boxes: list[TextBox] = []
        count = len(data.get("text") or [])
        for i in range(count):
            word = (data["text"][i] or "").strip()
            if not word:
                continue
            x = float(data["left"][i])
            y = float(data["top"][i])
            w = float(data["width"][i])
            h = float(data["height"][i])
            words.append(word)
            boxes.append(
                TextBox(
                    text=word,
                    x0=round(x / img_width, 4),
                    y0=round(y / img_height, 4),
                    x1=round((x + w) / img_width, 4),
                    y1=round((y + h) / img_height, 4),
                )
            )
        return " ".join(words).strip(), boxes
    except ImportError:
        pass
    except Exception as exc:
        logger.warning("pytesseract OCR failed on page %d: %s", page.number + 1, exc)

    # Fallback: tesseract CLI if installed on PATH
    tesseract_bin = shutil.which("tesseract")
    if not tesseract_bin:
        logger.warning(
            "Scanned PDF page %d detected but Tesseract OCR is not installed.",
            page.number + 1,
        )
        return "", []

    try:
        with tempfile.TemporaryDirectory() as tmp_dir:
            img_path = Path(tmp_dir) / "page.png"
            out_base = Path(tmp_dir) / "out"
            pixmap.save(str(img_path))
            subprocess.run(
                [tesseract_bin, str(img_path), str(out_base), "-l", languages, "tsv"],
                check=True,
                capture_output=True,
                timeout=30,
            )
            tsv_path = out_base.with_suffix(".tsv")
            if not tsv_path.exists():
                return "", []
            lines = tsv_path.read_text(encoding="utf-8", errors="ignore").splitlines()
            words = []
            boxes = []
            for row in lines[1:]:
                cols = row.split("\t")
                if len(cols) < 12:
                    continue
                word = cols[11].strip()
                if not word:
                    continue
                x, y, w, h = float(cols[6]), float(cols[7]), float(cols[8]), float(cols[9])
                words.append(word)
                boxes.append(
                    TextBox(
                        text=word,
                        x0=round(x / img_width, 4),
                        y0=round(y / img_height, 4),
                        x1=round((x + w) / img_width, 4),
                        y1=round((y + h) / img_height, 4),
                    )
                )
            return " ".join(words).strip(), boxes
    except Exception as exc:
        logger.warning("tesseract CLI OCR failed on page %d: %s", page.number + 1, exc)
        return "", []


def _extract_pypdf_fallback(file_path: str) -> list[ExtractedPage]:
    try:
        from pypdf import PdfReader

        reader = PdfReader(file_path)
        pages: list[ExtractedPage] = []
        for idx, page in enumerate(reader.pages, start=1):
            raw = page.extract_text() or ""
            cleaned = "\n".join(line.strip() for line in raw.splitlines() if line.strip())
            if cleaned:
                pages.append(ExtractedPage(page_number=idx, text=cleaned))
        return pages
    except Exception:
        return []


def extract_pdf_pages(
    file_path: str,
    *,
    use_cache: bool = True,
    save_cache: bool = True,
) -> list[ExtractedPage]:
    """
    Extract clean text + normalized word coordinates page-by-page using PyMuPDF
    (with optional pypdf fallback and Tesseract OCR for scanned PDF pages).
    """
    settings = get_settings()
    if use_cache:
        cached = load_ocr_coordinate_cache(file_path)
        if cached is not None:
            return cached

    pages: list[ExtractedPage] = []
    try:
        with fitz.open(file_path) as pdf:
            for idx, page in enumerate(pdf, start=1):
                raw_text = page.get_text("text") or ""
                cleaned = "\n".join(
                    line.strip() for line in raw_text.splitlines() if line.strip()
                )
                boxes: list[TextBox] = []
                used_ocr = False

                if cleaned:
                    rect = page.rect
                    pw = max(1.0, float(rect.width))
                    ph = max(1.0, float(rect.height))
                    for word_info in page.get_text("words"):
                        x0, y0, x1, y1, word = (
                            float(word_info[0]),
                            float(word_info[1]),
                            float(word_info[2]),
                            float(word_info[3]),
                            str(word_info[4]).strip(),
                        )
                        if not word:
                            continue
                        boxes.append(
                            TextBox(
                                text=word,
                                x0=round(x0 / pw, 4),
                                y0=round(y0 / ph, 4),
                                x1=round(x1 / pw, 4),
                                y1=round(y1 / ph, 4),
                            )
                        )

                if len(cleaned) < settings.ocr_min_text_chars and settings.ocr_enabled:
                    ocr_text, ocr_boxes = _run_tesseract_ocr(page, settings.ocr_languages)
                    if ocr_text:
                        cleaned = ocr_text
                        boxes = ocr_boxes
                        used_ocr = True

                if cleaned:
                    pages.append(
                        ExtractedPage(
                            page_number=idx,
                            text=cleaned,
                            boxes=boxes,
                            used_ocr=used_ocr,
                        )
                    )
    except Exception as exc:
        logger.warning("PyMuPDF extraction failed for %s (%s); trying pypdf fallback.", file_path, exc)
        pages = _extract_pypdf_fallback(file_path)

    if save_cache and pages:
        try:
            save_ocr_coordinate_cache(file_path, pages)
        except Exception as exc:
            logger.warning("Unable to persist OCR coordinate cache: %s", exc)

    return pages
