#!/usr/bin/env python3
"""Deterministic PDF inspection, structure planning, and page-range splitting."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import statistics
import sys
import uuid
from pathlib import Path


def fitz_module():
    try:
        import pymupdf as fitz
    except ImportError:
        try:
            import fitz
        except ImportError as exc:
            raise SystemExit("PyMuPDF is required. Install the missing dependency from requirements-core.txt in the selected Python interpreter.") from exc
    return fitz




def same_resolved_path(left: Path, right: Path) -> bool:
    """Compare paths without requiring the output to exist yet."""
    try:
        return left.resolve(strict=False) == right.resolve(strict=False)
    except OSError:
        return left.absolute() == right.absolute()

def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def _heading_candidates(page) -> list[str]:
    """Return bounded heading-like strings without claiming semantic certainty."""
    try:
        data = page.get_text("dict") or {}
    except Exception:
        data = {}
    spans: list[tuple[float, float, str, int]] = []
    sizes: list[float] = []
    for block in data.get("blocks", []):
        if block.get("type") != 0:
            continue
        for line in block.get("lines", []):
            for span in line.get("spans", []):
                text = " ".join(str(span.get("text", "")).split()).strip()
                if not text:
                    continue
                size = float(span.get("size", 0.0) or 0.0)
                y = float((span.get("bbox") or [0, 0, 0, 0])[1])
                flags = int(span.get("flags", 0) or 0)
                spans.append((y, size, text, flags))
                if len(text) >= 20 and size > 0:
                    sizes.append(size)
    body = statistics.median(sizes) if sizes else 10.0
    candidates: list[tuple[float, float, str]] = []
    for y, size, text, flags in spans:
        if len(text) > 180:
            continue
        boldish = bool(flags & 16)
        large = size >= body + 1.25
        short_prominent = len(text) <= 90 and size >= body + 0.5 and boldish
        if large or short_prominent:
            candidates.append((y, -size, text))
    candidates.sort()
    out: list[str] = []
    seen: set[str] = set()
    for _, _, text in candidates:
        key = text.casefold()
        if key in seen:
            continue
        seen.add(key)
        out.append(text)
        if len(out) >= 8:
            break
    if not out:
        try:
            lines = [" ".join(line.split()).strip() for line in (page.get_text("text") or "").splitlines()]
            for text in lines:
                if 3 <= len(text) <= 120 and text.casefold() not in seen:
                    seen.add(text.casefold())
                    out.append(text)
                    if len(out) >= 3:
                        break
        except Exception:
            pass
    return out


def inspect_pdf(path: Path) -> dict:
    fitz = fitz_module()
    doc = fitz.open(path)
    try:
        toc = [
            {"level": int(level), "title": str(title), "page": int(page)}
            for level, title, page, *rest in doc.get_toc(simple=True)
        ]
        pages = []
        for i, page in enumerate(doc, start=1):
            text = page.get_text("text") or ""
            meaningful_chars = len("".join(text.split()))
            pages.append(
                {
                    "pdfPage": i,
                    "textChars": len(text),
                    # Scanned/image-heavy pages may later produce substantially more OCR text
                    # than direct extraction reports. Use a conservative planning floor so
                    # technical continuation chunks are sized before the model prompt is built.
                    "planningChars": max(len(text), 4000 if meaningful_chars < 50 else len(text)),
                    "meaningfulChars": meaningful_chars,
                    "headingCandidates": _heading_candidates(page),
                }
            )
        return {"path": str(path), "sha256": sha256(path), "pageCount": doc.page_count, "toc": toc, "pages": pages}
    finally:
        doc.close()


def auto_plan(path: Path, inspection: dict | None = None) -> dict:
    info = inspection if inspection is not None else inspect_pdf(path)
    if str(info.get("sha256", "")).lower() != sha256(path).lower():
        raise SystemExit("Provided inspection does not match the input PDF SHA-256")
    page_count = int(info["pageCount"])

    toc = [row for row in info["toc"] if 1 <= int(row["page"]) <= page_count]
    candidates = [row for row in toc if int(row["level"]) == 1]
    if len(candidates) < 2:
        candidates = [row for row in toc if int(row["level"]) <= 2]
    sections = []
    starts: list[tuple[int, str]] = []
    for row in candidates:
        page = int(row["page"])
        if not starts or page > starts[-1][0]:
            starts.append((page, str(row["title"]).strip() or f"Section starting page {page}"))
    # Extremely dense bookmark trees are often navigation fragments/subheadings rather
    # than a usable chapter plan. Fail over to Caine semantic planning instead of
    # silently turning every bookmark into an independent learning unit.
    bookmark_limit = max(40, page_count // 3)
    credible_bookmarks = 2 <= len(starts) <= bookmark_limit
    if credible_bookmarks:
        if starts[0][0] > 1:
            sections.append(
                {
                    "title": "Front matter / preface",
                    "startPdfPage": 1,
                    "endPdfPage": starts[0][0] - 1,
                    "studyDepth": "reference",
                }
            )
        for index, (start, title) in enumerate(starts):
            end = starts[index + 1][0] - 1 if index + 1 < len(starts) else page_count
            if end >= start:
                sections.append(
                    {"title": title, "startPdfPage": start, "endPdfPage": end, "studyDepth": "deep"}
                )
        method = "bookmarks"
    else:
        # These ranges are deliberately NOT approved for automatic study. They exist
        # only so a caller has a complete provisional coverage map to hand to Caine.
        chunk = 15
        for start in range(1, page_count + 1, chunk):
            end = min(page_count, start + chunk - 1)
            sections.append(
                {
                    "title": f"Proposed pages {start}-{end}",
                    "startPdfPage": start,
                    "endPdfPage": end,
                    "studyDepth": "deep",
                    "needsSemanticReview": True,
                }
            )
        method = "fixed-range-needs-semantic-review"
    return {
        "schemaVersion": 1,
        "sourceSha256": info["sha256"],
        "sourcePageCount": page_count,
        "planningMethod": method,
        "curatedMatch": False,
        "sections": sections,
    }


def split_pdf(path: Path, output: Path, start: int, end: int) -> None:
    fitz = fitz_module()
    src = fitz.open(path)
    temp: Path | None = None
    try:
        if start < 1 or end < start or end > src.page_count:
            raise SystemExit(f"Invalid page range {start}-{end}; source has {src.page_count} pages")
        expected_pages = end - start + 1
        dst = fitz.open()
        try:
            dst.insert_pdf(src, from_page=start - 1, to_page=end - 1)
            output.parent.mkdir(parents=True, exist_ok=True)
            temp = output.with_name(f".sa-pdf-{os.getpid()}-{uuid.uuid4().hex[:8]}.tmp.pdf")
            dst.save(str(temp))
        finally:
            dst.close()
        # Never promote an incomplete section. Reopening catches truncated/invalid
        # writes before the stable section.pdf name becomes visible to PowerShell.
        verify = fitz.open(str(temp))
        try:
            if verify.page_count != expected_pages:
                raise SystemExit(
                    f"Split verification failed: expected {expected_pages} pages, got {verify.page_count}"
                )
        finally:
            verify.close()
        os.replace(temp, output)
        temp = None
    finally:
        src.close()
        if temp is not None:
            try:
                temp.unlink(missing_ok=True)
            except OSError:
                pass


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    inspect_cmd = sub.add_parser("inspect")
    inspect_cmd.add_argument("input", type=Path)
    inspect_cmd.add_argument("--output", type=Path, required=True)
    plan_cmd = sub.add_parser("auto-plan")
    plan_cmd.add_argument("input", type=Path)
    plan_cmd.add_argument("--inspection", type=Path, help="reuse a previously generated inspect JSON file")
    plan_cmd.add_argument("--output", type=Path, required=True)
    split_cmd = sub.add_parser("split")
    split_cmd.add_argument("input", type=Path)
    split_cmd.add_argument("--start-page", type=int, required=True)
    split_cmd.add_argument("--end-page", type=int, required=True)
    split_cmd.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    if not args.input.is_file():
        print(f"ERROR: input file not found: {args.input}", file=sys.stderr)
        return 2
    if same_resolved_path(args.input, args.output):
        print("ERROR: output path must not overwrite the input PDF", file=sys.stderr)
        return 2
    if args.command == "split":
        split_pdf(args.input, args.output, args.start_page, args.end_page)
        print(args.output)
    else:
        if args.command == "inspect":
            data = inspect_pdf(args.input)
        else:
            inspection = None
            if args.inspection is not None:
                try:
                    inspection = json.loads(args.inspection.read_text(encoding="utf-8"))
                except (OSError, json.JSONDecodeError) as exc:
                    raise SystemExit(f"Inspection JSON is unreadable: {args.inspection}: {exc}") from exc
            data = auto_plan(args.input, inspection=inspection)
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print(args.output)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
