#!/usr/bin/env python3
"""Extract one story (illustration + narration text) from the paintings PDF.

Usage:
    python3 extract_story.py --pdf "<pdf>" --image-page 4 --text-page 5 --slug spirit-and-satan

Output (into ../content/<slug>/):
    image.jpg      RGB illustration, crop marks trimmed (page render at 200dpi, margins cut)
    story.txt      TTS-ready narration: title + body, refs/lessons stripped
    meta.json      {title, sourcePages, bibleRefs}

Each story is a page pair: an illustration page (embedded 5k image) and the
following text page (title, Bible refs, drop-cap body, Lessons footer).
"""

import argparse
import io
import json
import re
from pathlib import Path

import fitz  # pymupdf
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
CONTENT = ROOT / "content"


def extract_text_parts(page):
    """Parse a story text page into title / refs / body / lessons.

    Uses layout blocks sorted top-to-bottom: everything below the "Lessons"
    heading block is the moral footer and is excluded from narration.
    """
    blocks = page.get_text("blocks")
    blocks.sort(key=lambda b: (b[1], b[0]))  # y0, x0

    # Find the "Lessons" heading's top edge; drop it and everything below.
    lessons_y = next(
        (b[1] for b in blocks if b[4].strip().lower().startswith("lessons")),
        float("inf"),
    )
    lines = []
    for b in blocks:
        if b[1] >= lessons_y:
            continue
        lines.extend(l.strip() for l in b[4].splitlines())

    body_lines = [l for l in lines if l]

    # Bible refs look like "Isaiah 14:12-20;" / "Genesis 1:26-3:6" lines.
    ref_re = re.compile(r"^[A-Z][a-zA-Z]+\s+\d+:\d")
    refs = "\n".join(l for l in body_lines if ref_re.match(l))
    body_lines = [l for l in body_lines if not ref_re.match(l)]

    # Title = first non-empty line(s) that are short; story starts at the
    # drop-cap paragraph (single leading capital or first long line).
    title = ""
    story_lines = []
    for i, l in enumerate(body_lines):
        if not l:
            continue
        if title == "" and len(l) < 40:
            title = l
            continue
        story_lines = body_lines[i:]
        break

    # Rejoin into paragraphs; the PDF wraps lines mid-sentence.
    # Lines ending in a soft hyphen (xad) are hyphenated words — rejoin
    # them without a space; everything else joins with a space.
    story = ""
    for l in story_lines:
        if not l:
            continue
        if story.endswith("­"):
            story = story[:-1] + l
        else:
            story += (" " if story else "") + l
    story = re.sub(r"\s+", " ", story).strip()
    # Fix drop-cap artifact: leading single letter + space glued weirdly.
    story = re.sub(r"^([A-Z])\s+", r"\1", story)

    return title, refs.strip(), story


def extract_image(doc, page_index, out_jpg, dpi=200):
    """Render the illustration page region, trimming the print margins/crop marks."""
    page = doc[page_index]
    zoom = dpi / 72
    pix = page.get_pixmap(matrix=fitz.Matrix(zoom, zoom), alpha=False)
    img = Image.open(io.BytesIO(pix.tobytes("png"))).convert("RGB")

    # Trim the print margins: the artwork sits inside crop marks; estimate the
    # art box as the page's drawn image bbox via page.get_image_info.
    try:
        info = page.get_image_info()
        if info:
            r = max(info, key=lambda i: i["bbox"][2] * i["bbox"][3])["bbox"]
            x0, y0, x1, y1 = [int(round(v * zoom)) for v in r]
            # small inset to drop the crop-mark strokes themselves
            inset = int(0.01 * max(x1 - x0, y1 - y0))
            img = img.crop((x0 + inset, y0 + inset, x1 - inset, y1 - inset))
    except Exception:
        pass

    img.save(out_jpg, "JPEG", quality=92)
    return img.size


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pdf", required=True)
    ap.add_argument("--image-page", type=int, required=True, help="1-based illustration page")
    ap.add_argument("--text-page", type=int, required=True, help="1-based story text page")
    ap.add_argument("--slug", required=True)
    args = ap.parse_args()

    doc = fitz.open(args.pdf)
    out_dir = CONTENT / args.slug
    out_dir.mkdir(parents=True, exist_ok=True)

    w, h = extract_image(doc, args.image_page - 1, out_dir / "image.jpg")

    page = doc[args.text_page - 1]
    title, refs, story = extract_text_parts(page)

    (out_dir / "story.txt").write_text(f"{title}.\n\n{story}\n", encoding="utf-8")
    (out_dir / "meta.json").write_text(
        json.dumps(
            {
                "title": {"en": title},
                "bibleRefs": refs,
                "sourcePages": [args.image_page, args.text_page],
                "categories": [],
            },
            indent=2,
        ),
        encoding="utf-8",
    )

    print(f"slug:      {args.slug}")
    print(f"image:     {w}x{h} -> {out_dir/'image.jpg'}")
    print(f"title:     {title}")
    print(f"bible refs:{refs or ' (none)'}")
    print(f"story:     {len(story)} chars -> {out_dir/'story.txt'}")
    print("--- preview ---")
    print(story[:600])


if __name__ == "__main__":
    main()
