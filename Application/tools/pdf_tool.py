#!/usr/bin/env python3
import argparse
import io
import os
import shutil
import sys
import uuid
from pathlib import Path


def load_fitz():
    try:
        import pymupdf as fitz
    except ImportError:
        try:
            import fitz
        except ImportError as exc:
            raise SystemExit("PyMuPDF is required. Install the missing dependency from requirements-core.txt in the selected Python interpreter.") from exc
    return fitz


def extract(input_path: Path, output_path: Path, start: int, end: int):
    if input_path.resolve(strict=False) == output_path.resolve(strict=False):
        raise SystemExit("Output path must not overwrite the input PDF.")
    fitz = load_fitz()
    doc = fitz.open(str(input_path))
    try:
        total = doc.page_count
        if total < 1:
            raise SystemExit("PDF contains no pages.")
        if start <= 0:
            start = 1
        if end <= 0:
            end = total
        if start < 1 or end < start or end > total:
            raise SystemExit(f"Invalid page range {start}-{end}; PDF has {total} pages.")
        chunks = [f"# Extracted PDF: {input_path.name}", f"# Page range: {start}-{end} of {total}"]
        for page_no in range(start, end + 1):
            page = doc.load_page(page_no - 1)
            direct = (page.get_text("text") or "").replace("\r\n", "\n").strip()
            meaningful = len("".join(direct.split()))
            text = direct
            method = "direct text extraction"
            if meaningful < 50:
                try:
                    import pytesseract
                    from PIL import Image
                    tesseract = shutil.which("tesseract") or shutil.which("tesseract.exe")
                    if tesseract:
                        pytesseract.pytesseract.tesseract_cmd = tesseract
                        pix = page.get_pixmap(matrix=fitz.Matrix(2.0, 2.0), alpha=False)
                        with Image.open(io.BytesIO(pix.tobytes("png"))) as image:
                            ocr = (pytesseract.image_to_string(image) or "").replace("\r\n", "\n").strip()
                        if len("".join(ocr.split())) > meaningful:
                            text = ocr
                            method = "Tesseract OCR"
                except Exception:
                    pass
            chunks.append(f"\n## Source PDF page {page_no}\n\n_Method: {method}_\n\n{text or '[No readable text found; OCR may require Tesseract]'}")
        output_path.parent.mkdir(parents=True, exist_ok=True)
        temp = output_path.with_name(f".sa-text-{os.getpid()}-{uuid.uuid4().hex[:8]}.tmp")
        try:
            temp.write_text("\n".join(chunks).strip() + "\n", encoding="utf-8")
            os.replace(temp, output_path)
        finally:
            try:
                temp.unlink(missing_ok=True)
            except OSError:
                pass
    finally:
        doc.close()


def make_test(output_path: Path):
    fitz = load_fitz()
    doc = fitz.open()
    try:
        p1 = doc.new_page()
        p1.insert_text((72, 72), "Street Advisory deterministic PDF test - page 1\nRealization loss can hide matter economics when price and staffing are reviewed separately.")
        p2 = doc.new_page()
        p2.insert_text((72, 72), "Street Advisory deterministic PDF test - page 2\nTEST PHRASE: LOUIS_SEES_THE_LEDGER\nLeverage is useful only when delegation preserves client value and quality.")
        output_path.parent.mkdir(parents=True, exist_ok=True)
        doc.save(str(output_path))
    finally:
        doc.close()


def main():
    p = argparse.ArgumentParser()
    sub = p.add_subparsers(dest="command", required=True)
    e = sub.add_parser("extract")
    e.add_argument("--input", required=True)
    e.add_argument("--output", required=True)
    e.add_argument("--start-page", type=int, default=1)
    e.add_argument("--end-page", type=int, default=0)
    m = sub.add_parser("make-test")
    m.add_argument("--output", required=True)
    args = p.parse_args()
    if args.command == "extract":
        extract(Path(args.input), Path(args.output), args.start_page, args.end_page)
    else:
        make_test(Path(args.output))
    return 0


if __name__ == "__main__":
    sys.exit(main())
