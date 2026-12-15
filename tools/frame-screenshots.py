#!/usr/bin/env python3
"""
Turns raw app captures into framed App Store screenshots: brand gradient, a localized headline
and subline, and the capture inside a phone (or tablet) frame.

    python3 tools/frame-screenshots.py
    python3 tools/frame-screenshots.py --only ru zh-Hans

Reads build/screenshots/<device>/<locale>/<n>_<screen>.png (device: iphone, ipad, duo-outer,
duo-inner) and writes fastlane/screenshots/<locale>/<device>-<n>_<screen>.png at the capture's
size, which is what deliver expects for each display class. The iPhone Duo's inner capture is
turned upright if needed and brought to exactly 2853 x 2007 first.

Needs Pillow. On macOS the text is rendered by tools/render-text.swift (compiled once into
build/) with the system font and the system text engine, so every script is shaped and wrapped
correctly with no font setup. Elsewhere, or with --pillow-text, Pillow draws the text with the
fonts in FONTS.
"""
import argparse
import glob
import json
import os
import re
import subprocess
import sys
import tempfile

from PIL import Image, ImageDraw, ImageFilter, ImageFont

# Brand gradient: ScrubPony lavender down to a deep plum, from the app's Palette (App/Theme.swift:
# accent A878E6, accentDeep 7A56A8), so the near-black app screens stand out against it.
GRAD_TOP = (0x8E, 0x62, 0xD2)
GRAD_BOTTOM = (0x2A, 0x1A, 0x4C)
BEZEL = (0x0B, 0x0A, 0x0F)
BEZEL_EDGE = (0x4A, 0x40, 0x62)

# Screen order is the store order. Keys match the capture file names (<n>_<screen>.png).
SCREENS = ["home", "results", "settings", "onboarding"]

# headline, subline per language and screen. Keep headlines to two short lines.
TEXT = {
    "en": {
        "home": ("Keep the photo. Lose the metadata.", "GPS, timestamps and device info come out. The pixels stay."),
        "results": ("A clean copy of every photo", "Save it or share it. Your originals are never changed."),
        "settings": ("You decide how strict", "Keep the orientation, or drop the colour profile too."),
        "onboarding": ("In your language", "Pick it at first launch. Switch in the app at any time."),
    },
    "de": {
        "home": ("Das Foto behalten. Die Metadaten loswerden.", "GPS, Zeitstempel und Geräteinfos werden entfernt. Die Pixel bleiben."),
        "results": ("Eine saubere Kopie von jedem Foto", "Sichern oder teilen. Deine Originale bleiben unverändert."),
        "settings": ("Du bestimmst, wie streng", "Ausrichtung behalten oder auch das Farbprofil entfernen."),
        "onboarding": ("In deiner Sprache", "Beim ersten Start wählen, jederzeit in der App wechseln."),
    },
    "es": {
        "home": ("Conserva la foto. Deshazte de los metadatos.", "Se quitan el GPS, las fechas y los datos del dispositivo. Los píxeles se quedan."),
        "results": ("Una copia limpia de cada foto", "Guárdala o compártela. Tus originales nunca cambian."),
        "settings": ("Tú decides el nivel de rigor", "Conserva la orientación o elimina también el perfil de color."),
        "onboarding": ("En tu idioma", "Elígelo al empezar y cámbialo en la app cuando quieras."),
    },
    "fr": {
        "home": ("Gardez la photo. Effacez les métadonnées.", "GPS, horodatages et infos de l'appareil disparaissent. Les pixels restent."),
        "results": ("Une copie propre de chaque photo", "Enregistrez-la ou partagez-la. Vos originaux ne changent jamais."),
        "settings": ("Vous choisissez le niveau de rigueur", "Gardez l'orientation, ou retirez aussi le profil de couleur."),
        "onboarding": ("Dans votre langue", "Choisissez-la au premier lancement, changez-la dans l'app à tout moment."),
    },
    "ja": {
        "home": ("写真はそのまま。メタデータは消す。", "GPS、タイムスタンプ、デバイス情報を削除。ピクセルはそのまま。"),
        "results": ("すべての写真にクリーンなコピーを", "保存も共有も自由。元の写真は変更されません。"),
        "settings": ("どこまで消すかは自分で決める", "向きを保持するか、カラープロファイルも削除するか。"),
        "onboarding": ("あなたの言語で", "初回起動時に選択。アプリ内でいつでも切り替えられます。"),
    },
    "pt-BR": {
        "home": ("Mantenha a foto. Descarte os metadados.", "GPS, datas e dados do aparelho saem. Os pixels ficam."),
        "results": ("Uma cópia limpa de cada foto", "Salve ou compartilhe. Seus originais nunca mudam."),
        "settings": ("Você decide o rigor", "Mantenha a orientação ou remova também o perfil de cor."),
        "onboarding": ("No seu idioma", "Escolha ao abrir pela primeira vez e troque no app quando quiser."),
    },
    "ru": {
        "home": ("Фото остаётся. Метаданные уходят.", "GPS, время съёмки и данные об устройстве удаляются. Пиксели остаются."),
        "results": ("Чистая копия каждого фото", "Сохраните её или поделитесь. Оригиналы не меняются."),
        "settings": ("Вы решаете, насколько строго", "Сохраните ориентацию или удалите ещё и цветовой профиль."),
        "onboarding": ("На вашем языке", "Выберите при первом запуске и меняйте в приложении в любой момент."),
    },
    "zh-Hans": {
        "home": ("留下照片，去掉元数据。", "GPS、时间戳和设备信息都会移除。像素保持不变。"),
        "results": ("每张照片都有一份干净副本", "保存或分享。原始照片绝不会被更改。"),
        "settings": ("严格程度由你决定", "保留方向，或连颜色配置文件一并移除。"),
        "onboarding": ("用你的语言", "首次启动时选择，可随时在 App 内切换。"),
    },
}

# Store locale folder -> text language.
LOCALE_LANG = {
    "en-US": "en", "de-DE": "de", "es-ES": "es", "fr-FR": "fr",
    "ja": "ja", "pt-BR": "pt-BR", "ru": "ru", "zh-Hans": "zh-Hans",
}

# Font candidates per script, in order of preference: (path, style name within a .ttc or None).
# macOS system fonts first, then common Linux ones for a quick check of the layout elsewhere.
# The Latin faces cover Cyrillic too.
FONTS = {
    "latin": {
        "bold": [
            ("/System/Library/Fonts/Avenir Next.ttc", "Bold"),
            ("/System/Library/Fonts/HelveticaNeue.ttc", "Bold"),
            ("/System/Library/Fonts/Supplemental/Arial Bold.ttf", None),
            ("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", None),
        ],
        "regular": [
            ("/System/Library/Fonts/Avenir Next.ttc", "Medium"),
            ("/System/Library/Fonts/HelveticaNeue.ttc", "Medium"),
            ("/System/Library/Fonts/Supplemental/Arial.ttf", None),
            ("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", None),
        ],
    },
    "zh-Hans": {
        "bold": [
            ("/System/Library/Fonts/PingFang.ttc", "Semibold"),
            ("/System/Library/Fonts/Hiragino Sans GB.ttc", "W6"),
            ("/System/Library/Fonts/Supplemental/Arial Unicode.ttf", None),
            ("/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc", "Noto Sans CJK SC"),
        ],
        "regular": [
            ("/System/Library/Fonts/PingFang.ttc", "Regular"),
            ("/System/Library/Fonts/Hiragino Sans GB.ttc", "W3"),
            ("/System/Library/Fonts/Supplemental/Arial Unicode.ttf", None),
            ("/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc", "Noto Sans CJK SC"),
        ],
    },
    "ja": {
        "bold": [
            ("/System/Library/Fonts/ヒラギノ角ゴシック W7.ttc", None),
            ("/System/Library/Fonts/ヒラギノ角ゴシック W6.ttc", None),
            ("/System/Library/Fonts/Hiragino Sans GB.ttc", "W6"),
            ("/System/Library/Fonts/Supplemental/Arial Unicode.ttf", None),
            ("/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc", "Noto Sans CJK JP"),
        ],
        "regular": [
            ("/System/Library/Fonts/ヒラギノ角ゴシック W4.ttc", None),
            ("/System/Library/Fonts/ヒラギノ角ゴシック W3.ttc", None),
            ("/System/Library/Fonts/Hiragino Sans GB.ttc", "W3"),
            ("/System/Library/Fonts/Supplemental/Arial Unicode.ttf", None),
            ("/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc", "Noto Sans CJK JP"),
        ],
    },
}

# Languages written without spaces: wrapped by character, with taller lines.
CJK = ("ja", "zh-Hans")

_font_cache = {}

# Native (macOS) text rendering, see tools/render-text.swift. Set up by native_renderer().
_native = None


def native_renderer(root):
    """Path of the compiled helper, built on first use; None where it can't be built."""
    global _native
    if _native is not None:
        return _native or None
    source = os.path.join(root, "tools", "render-text.swift")
    if sys.platform != "darwin" or not os.path.exists(source):
        _native = False
        return None
    binary = os.path.join(root, "build", "render-text")
    if not os.path.exists(binary) or os.path.getmtime(binary) < os.path.getmtime(source):
        os.makedirs(os.path.dirname(binary), exist_ok=True)
        print("compiling tools/render-text.swift")
        result = subprocess.run(["swiftc", "-O", source, "-o", binary], capture_output=True, text=True)
        if result.returncode != 0:
            sys.exit("swiftc failed:\n" + result.stderr)
    _native = binary
    return binary


def render_native(binary, jobs):
    """Run the helper on a list of jobs; returns [(path, width, height, lines, size)]."""
    with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False) as handle:
        json.dump(jobs, handle)
        jobs_path = handle.name
    try:
        result = subprocess.run([binary, jobs_path], capture_output=True, text=True)
    finally:
        os.unlink(jobs_path)
    if result.returncode != 0:
        sys.exit("render-text failed:\n" + result.stderr)
    out = []
    for line in result.stdout.strip().splitlines():
        path, width, height, lines, size = line.rsplit(" ", 4)
        out.append((path, int(width), int(height), int(lines), int(size)))
    return out


def load_font(lang, weight, size):
    script = lang if lang in CJK else "latin"
    key = (script, weight, size)
    if key in _font_cache:
        return _font_cache[key]
    for path, style in FONTS[script][weight]:
        if not os.path.exists(path):
            continue
        if style is None:
            font = ImageFont.truetype(path, size)
        else:
            font = ttc_style(path, style, size)
            if font is None:
                continue
        _font_cache[key] = font
        return font
    sys.exit("no usable %s %s font found; add one to FONTS" % (script, weight))


def ttc_style(path, style, size):
    """The face in a .ttc whose family or style name contains `style`."""
    for index in range(0, 40):
        try:
            font = ImageFont.truetype(path, size, index=index)
        except (OSError, ValueError):
            break
        family, face = font.getname()
        if style.lower() == face.lower() or style.lower() in family.lower():
            return font
    return None


def wrap(text, font, max_width, lang):
    """Greedy wrap by words; Japanese and Chinese (no spaces) wrap by character."""
    if lang in CJK:
        units = list(text)
        joiner = ""
    else:
        units = text.split(" ")
        joiner = " "
    no_start = "、。，．）」』】！？ー"
    lines, current = [], ""
    for unit in units:
        candidate = unit if not current else current + joiner + unit
        if font.getlength(candidate) <= max_width or not current or (lang in CJK and unit in no_start):
            current = candidate
        else:
            lines.append(current)
            current = unit
    if current:
        lines.append(current)
    return lines


def fit_text(text, lang, weight, max_width, start_size, min_size, max_lines):
    size = start_size
    while True:
        font = load_font(lang, weight, size)
        lines = wrap(text, font, max_width, lang)
        if len(lines) <= max_lines or size <= min_size:
            return font, lines
        size -= 2


def gradient(w, h):
    """Diagonal lavender-to-plum gradient with a soft highlight, rendered small and upscaled."""
    sw, sh = 108, max(1, int(108 * h / w))
    px = []
    for y in range(sh):
        for x in range(sw):
            t = (x / (sw - 1) * 0.55 + y / (sh - 1) * 0.45)
            t = min(1.0, max(0.0, t))
            r = GRAD_TOP[0] + (GRAD_BOTTOM[0] - GRAD_TOP[0]) * t
            g = GRAD_TOP[1] + (GRAD_BOTTOM[1] - GRAD_TOP[1]) * t
            b = GRAD_TOP[2] + (GRAD_BOTTOM[2] - GRAD_TOP[2]) * t
            # A light lift toward the top-left so the headline area breathes.
            lift = max(0.0, 0.14 - 0.14 * ((x / sw) ** 2 + (y / sh) ** 2) ** 0.5)
            px.append((int(r + (255 - r) * lift), int(g + (255 - g) * lift), int(b + (255 - b) * lift)))
    small = Image.new("RGB", (sw, sh))
    small.putdata(px)
    return small.resize((w, h), Image.BICUBIC)


def rounded_mask(size, radius):
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, size[0] - 1, size[1] - 1), radius=radius, fill=255)
    return mask


def draw_text_pillow(canvas, lang, headline, sub, margin, text_w, scale, y):
    """Headline and subline with Pillow's own fonts. Returns the y below the text."""
    draw = ImageDraw.Draw(canvas)
    head_font, head_lines = fit_text(headline, lang, "bold", text_w, int(74 * scale), int(52 * scale), 2)
    sub_font, sub_lines = fit_text(sub, lang, "regular", text_w, int(38 * scale), int(31 * scale), 1)
    if len(sub_lines) > 1:
        sub_font, sub_lines = fit_text(sub, lang, "regular", text_w, int(36 * scale), int(30 * scale), 2)
    head_lh = int(head_font.size * (1.3 if lang in CJK else 1.18))
    sub_lh = int(sub_font.size * 1.35)
    for line in head_lines:
        draw.text((margin, y), line, font=head_font, fill=(255, 255, 255))
        y += head_lh
    y += int(12 * scale)
    for line in sub_lines:
        draw.text((margin, y), line, font=sub_font, fill=(236, 240, 255))
        y += sub_lh
    return y


def draw_text_native(canvas, binary, headline, sub, margin, text_w, scale, y):
    """Headline and subline rendered by the macOS text system. Returns the y below the text."""
    work = tempfile.mkdtemp(prefix="frame-text-")
    head_png = os.path.join(work, "head.png")
    sub_png = os.path.join(work, "sub.png")
    jobs = [
        {"text": headline, "size": int(74 * scale), "minSize": int(52 * scale), "maxLines": 2,
         "weight": "bold", "maxWidth": text_w, "color": [1, 1, 1, 1], "out": head_png},
        {"text": sub, "size": int(38 * scale), "minSize": int(31 * scale), "maxLines": 2,
         "weight": "medium", "maxWidth": text_w, "color": [0.925, 0.94, 1, 1], "out": sub_png},
    ]
    try:
        render_native(binary, jobs)
        head = Image.open(head_png).convert("RGBA")
        canvas.paste(head, (margin, y), head)
        y += head.height + int(6 * scale)
        subline = Image.open(sub_png).convert("RGBA")
        canvas.paste(subline, (margin, y), subline)
        y += subline.height
    finally:
        for path in (head_png, sub_png):
            if os.path.exists(path):
                os.unlink(path)
        os.rmdir(work)
    return y


# iPhone Duo App Store sizes. The inner capture arrives a pixel short each way.
DUO_OUTER = (1398, 2034)
DUO_INNER = (2853, 2007)


def frame_one(raw_path, out_path, lang, screen, tablet, native, kind=None):
    shot = Image.open(raw_path).convert("RGB")
    if kind == "duo-inner":
        if shot.height > shot.width:
            shot = shot.rotate(-90, expand=True)
        if shot.size != DUO_INNER:
            shot = shot.resize(DUO_INNER, Image.LANCZOS)
    elif kind == "duo-outer" and shot.size != DUO_OUTER:
        sys.exit("%s is %dx%d, not %dx%d: capture the outer set with the Duo folded" % ((raw_path,) + shot.size + DUO_OUTER))
    W, H = shot.size
    canvas = gradient(W, H).convert("RGBA")

    margin = int(W * 0.075)
    text_w = W - 2 * margin
    headline, sub = TEXT[lang][screen]

    landscape = W > H
    if landscape:
        return frame_landscape(canvas, shot, out_path, lang, headline, sub, native, kind)

    # Type scale from the canvas width; tablets get relatively smaller type.
    scale = W / 1080.0 * (0.72 if tablet else 1.0)
    y = int(H * 0.055)
    if native:
        y = draw_text_native(canvas, native, headline, sub, margin, text_w, scale, y)
    else:
        y = draw_text_pillow(canvas, lang, headline, sub, margin, text_w, scale, y)
    # The frame starts at the same height on every screen of a set, lower only if the text needs it.
    text_bottom = max(y + int(H * 0.03), int(H * (0.19 if tablet else 0.225)))

    # Device frame: fills the width below the text and runs off the bottom edge.
    bezel = int(W * (0.016 if tablet else 0.022))
    frame_w = int(W * (0.86 if tablet else 0.80))
    screen_w = frame_w - 2 * bezel
    screen_h = int(screen_w * H / W)
    frame_h = screen_h + 2 * bezel
    fx = (W - frame_w) // 2
    fy = text_bottom
    radius = int(frame_w * (0.045 if tablet else 0.085))
    if kind == "duo-outer":
        # The closed Duo is shorter and squarer than a phone, with tighter corners.
        radius = int(frame_w * 0.07)

    # Soft shadow under the frame.
    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.rounded_rectangle((fx + int(W * 0.01), fy + int(W * 0.03), fx + frame_w + int(W * 0.01), fy + frame_h + int(W * 0.03)),
                         radius=radius, fill=(0, 0, 0, 110))
    shadow = shadow.filter(ImageFilter.GaussianBlur(int(W * 0.035)))
    canvas = Image.alpha_composite(canvas, shadow)
    draw = ImageDraw.Draw(canvas)

    draw.rounded_rectangle((fx, fy, fx + frame_w, fy + frame_h), radius=radius, fill=BEZEL, outline=BEZEL_EDGE, width=max(2, bezel // 8))
    inner = shot.resize((screen_w, screen_h), Image.LANCZOS)
    inner_mask = rounded_mask(inner.size, max(8, radius - bezel))
    canvas.paste(inner, (fx + bezel, fy + bezel), inner_mask)

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    canvas.convert("RGB").save(out_path, "PNG", optimize=True)
    return (W, H)


def frame_landscape(canvas, shot, out_path, lang, headline, sub, native, kind=None):
    """Landscape tablets and the open iPhone Duo: text in a left column, the device frame on the
    right, both centred."""
    W, H = shot.size
    margin = int(W * 0.05)
    col_w = int(W * 0.35)
    scale = W / 1080.0 * 0.6

    # Render the text once to measure it, then place it vertically centred.
    probe = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    if native:
        text_h = draw_text_native(probe, native, headline, sub, 0, col_w, scale, 0)
    else:
        text_h = draw_text_pillow(probe, lang, headline, sub, 0, col_w, scale, 0)
    y = max(margin, (H - text_h) // 2)
    if native:
        draw_text_native(canvas, native, headline, sub, margin, col_w, scale, y)
    else:
        draw_text_pillow(canvas, lang, headline, sub, margin, col_w, scale, y)

    bezel = int(W * 0.012)
    radius = int(W * 0.03)
    if kind == "duo-inner":
        # The open Duo has a thinner border and smaller corners than a tablet.
        bezel = int(W * 0.009)
        radius = int(W * 0.022)
    frame_w = int(W * 0.60)
    if kind == "duo-inner":
        # Keep the whole device on the canvas, with the same margin on the right as on the left.
        frame_w = int(W * 0.53)
    screen_w = frame_w - 2 * bezel
    screen_h = int(screen_w * H / W)
    frame_h = screen_h + 2 * bezel
    fx = int(W * 0.42)
    fy = (H - frame_h) // 2

    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle(
        (fx + int(W * 0.006), fy + int(W * 0.014), fx + frame_w + int(W * 0.006), fy + frame_h + int(W * 0.014)),
        radius=radius, fill=(0, 0, 0, 110))
    shadow = shadow.filter(ImageFilter.GaussianBlur(int(W * 0.02)))
    canvas = Image.alpha_composite(canvas, shadow)
    draw = ImageDraw.Draw(canvas)
    draw.rounded_rectangle((fx, fy, fx + frame_w, fy + frame_h), radius=radius, fill=BEZEL, outline=BEZEL_EDGE, width=max(2, bezel // 6))
    inner = shot.resize((screen_w, screen_h), Image.LANCZOS)
    canvas.paste(inner, (fx + bezel, fy + bezel), rounded_mask(inner.size, max(8, radius - bezel)))

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    canvas.convert("RGB").save(out_path, "PNG", optimize=True)
    return (W, H)


def captures(folder):
    """(n, screen, path) for every <n>_<screen>.png in folder, in store order."""
    found = []
    for path in glob.glob(os.path.join(folder, "*.png")):
        m = re.match(r"(\d+)_([a-z]+)\.png$", os.path.basename(path))
        if m and m.group(2) in SCREENS:
            found.append((int(m.group(1)), m.group(2), path))
    return sorted(found)


def run_ios(raw_root, out_root, native, only):
    done = 0
    for device in ("iphone", "ipad", "duo-outer", "duo-inner"):
        device_root = os.path.join(raw_root, device)
        if not os.path.isdir(device_root):
            continue
        for locale in sorted(os.listdir(device_root)):
            folder = os.path.join(device_root, locale)
            if not os.path.isdir(folder) or locale not in LOCALE_LANG:
                continue
            lang = LOCALE_LANG[locale]
            if only and lang not in only and locale not in only:
                continue
            for n, screen, path in captures(folder):
                out = os.path.join(out_root, locale, "%s-%d_%s.png" % (device, n, screen))
                size = frame_one(path, out, lang, screen, tablet=(device == "ipad"), native=native,
                                 kind=device if device.startswith("duo-") else None)
                print("%s/%s-%d_%s.png (%dx%d)" % (locale, device, n, screen, size[0], size[1]))
                done += 1
    return done


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--raw", help="raw capture root (default: build/screenshots)")
    ap.add_argument("--out", help="output root (default: fastlane/screenshots)")
    ap.add_argument("--only", nargs="+", metavar="LANG", help="frame only these languages (app code or store locale)")
    ap.add_argument("--pillow-text", action="store_true", help="draw text with Pillow even on macOS")
    args = ap.parse_args()
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    raw = args.raw or os.path.join(root, "build", "screenshots")
    native = None if args.pillow_text else native_renderer(root)
    print("text: %s" % ("macOS text system" if native else "Pillow fonts"))
    out = args.out or os.path.join(root, "fastlane", "screenshots")
    done = run_ios(raw, out, native, args.only)
    if done == 0:
        sys.exit("no captures found under %s" % raw)
    print("framed %d screenshots into %s" % (done, out))


if __name__ == "__main__":
    main()
