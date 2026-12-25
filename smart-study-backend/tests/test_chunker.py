from __future__ import annotations

import pytest

from app.services.documents.chunker import chunk_pages
from app.services.documents.pdf_extractor import ExtractedPage


def test_chunk_pages_splits_by_headings_and_preserves_heading_context():
    pages = [
        ExtractedPage(
            page_number=1,
            text=(
                "Chương 1: Giới thiệu Hệ điều hành\n"
                "Hệ điều hành quản lý tài nguyên phần cứng và cung cấp dịch vụ cho ứng dụng. "
                "Nó đóng vai trò trung gian giữa người dùng và máy tính.\n"
                "1.2 Điều kiện Coffman\n"
                "Bốn điều kiện gây deadlock gồm: loại trừ tương hỗ, giữ và chờ, không trưng dụng, và chờ vòng tròn. "
                "Mỗi điều kiện đều cần thiết để deadlock xảy ra trong thực tế."
            ),
        )
    ]

    chunks = chunk_pages(pages, chunk_size=260, chunk_overlap=40)

    assert len(chunks) == 2
    assert chunks[0].page_number == 1
    assert chunks[0].chunk_index == 0
    assert chunks[0].content.startswith("Chương 1: Giới thiệu Hệ điều hành")
    assert "Điều kiện Coffman" not in chunks[0].content

    assert chunks[1].page_number == 1
    assert chunks[1].chunk_index == 1
    assert chunks[1].content.startswith("1.2 Điều kiện Coffman")
    assert "deadlock" in chunks[1].content.lower()


def test_chunk_pages_splits_long_section_by_sentences_with_overlap():
    sentences = [
        "Câu thứ nhất giới thiệu về thuật toán tìm kiếm nhị phân trên mảng đã sắp xếp.",
        "Câu thứ hai mô tả độ phức tạp thời gian là O(log n) ở trường hợp xấu nhất.",
        "Câu thứ ba nhấn mạnh điều kiện tiên quyết là dữ liệu phải có thứ tự tăng hoặc giảm.",
        "Câu thứ tư so sánh tốc độ với tìm kiếm tuyến tính có độ phức tạp O(n).",
    ]
    pages = [
        ExtractedPage(
            page_number=3,
            text="## Tìm kiếm nhị phân\n" + " ".join(sentences),
        )
    ]

    chunks = chunk_pages(pages, chunk_size=220, chunk_overlap=95)

    assert len(chunks) >= 2
    for idx, ch in enumerate(chunks):
        assert ch.page_number == 3
        assert ch.chunk_index == idx
        assert ch.content.startswith("## Tìm kiếm nhị phân")
        assert len(ch.content) <= 220

    # Verify whole-sentence overlap exists between consecutive chunks
    first_body = chunks[0].content.splitlines()[1]
    second_body = chunks[1].content.splitlines()[1]
    assert any(s in first_body and s in second_body for s in sentences)


def test_chunk_pages_carries_heading_across_pages_and_respects_page_number():
    pages = [
        ExtractedPage(
            page_number=1,
            text="DEADLOCK PREVENTION\nNgăn chặn deadlock bằng cách phá vỡ ít nhất một điều kiện Coffman.",
        ),
        ExtractedPage(
            page_number=2,
            text="Ví dụ: cấp phát trước toàn bộ tài nguyên giúp phá vỡ điều kiện giữ và chờ.",
        ),
    ]

    chunks = chunk_pages(pages, chunk_size=300, chunk_overlap=40)

    assert len(chunks) == 2
    assert chunks[0].page_number == 1
    assert chunks[0].content.startswith("DEADLOCK PREVENTION")
    assert chunks[1].page_number == 2
    assert chunks[1].content.startswith("DEADLOCK PREVENTION")
    assert "cấp phát trước" in chunks[1].content


def test_chunk_pages_skips_empty_parent_heading_chunk_and_handles_edge_cases():
    pages = [
        ExtractedPage(
            page_number=1,
            text="Chương 2: Bộ nhớ ảo\n2.1 Phân trang\nBộ nhớ được chia thành các khung trang cố định.",
        ),
        ExtractedPage(page_number=2, text="   \n  "),
    ]

    chunks = chunk_pages(pages, chunk_size=200, chunk_overlap=20)
    assert len(chunks) == 1
    assert chunks[0].content.startswith("2.1 Phân trang")

    # Oversized unbroken string still splits safely without infinite loop
    long_word = "A" * 500
    split_long = chunk_pages(
        [ExtractedPage(page_number=4, text=long_word)],
        chunk_size=120,
        chunk_overlap=20,
    )
    assert len(split_long) >= 5
    assert all(len(c.content) <= 120 for c in split_long)

    with pytest.raises(ValueError):
        chunk_pages(pages, chunk_size=0)
