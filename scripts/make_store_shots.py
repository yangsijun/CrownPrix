#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.10"
# dependencies = ["pillow", "numpy"]
# ///
"""Compose the App Store images into store/shots/ from store/captures/raw/.

One race track runs behind the whole set, so neighbouring screenshots join up
on the product page. Devices are Apple's own bezels (store/bezels/).

  make_store_shots.py [--only race,board] [--target iphone65]
"""

import argparse
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
STORE = ROOT / "store"
RAW = STORE / "captures/raw"
sys.path.insert(0, str(ROOT / "screenshots"))
from frame import cover, screen_hole  # noqa: E402

TARGETS = {"iphone65": (1284, 2778), "iphoneDuo": (2007, 2853)}
BANNERS = {"header": (3840, 1646), "searchResult": (3840, 2560)}
BEZELS = {"watch": "watch-46mm.png", "iphone65": "iphone-18-pro.png", "iphoneDuo": "iphone-duo-inner.png"}

RED, WHITE = "#FF2D20", "#FFFFFF"
GROUND, ROAD, KERB_RED, KERB_WHITE = (14, 14, 16), (44, 44, 48), (225, 6, 0), (240, 240, 240)

# capture, device, {locale: (headline, subhead)}
SLIDES = [
    ("race", "watch", {"en-US": ("Steer with the Crown.", "Real racing on your wrist"),
                       "ko": ("크라운을 돌려 코너를 공략하세요", "손목 위에서 펼쳐지는 진짜 레이스")}),
    ("tracks", "watch", {"en-US": ("24 circuits at real length.", "The full 2027 calendar, corner by corner"),
                         "ko": ("실제 길이 그대로, 24개 서킷", "2027 시즌 캘린더를 코너 하나까지")}),
    ("grid", "watch", {"en-US": ("Five lights. Then go.", "Hold your nerve on the grid"),
                       "ko": ("불이 꺼지면 출발", "그리드 위, 숨 막히는 다섯 개의 신호등")}),
    ("result", "watch", {"en-US": ("Chase the purple sectors.", "Beat the record, sector by sector"),
                         "ko": ("퍼플 섹터를 노리세요", "구간마다 최고 기록에 도전")}),
    ("board", "phone", {"en-US": ("Race the whole world.", "Global rankings on every circuit"),
                        "ko": ("전 세계와 겨루는 랩타임", "서킷마다 열리는 글로벌 순위")}),
    ("championship", "phone", {"en-US": ("One championship.", "Points from all 24 circuits add up"),
                               "ko": ("모든 서킷의 점수를 하나로", "24개 서킷으로 겨루는 챔피언십")}),
    ("analysis", "phone", {"en-US": ("See where you gained time.", "Lap analysis, with Crown Prix Pro"),
                           "ko": ("어디서 빨랐는지 한눈에", "랩 분석 · Crown Prix Pro 필요")}),
    ("garage", "watch", {"en-US": ("Make the car yours.", "Custom liveries, with Crown Prix Pro"),
                         "ko": ("나만의 차로 달리세요", "리버리와 번호 · Crown Prix Pro 필요")}),
]
BANNER_TEXT = {"en-US": ("Crown Prix", "The tiniest race\non your wrist"),
               "ko": ("Crown Prix", "손목 위의\n가장 작은 레이스")}


def font(weight: str, size: float) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(Path.home() / f"Library/Fonts/Pretendard-{weight}.otf"), round(size))


def ribbon(draw: ImageDraw.ImageDraw, pts: np.ndarray, half: float, kerb: float, stripe: float) -> None:
    """The road as the game draws it: grey, with red and white kerbs."""
    d = np.gradient(pts, axis=0)
    normal = np.stack([-d[:, 1], d[:, 0]], 1) / np.linalg.norm(d, axis=1)[:, None]
    along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))])

    def quad(i: int, j: int, a: float, b: float, fill) -> None:
        draw.polygon([tuple(p) for p in (pts[i] + normal[i] * a, pts[j] + normal[j] * a,
                                         pts[j] + normal[j] * b, pts[i] + normal[i] * b)], fill=fill)

    draw.polygon([tuple(p) for p in np.vstack([pts + normal * half, (pts - normal * half)[::-1]])], fill=ROAD)
    marks = np.searchsorted(along, np.arange(0, along[-1], stripe / 8))
    for k, (i, j) in enumerate(zip(marks, marks[1:])):
        if i == j:
            continue
        fill = KERB_RED if (k // 8) % 2 else KERB_WHITE
        quad(i, j, half, half + kerb, fill)
        quad(i, j, -half, -half - kerb, fill)


def background(w: int, h: int, index: int, count: int) -> Image.Image:
    """Slide `index` of a track that crosses `count` slides."""
    ss = 2
    img = Image.new("RGB", (w * ss, h * ss), GROUND)
    total = count * w
    x = np.linspace(-w * 0.3, total + w * 0.3, 2600)
    u = x / w
    y = h * (0.60 + 0.17 * np.sin(u * 2.05 + 0.5) + 0.07 * np.sin(u * 4.3 + 1.1))
    pts = np.stack([(x - index * w) * ss, y * ss], 1)
    keep = (pts[:, 0] > -w * ss * 0.6) & (pts[:, 0] < w * ss * 1.6)
    # Start stripes at the same place on every slide so they meet at the seams.
    full = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))])
    stripe = h * 0.032 * ss
    first = int(np.argmax(keep))
    first = int(np.searchsorted(full, math.ceil(full[first] / (2 * stripe)) * 2 * stripe))
    last = len(keep) - int(np.argmax(keep[::-1]))
    ribbon(ImageDraw.Draw(img), pts[first:last], h * 0.135 * ss, h * 0.016 * ss, stripe)
    return shade(img.resize((w, h), Image.LANCZOS))


def shade(img: Image.Image) -> Image.Image:
    """Darken towards the top, where the caption sits."""
    a = np.asarray(img, dtype=np.float32)
    k = np.clip(np.linspace(0.1, 1.9, a.shape[0]), 0.25, 1)[:, None, None]
    return Image.fromarray((a * k + np.array(GROUND) * (1 - k)).astype(np.uint8))


_holes: dict[str, tuple] = {}


def framed(capture: str, bezel_name: str) -> Image.Image:
    bezel = Image.open(STORE / "bezels" / bezel_name).convert("RGBA")
    if bezel_name not in _holes:
        _holes[bezel_name] = screen_hole(bezel)
    (x0, y0, x1, y1), mask = _holes[bezel_name]
    layer = Image.new("RGBA", bezel.size)
    layer.paste(cover(Image.open(RAW / f"{capture}.png").convert("RGBA"), x1 - x0, y1 - y0), (x0, y0))
    out = Image.new("RGBA", bezel.size)
    out.paste(layer, (0, 0), mask)
    out.alpha_composite(bezel)
    return out.crop(out.getbbox())


def place(canvas: Image.Image, device: Image.Image, width: float, cx: float, top: float) -> None:
    """Paste the device with a soft shadow."""
    from PIL import ImageFilter
    device = device.resize((round(width), round(device.height * width / device.width)), Image.LANCZOS)
    x, y = round(cx - width / 2), round(top)
    blur = width * 0.05
    pad = round(blur * 3)
    shadow = Image.new("L", (device.width + 2 * pad, device.height + 2 * pad))
    shadow.paste(device.getchannel("A").point(lambda v: v * 0.75), (pad, pad))
    shadow = shadow.filter(ImageFilter.GaussianBlur(blur))
    canvas.paste((0, 0, 0), (x - pad, y - pad + round(blur * 0.6)), shadow)
    canvas.paste(device, (x, y), device)


def fit(texts: list[str], weight: str, size: float, width: float) -> ImageFont.FreeTypeFont:
    """One size for every slide: the largest that fits the longest line."""
    longest = max(font(weight, size).getlength(t) for t in texts)
    return font(weight, size * min(1, width / longest))


def slide(target: str, index: int, locale: str) -> None:
    name, kind, text = SLIDES[index]
    w, h = TARGETS[target]
    canvas = background(w, h, index, len(SLIDES))
    draw = ImageDraw.Draw(canvas)
    head, sub = text[locale]
    heads, subs = zip(*(s[2][locale] for s in SLIDES))
    # Keep letters the same share of the height on both shapes.
    unit = min(w, h * 0.47)
    y = h * 0.062
    draw.text((w / 2, y), head, font=fit(heads, "ExtraBold", unit * 0.094, w * 0.88), fill=WHITE, anchor="mt")
    draw.text((w / 2, y + unit * 0.135), sub, font=fit(subs, "SemiBold", unit * 0.049, w * 0.88), fill=RED, anchor="mt")
    if kind == "watch":
        device = framed(name, BEZELS["watch"])
        width = min(w * 0.82, h * 0.74 * device.width / device.height)
        height = width * device.height / device.width
        place(canvas, device, width, w / 2 + width * 0.01, h * 0.575 - height / 2)
    else:
        capture = name if target == "iphone65" else f"duo-{name}"
        device = framed(capture, BEZELS[target])
        place(canvas, device, w * (0.80 if target == "iphone65" else 0.78), w / 2, h * 0.185)
    save(canvas, STORE / "shots" / target / locale / f"{index + 1:02d}-{name}.png")


def banner(target: str, locale: str) -> None:
    w, h = BANNERS[target]
    ss = 2
    img = Image.new("RGB", (w * ss, h * ss), GROUND)
    t = np.linspace(-0.2, 1.3, 1500)
    pts = np.stack([t * w, h * (1.16 - 0.92 * t + 0.16 * np.sin(t * 5.2))], 1) * ss
    ribbon(ImageDraw.Draw(img), pts, w * 0.075 * ss, w * 0.010 * ss, w * 0.022 * ss)
    canvas = img.resize((w, h), Image.LANCZOS)
    # Darken the left, where the words sit.
    a = np.asarray(canvas, dtype=np.float32)
    k = np.clip(np.linspace(-0.35, 2.2, w), 0.12, 1)[None, :, None]
    canvas = Image.fromarray((a * k + np.array(GROUND) * (1 - k)).astype(np.uint8))
    draw = ImageDraw.Draw(canvas)
    title, line = BANNER_TEXT[locale]
    draw.text((w * 0.09, h * 0.5 - w * 0.015), title, font=font("ExtraBold", w * 0.078), fill=WHITE, anchor="ls")
    draw.multiline_text((w * 0.093, h * 0.5 + w * 0.018), line, font=font("SemiBold", w * 0.032), fill=RED, spacing=w * 0.009)
    device = framed("race", BEZELS["watch"])
    width = w * (0.255 if target == "header" else 0.35)
    place(canvas, device, width, w * 0.74, (h - device.height * width / device.width) / 2)
    save(canvas, STORE / "shots" / target / f"{locale}.png")


def save(img: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    img.convert("RGB").save(path)
    print(path.relative_to(ROOT), img.size)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--only", help="comma-separated capture names")
    ap.add_argument("--target", action="append", choices=[*TARGETS, *BANNERS])
    args = ap.parse_args()
    only = args.only.split(",") if args.only else [s[0] for s in SLIDES]
    if not args.only and not args.target:
        # Apple Watch listing screenshots are the plain captures.
        out = STORE / "shots/watch"
        for i, name in enumerate(s[0] for s in SLIDES if s[1] == "watch"):
            save(Image.open(RAW / f"{name}.png"), out / f"{i + 1:02d}-{name}.png")
    for target in args.target or [*TARGETS, *BANNERS]:
        for locale in ("en-US", "ko"):
            if target in BANNERS:
                banner(target, locale)
                continue
            for i, s in enumerate(SLIDES):
                if s[0] in only:
                    slide(target, i, locale)


if __name__ == "__main__":
    main()
