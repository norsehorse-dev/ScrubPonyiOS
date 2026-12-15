#!/usr/bin/env python3
"""
Renders ScrubPony's App Store "Header and Search Results" assets (iOS 27): one product page
header and one search results image per language, in the same look as the framed screenshots.

    python3 tools/creative_assets.py
    python3 tools/creative_assets.py --only ru zh-Hans

    in:  build/screenshots/iphone/<locale>/1_home.png and 2_results.png (raw captures)
    out: fastlane/creative/<locale>/header.png   3840 x 1646 (21:9)
         fastlane/creative/<locale>/search.png   3840 x 2560 (3:2)
         fastlane/creative/sheet.png             every image, with the safe areas outlined

Apple's safe areas, the part that is visible on every device:
    header  x 1097-2743, y 493-1154
    search  x 836-3004,  y 765-1795 (shown about 365 pt wide in search results)

All the text sits inside the safe area. The phones are decoration and may be cropped. Palette,
captions, fonts and the phone frame come from tools/frame-screenshots.py. Needs Pillow; on macOS
the text is drawn by tools/render-text.swift, like the screenshots.
"""
import argparse
import importlib.util
import os
import sys
import tempfile

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("frame_screenshots", os.path.join(HERE, "frame-screenshots.py"))
fs = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(fs)

HEADER_SIZE = (3840, 1646)
HEADER_SAFE = (1097, 493, 2743, 1154)
SEARCH_SIZE = (3840, 2560)
SEARCH_SAFE = (836, 765, 3004, 1795)
TILE_W = 384  # the search image at about the size it is shown in search results

WHITE = (255, 255, 255)
SUB = (236, 232, 250)

# Which caption and which captures each image uses.
HEADER_CAPTION, HEADER_LEFT, HEADER_RIGHT = "home", "1_home.png", "2_results.png"
SEARCH_CAPTION, SEARCH_SHOT = "results", "2_results.png"


def text_image(text, lang, weight, max_w, size, min_size, max_lines, color, align, native):
    """The wrapped text as an RGBA image max_w wide. Returns (image, font size used)."""
    if native:
        work = tempfile.mkdtemp(prefix="creative-text-")
        out = os.path.join(work, "t.png")
        job = {"text": text, "size": size, "minSize": min_size, "maxLines": max_lines,
               "weight": "bold" if weight == "bold" else "medium", "maxWidth": max_w,
               "color": [c / 255.0 for c in color] + [1], "out": out, "align": align}
        try:
            used = fs.render_native(native, [job])[0][4]
            return Image.open(out).convert("RGBA").copy(), used
        finally:
            if os.path.exists(out):
                os.unlink(out)
            os.rmdir(work)
    font, lines = fs.fit_text(text, lang, weight, max_w, size, min_size, max_lines)
    line_h = int(font.size * (1.3 if lang in fs.CJK else 1.2))
    img = Image.new("RGBA", (max_w, line_h * len(lines) + int(font.size * 0.25)), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    y = 0
    for line in lines:
        x = (max_w - font.getlength(line)) / 2 if align == "center" else 0
        draw.text((x, y), line, font=font, fill=color + (255,))
        y += line_h
    return img, font.size


def caption(title, sub, lang, max_w, max_h, sizes, max_lines, align, native, what):
    """Headline and subline that fit max_w x max_h. The headline steps down first, to its floor,
    so the subline keeps a readable size; only then does the subline give way too. sizes is
    (headline, headline floor, subline, subline floor). Returns
    (headline image, subline image, gap, headline size, subline size)."""
    head_max, head_min, sub_max, sub_min = sizes
    steps = [(h, sub_max, sub_min) for h in range(head_max, head_min - 1, -8)]
    steps += [(head_min, int(sub_min * k), int(sub_min * k)) for k in (0.92, 0.84, 0.76)]
    for head_start, sub_start, sub_floor in steps:
        head, head_size = text_image(title, lang, "bold", max_w, head_start, min(head_min, head_start),
                                     max_lines, WHITE, align, native)
        subl, sub_size = text_image(sub, lang, "regular", max_w, sub_start, sub_floor,
                                    max_lines, SUB, align, native)
        gap = int(head_size * 0.22)
        if head.height + gap + subl.height <= max_h:
            return head, subl, gap, head_size, sub_size
    sys.exit("%s text for %s does not fit its safe area; shorten the caption" % (what, lang))


def phone(canvas, shot, x, y, screen_w):
    """Draws the capture in the framer's phone frame with its top-left corner at (x, y)."""
    W = canvas.width
    bezel = max(6, int(screen_w * 0.028))
    screen_h = int(screen_w * shot.height / shot.width)
    frame_w, frame_h = screen_w + 2 * bezel, screen_h + 2 * bezel
    radius = int(frame_w * 0.085)
    shadow = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    off = int(frame_w * 0.03)
    ImageDraw.Draw(shadow).rounded_rectangle((x + off // 2, y + off, x + frame_w + off // 2, y + frame_h + off),
                                             radius=radius, fill=(0, 0, 0, 120))
    shadow = shadow.resize((W // 4, canvas.height // 4), Image.BILINEAR).filter(
        ImageFilter.GaussianBlur(max(2, frame_w // 90))).resize(canvas.size, Image.BILINEAR)
    canvas.alpha_composite(shadow)
    draw = ImageDraw.Draw(canvas)
    draw.rounded_rectangle((x, y, x + frame_w, y + frame_h), radius=radius, fill=fs.BEZEL,
                           outline=fs.BEZEL_EDGE, width=max(2, bezel // 8))
    inner = shot.resize((screen_w, screen_h), Image.LANCZOS)
    canvas.paste(inner, (x + bezel, y + bezel), fs.rounded_mask(inner.size, max(8, radius - bezel)))
    return frame_w, frame_h


def render_header(lang, left, right, native):
    W, H = HEADER_SIZE
    x0, y0, x1, y1 = HEADER_SAFE
    title, sub = fs.TEXT[lang][HEADER_CAPTION]
    canvas = fs.gradient(W, H).convert("RGBA")
    max_w = (x1 - x0) - 2 * 110
    head, subl, gap, _, _ = caption(title, sub, lang, max_w, (y1 - y0) - 40, (150, 92, 68, 50), 2,
                                    "center", native, "header")
    top = (y0 + y1 - (head.height + gap + subl.height)) // 2
    canvas.alpha_composite(head, (x0 + 110, top))
    canvas.alpha_composite(subl, (x0 + 110, top + head.height + gap))
    # A phone each side of the safe area, running off the bottom edge.
    screen_w = 700
    frame_w = screen_w + 2 * max(6, int(screen_w * 0.028))
    py = int(H * 0.16)
    phone(canvas, left, x0 - 190 - frame_w, py, screen_w)
    phone(canvas, right, x1 + 190, py, screen_w)
    return canvas.convert("RGB")


def render_search(lang, shot, native):
    W, H = SEARCH_SIZE
    x0, y0, x1, y1 = SEARCH_SAFE
    title, sub = fs.TEXT[lang][SEARCH_CAPTION]
    canvas = fs.gradient(W, H).convert("RGBA")
    # Phone on the right, a little over half of it inside the safe area so the text column keeps
    # its width. Its top sits just above the safe area, so the result summary and the save
    # buttons are what show in the small tile; the rest runs off the bottom.
    screen_w = 1040
    frame_w = screen_w + 2 * max(6, int(screen_w * 0.028))
    px = x1 - int(frame_w * 0.62)
    py = y0 - 150
    phone(canvas, shot, px, py, screen_w)
    tx = x0 + 50
    max_w = px - 120 - tx
    head, subl, gap, head_size, sub_size = caption(title, sub, lang, max_w, (y1 - y0) - 40,
                                                   (204, 132, 104, 88), 3, "left", native, "search")
    top = (y0 + y1 - (head.height + gap + subl.height)) // 2
    canvas.alpha_composite(head, (tx, top))
    canvas.alpha_composite(subl, (tx, top + head.height + gap))
    scale = TILE_W / W
    return canvas.convert("RGB"), head_size * scale, sub_size * scale


def contact_sheet(out_root, locales):
    """One row per locale: header and search with the safe areas outlined, and the search image
    at tile size. The outlines are on the sheet only."""
    row_h, gap, pad, label_w = 300, 16, 28, 120
    hw = round(row_h * HEADER_SIZE[0] / HEADER_SIZE[1])
    sw = round(row_h * SEARCH_SIZE[0] / SEARCH_SIZE[1])
    th = round(TILE_W * SEARCH_SIZE[1] / SEARCH_SIZE[0])
    sheet = Image.new("RGB", (pad * 2 + label_w + hw + sw + TILE_W + 2 * gap,
                              pad * 2 + len(locales) * (row_h + gap) - gap), (16, 14, 22))
    draw = ImageDraw.Draw(sheet)
    font = fs.load_font("en", "regular", 22)
    for r, locale in enumerate(locales):
        y = pad + r * (row_h + gap)
        draw.text((pad, y + 6), locale, font=font, fill=(200, 195, 215))
        x = pad + label_w
        for name, cw, ch, size, safe in (("header.png", hw, row_h, HEADER_SIZE, HEADER_SAFE),
                                         ("search.png", sw, row_h, SEARCH_SIZE, SEARCH_SAFE),
                                         ("search.png", TILE_W, th, SEARCH_SIZE, None)):
            im = Image.open(os.path.join(out_root, locale, name)).resize((cw, ch), Image.LANCZOS)
            if safe:
                k = cw / size[0]
                ImageDraw.Draw(im).rectangle([int(v * k) for v in safe], outline=(246, 117, 41), width=1)
            sheet.paste(im, (x, y))
            x += cw + gap
    path = os.path.join(out_root, "sheet.png")
    sheet.save(path, "PNG")
    return path


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--raw", help="raw capture root (default: build/screenshots)")
    ap.add_argument("--out", help="output root (default: fastlane/creative)")
    ap.add_argument("--only", nargs="+", metavar="LANG", help="only these languages (app code or store locale)")
    ap.add_argument("--pillow-text", action="store_true", help="draw text with Pillow even on macOS")
    args = ap.parse_args()
    root = os.path.dirname(HERE)
    raw = os.path.join(args.raw or os.path.join(root, "build", "screenshots"), "iphone")
    out_root = args.out or os.path.join(root, "fastlane", "creative")
    native = None if args.pillow_text else fs.native_renderer(root)
    print("text: %s" % ("macOS text system" if native else "Pillow fonts"))

    done = []
    for locale, lang in fs.LOCALE_LANG.items():
        if args.only and lang not in args.only and locale not in args.only:
            continue
        shots = {}
        for name in {HEADER_LEFT, HEADER_RIGHT, SEARCH_SHOT}:
            path = os.path.join(raw, locale, name)
            if not os.path.exists(path):
                print("%-8s skipped, no %s" % (locale, os.path.relpath(path, root)))
                shots = None
                break
            shots[name] = Image.open(path).convert("RGB")
        if not shots:
            continue
        header = render_header(lang, shots[HEADER_LEFT], shots[HEADER_RIGHT], native)
        search, tile_head, tile_sub = render_search(lang, shots[SEARCH_SHOT], native)
        dst = os.path.join(out_root, locale)
        os.makedirs(dst, exist_ok=True)
        header.save(os.path.join(dst, "header.png"), "PNG")
        search.save(os.path.join(dst, "search.png"), "PNG")
        note = "" if tile_head >= 13 and tile_sub >= 8.5 else "  (small in the search tile, check the sheet)"
        print("%-8s header and search written; search text is %.1f / %.1f px in the tile%s"
              % (locale, tile_head, tile_sub, note))
        done.append(locale)
    if not done:
        sys.exit("nothing rendered: no iPhone captures under %s" % raw)
    print("contact sheet: %s" % contact_sheet(out_root, done))


if __name__ == "__main__":
    main()
