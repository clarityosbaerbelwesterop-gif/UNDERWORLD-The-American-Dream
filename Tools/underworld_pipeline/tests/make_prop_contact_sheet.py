#!/usr/bin/env python3
"""Compose the generated per-prop Cycles review sheets into one labelled CI contact sheet.

Inputs are `<PropId>_review.jpg` files made from the fresh production-resolution scratch builds.
The contact sheet is a review aid, not a final-resolution asset or a production-ready verdict.
"""
from __future__ import annotations

import argparse
import io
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
API_CONTACT_MAX_BYTES = 22_800  # at most 8 × 3,800-character Base64 chunks
API_GOLDBAR_MAX_BYTES = 5_700  # at most 2 × 3,800-character Base64 chunks


def _font(size: int):
    for path in (
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf",
        "/usr/share/fonts/truetype/freefont/FreeSans.ttf",
    ):
        if os.path.isfile(path):
            return ImageFont.truetype(path, size=size)
    return ImageFont.load_default()


def _save_api_jpeg(image: Image.Image, output: Path, max_size: tuple[int, int], max_bytes: int) -> tuple[int, tuple[int, int], int]:
    """Write the best available compact JPEG under the annotation-byte budget.

    GitHub's workflow-command notices expose only a small, fixed number of 4096-character
    messages. These thumbnail budgets reserve eight chunks for the contact sheet and two for
    the Gold Bar detail. If a future render is unusually complex, progressively downscale it
    rather than publishing truncated Base64 or silently omitting the Gold Bar.
    """
    qualities = (58, 54, 50, 46, 42, 38, 34, 30, 26, 22, 20)
    scales = (1.0, 0.9, 0.8, 0.7)
    for scale in scales:
        bounds = (max(1, round(max_size[0] * scale)), max(1, round(max_size[1] * scale)))
        fitted = ImageOps.contain(image.convert("RGB"), bounds, method=Image.Resampling.LANCZOS)
        for quality in qualities:
            buffer = io.BytesIO()
            fitted.save(buffer, format="JPEG", quality=quality, optimize=True, progressive=True)
            encoded = buffer.getvalue()
            if len(encoded) <= max_bytes:
                output.parent.mkdir(parents=True, exist_ok=True)
                output.write_bytes(encoded)
                return len(encoded), fitted.size, quality
    raise SystemExit(
        f"could not fit API review thumbnail under {max_bytes} bytes: {output} "
        f"(minimum tried: {bounds[0]}x{bounds[1]}, quality 20)"
    )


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

    # These smaller API copies fit the observed 10-notice / 4096-character workflow limits.
    # The full contact sheet and all per-prop renders remain in the CI artifact.
    api_sheet = output.with_name("hero_props_contact_api.jpg")
    with Image.open(output) as image:
        contact_bytes, contact_size, contact_quality = _save_api_jpeg(
            image, api_sheet, (480, 900), API_CONTACT_MAX_BYTES
        )
    gold_bar = input_dir / "SM_Prop_GoldBar_review.jpg"
    if not gold_bar.is_file():
        raise SystemExit(f"Gold Bar review sheet missing: {gold_bar}")
    with Image.open(gold_bar) as image:
        gold_path = input_dir / "SM_Prop_GoldBar_review_api.jpg"
        gold_bytes, gold_size, gold_quality = _save_api_jpeg(
            image, gold_path, (560, 390), API_GOLDBAR_MAX_BYTES
        )
    print(f"[PROP-REVIEW] contact sheet: {output} ({canvas.width}x{canvas.height}, {len(opened)} props)")
    print(
        f"[PROP-REVIEW] API thumbnails: {api_sheet} ({contact_size[0]}x{contact_size[1]}, "
        f"{contact_bytes} bytes, q{contact_quality}); {gold_path} ({gold_size[0]}x{gold_size[1]}, "
        f"{gold_bytes} bytes, q{gold_quality})"
    )


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("input_dir", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    compose(args.input_dir, args.output)


if __name__ == "__main__":
    main()
