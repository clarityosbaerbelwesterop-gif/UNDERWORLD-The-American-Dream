#!/usr/bin/env python3
"""Compose the generated per-prop Cycles review sheets into one labelled CI contact sheet.

Inputs are `<PropId>_review.jpg` files made from the fresh production-resolution scratch builds.
The contact sheet is a review aid, not a final-resolution asset or a production-ready verdict.
"""
from __future__ import annotations

import argparse
import math
import os
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, ImageOps

EXPECTED_PROPS = 21
COLUMNS = 3
CELL_WIDTH = 420
LABEL_HEIGHT = 28
PADDING = 10
HEADER_HEIGHT = 48
BACKGROUND = (28, 29, 32)


def _font(size: int):
    for path in (
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf",
        "/usr/share/fonts/truetype/freefont/FreeSans.ttf",
    ):
        if os.path.isfile(path):
            return ImageFont.truetype(path, size=size)
    return ImageFont.load_default()


def compose(input_dir: Path, output: Path) -> None:
    files = sorted(input_dir.glob("SM_*_review.jpg"))
    if len(files) != EXPECTED_PROPS:
        raise SystemExit(f"expected {EXPECTED_PROPS} prop review sheets, found {len(files)} in {input_dir}")

    opened = []
    for path in files:
        try:
            with Image.open(path) as image:
                image.verify()
            image = Image.open(path).convert("RGB")
        except Exception as exc:
            raise SystemExit(f"invalid review image {path}: {exc}") from exc
        opened.append((path.stem.removesuffix("_review"), image))

    rows = math.ceil(len(opened) / COLUMNS)
    inner_width = CELL_WIDTH - 2 * PADDING
    inner_height = round(inner_width * 0.70)
    cell_height = LABEL_HEIGHT + inner_height + PADDING
    canvas = Image.new(
        "RGB",
        (COLUMNS * CELL_WIDTH, HEADER_HEIGHT + rows * cell_height),
        BACKGROUND,
    )
    draw = ImageDraw.Draw(canvas)
    draw.text((PADDING, 14), "T-PROP-02 · 21 production-resolution Hero-Bake reviews", font=_font(20), fill=(245, 245, 245))
    draw.text((PADDING, 34), "Four Cycles CPU angles per prop · 384 px · 16 samples · review aid only", font=_font(12), fill=(185, 188, 195))

    for index, (name, image) in enumerate(opened):
        col, row = index % COLUMNS, index // COLUMNS
        x = col * CELL_WIDTH + PADDING
        y = HEADER_HEIGHT + row * cell_height
        draw.text((x, y), name, font=_font(13), fill=(238, 238, 238))
        fitted = ImageOps.contain(image, (inner_width, inner_height), method=Image.Resampling.LANCZOS)
        tile = Image.new("RGB", (inner_width, inner_height), (42, 43, 46))
        tile.paste(fitted, ((inner_width - fitted.width) // 2, (inner_height - fitted.height) // 2))
        canvas.paste(tile, (x, y + LABEL_HEIGHT))

    output.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(output, format="JPEG", quality=58, optimize=True, progressive=True)

    # Smaller API copies keep the annotation fallback below GitHub's per-check annotation cap.
    api_sheet = output.with_name("hero_props_contact_api.jpg")
    api_image = ImageOps.contain(canvas, (840, 1600), method=Image.Resampling.LANCZOS)
    api_image.save(api_sheet, format="JPEG", quality=52, optimize=True, progressive=True)
    gold_bar = input_dir / "SM_Prop_GoldBar_review.jpg"
    if not gold_bar.is_file():
        raise SystemExit(f"Gold Bar review sheet missing: {gold_bar}")
    with Image.open(gold_bar) as image:
        gold_api = ImageOps.contain(image.convert("RGB"), (640, 445), method=Image.Resampling.LANCZOS)
        gold_api.save(input_dir / "SM_Prop_GoldBar_review_api.jpg", format="JPEG", quality=58, optimize=True, progressive=True)
    print(f"[PROP-REVIEW] contact sheet: {output} ({canvas.width}x{canvas.height}, {len(opened)} props)")
    print(f"[PROP-REVIEW] API thumbnails: {api_sheet}, {input_dir / 'SM_Prop_GoldBar_review_api.jpg'}")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("input_dir", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    compose(args.input_dir, args.output)


if __name__ == "__main__":
    main()
