#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.10"
# dependencies = ["pillow", "numpy"]
# ///
"""Cut the recordings in store/captures/clips/ into the Pro tab's looping clips
the App Store preview (store/previews/<locale>.mp4) and the store's header and
search results clips. Needs ffmpeg.

  make_clips.py [app] [preview] [banner]
"""

import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

from make_store_shots import BANNER_TEXT, BEZELS, GROUND, RED, ROOT, STORE, WHITE, fit, screen_hole

CLIPS = STORE / "captures/clips"
APP = ROOT / "CrownPrix/CrownPrix/Resources"
X264 = ["-c:v", "libx264", "-preset", "slow", "-pix_fmt", "yuv420p", "-movflags", "+faststart"]
FADE = 0.3

# recording, start, length: the four Pro circuits
PRO_LAPS = [("catalunya", 11, 3.2), ("zandvoort", 7, 3.2), ("sepang", 10.5, 3.2), ("imola", 13, 3.2)]


def ffmpeg(*args, stdin=None) -> None:
    subprocess.run(["ffmpeg", "-v", "error", "-y", *map(str, args)], stdin=stdin, check=True)


def crossfade(lengths: list[float]) -> str:
    """Filters that join [v0], [v1]... into [out]."""
    parts, at, last = [], 0.0, "v0"
    for i in range(1, len(lengths)):
        at += lengths[i - 1] - FADE
        name = "out" if i == len(lengths) - 1 else f"x{i}"
        parts.append(f"[{last}][v{i}]xfade=duration={FADE}:offset={at:.3f}[{name}]")
        last = name
    return ";".join(parts)


def pan(height: int, rest: int, travel: int) -> str:
    """Scroll the analysis screenshot down and back, over nine seconds."""
    ease = ("if(lt(t,2.5),0,if(lt(t,4),(1-cos(PI*(t-2.5)/1.5))/2,"
            "if(lt(t,7),1,if(lt(t,8.5),(1+cos(PI*(t-7)/1.5))/2,0))))")
    return f"fps=30,crop=1206:{height}:0:'{rest}+{travel}*({ease})'"


def render(track: str, start: float, length: float, size: tuple[int, int], across: float, look: list, *output) -> None:
    """Pipe frames drawn by the game's own code (render_clip.swift) into ffmpeg."""
    watch = ROOT / "CrownPrix/CrownPrix Watch App"
    sources = [watch / "Sources" / f for f in (
        "Config/GameConfig.swift", "Config/SectorConfig.swift", "Game/CameraController.swift", "Game/CarNode.swift",
        "Game/CollisionSystem.swift", "Game/PhysicsEngine.swift", "Game/SectorDetector.swift", "Game/TrackProgress.swift",
        "Game/TrackRenderer.swift", "HUD/MinimapView.swift", "HUD/TimerHUD.swift", "Models/CarColor.swift",
        "Models/CarStyle.swift", "Models/SectorColor.swift", "Models/TrackData.swift", "Models/TrackPoint.swift")]
    with tempfile.TemporaryDirectory() as d:
        tool = Path(d) / "render_clip"
        subprocess.run(["swiftc", "-O", "-suppress-warnings", "-parse-as-library", "-default-isolation", "MainActor",
                        *sources, ROOT / "scripts/render_clip.swift", "-o", tool], check=True)
        w, h = size
        frames = subprocess.Popen([tool, watch / f"Resources/PreprocessedTracks/{track}.json", track,
                                   *map(str, (start, length, w, h, across, *look))], stdout=subprocess.PIPE)
        ffmpeg("-f", "rawvideo", "-pix_fmt", "bgra", "-s", f"{w}x{h}", "-r", 60, "-i", "-", *output, stdin=frames.stdout)
        frames.stdout.close()
        if frames.wait():
            raise SystemExit("render_clip failed")


def hero() -> None:
    """Render twice as large as an iPhone needs (440 pt at 3x) and scale down, for smooth edges."""
    render("zandvoort", 6.9, 9, (2640, 1524), 180, ["plain"],
           "-vf", "scale=1320:762:flags=area", *X264, "-crf", 20, APP / "pro-hero.mp4")


# App Store product page header and search results: canvas, width of the watch screen, its centre,
# and where the words start and end. Words and car stay inside Apple's safe areas:
# x 1097-2743, y 493-1154 for the header and x 836-3004, y 765-1795 for search results.
BANNERS = {"header": ((3840, 1646), 720, 2350, (1115, 1835)),
           "searchResult": ((3840, 2560), 900, 2490, (860, 1835))}
BANNER_LAP = ("suzuka", 8.0, 15.0)
LOOP_FADE = 0.5


# The crown on the bezel image: centre line, radius, the ridged columns, and the angle between ridges.
CROWN_Y, CROWN_R, CROWN_X, RIDGE = 331, 44, (532, 548), 12.5
CROWN_STEPS = 48


def crown_ridges(bezel: Image.Image, step: int) -> Image.Image:
    """The crown turned by step/CROWN_STEPS of a ridge, at four times the bezel's size.

    The reflection stays where it is; only the ridge lines move."""
    box = (CROWN_X[0], CROWN_Y - CROWN_R + 1, CROWN_X[1], CROWN_Y + CROWN_R)
    a = np.asarray(bezel.crop(box), dtype=np.float32)
    rows = np.pad(a[..., :3], ((4, 4), (0, 0), (0, 0)), mode="edge")
    smooth = np.median(np.stack([rows[i:i + len(a)] for i in range(9)]), axis=0)
    smooth = np.dstack([smooth, a[..., 3:]]).astype(np.uint8)
    img = Image.fromarray(smooth).resize((a.shape[1] * 4, a.shape[0] * 4), Image.BICUBIC)
    out = np.asarray(img, dtype=np.float32).copy()
    y = box[1] + (np.arange(len(out)) + 0.5) / 4 - CROWN_Y - 0.5
    angle = np.degrees(np.arcsin(np.clip(y / CROWN_R, -1, 1)))
    away = (angle / RIDGE + step / CROWN_STEPS + 0.5) % 1 - 0.5
    line = np.exp(-(away * RIDGE / 1.9) ** 2)[:, None]
    x = (np.arange(out.shape[1]) + 0.5) / 4
    line = line * np.clip(np.minimum(x - 1, CROWN_X[1] - CROWN_X[0] - 1 - x), 0, 1)[None, :]
    out[..., :3] += (np.array([98, 93, 87]) - out[..., :3]) * 0.75 * line[..., None]
    return Image.fromarray(out.astype(np.uint8))


def watch_plate(name: str, locale: str, tmp: Path) -> list:
    """The bezel, the words, and a dark veil over the track outside the screen.

    Returns what render_clip.swift needs to place the crown and the watch screen."""
    size, screen, centre, (left, right) = BANNERS[name]
    bezel = Image.open(STORE / "bezels" / BEZELS["watch"]).convert("RGBA")
    (x0, y0, x1, y1), mask = screen_hole(bezel)
    k = screen / (x1 - x0)
    big = (round(bezel.width * k), round(bezel.height * k))
    at = (round(centre - (x0 + x1) / 2 * k), round(size[1] / 2 - (y0 + y1) / 2 * k))
    device, hole = bezel.resize(big, Image.LANCZOS), mask.resize(big, Image.LANCZOS)

    body = Image.new("L", size)
    body.paste(device.getchannel("A"), at)
    shadow = body.filter(ImageFilter.GaussianBlur(screen * 0.06)).point(lambda v: v * 0.6)
    # Darker behind the words, clearing towards the watch.
    fade = np.interp(np.arange(size[0]), [left, right, centre], [225, 205, 90])
    veil = Image.fromarray(np.tile(fade.astype(np.uint8), (size[1], 1)))
    veil = ImageChops.lighter(veil, shadow)
    veil.paste(0, at, hole)
    img = Image.new("RGBA", size, (*GROUND, 0))
    img.putalpha(veil)
    layer = Image.new("RGBA", size)
    layer.paste(device, at)
    img.alpha_composite(layer)
    title, line = BANNER_TEXT[locale]
    big_font = fit([title], "ExtraBold", 400, right - left)
    small = fit([row for _, text in BANNER_TEXT.values() for row in text.split("\n")], "SemiBold",
                big_font.size * 0.62, right - left)
    draw, middle = ImageDraw.Draw(img), size[1] / 2 - big_font.size * 0.2
    draw.text((left, middle), title, font=big_font, fill=WHITE, anchor="ls")
    draw.multiline_text((left + big_font.size * 0.03, middle + big_font.size * 0.4), line, font=small, fill=RED,
                        spacing=small.size * 0.28)
    img.save(tmp / "plate.png")

    for step in range(CROWN_STEPS):
        ridges = crown_ridges(bezel, step)
        ridges.resize((round(ridges.width / 4 * k), round(ridges.height / 4 * k)), Image.LANCZOS).save(tmp / f"crown-{step}.png")
    return [at[0] + sum(CROWN_X) / 2 * k, at[1] + (CROWN_Y + 0.5) * k, CROWN_STEPS, centre]


def banner(name: str, locale: str, tmp: Path) -> None:
    size, screen, *_ = BANNERS[name]
    track, start, length = BANNER_LAP
    crown = watch_plate(name, locale, tmp)
    out = STORE / "previews" / f"{name}-{locale}.mp4"
    # The end fades into the start, so the loop has no hard cut.
    graph = (f"[0]split[a][b];[a]trim=0:{LOOP_FADE},setpts=PTS-STARTPTS[head];"
             f"[b]trim=start={LOOP_FADE},setpts=PTS-STARTPTS[body];"
             f"[body][head]xfade=duration={LOOP_FADE}:offset={length - 2 * LOOP_FADE},format=yuv420p[out]")
    render(track, start, length, size, 180 * size[0] / screen, ["hud", tmp, *crown],
           "-filter_complex", graph, "-map", "[out]", *X264, "-crf", 18, "-r", 60, out)
    print(out.relative_to(ROOT))


def app_clips() -> None:
    APP.mkdir(exist_ok=True)
    full = "fps=30,scale=832:992:flags=lanczos,setsar=1,settb=AVTB"

    inputs = [a for n, s, d in PRO_LAPS for a in ("-ss", s, "-t", d, "-i", CLIPS / f"{n}.mov")]
    graph = ";".join(f"[{i}]{full}[v{i}]" for i in range(4)) + ";" + crossfade([d for *_, d in PRO_LAPS])
    ffmpeg(*inputs, "-filter_complex", graph, "-map", "[out]", *X264, "-crf", 20, "-an", APP / "pro-circuits.mp4")
    hero()
    ffmpeg("-ss", 3, "-t", 7.2, "-i", CLIPS / "garage.mov", "-vf", full, *X264, "-crf", 20, "-an", APP / "pro-garage.mp4")
    ffmpeg("-loop", 1, "-t", 9, "-i", CLIPS / "analysis.png", "-vf", f"{pan(1438, 430, 754)},scale=832:992:flags=lanczos",
           *X264, "-crf", 20, "-an", APP / "pro-analysis.mp4")


# App Store preview: 886x1920, 15 to 30 seconds. Pro scenes must say they need a purchase.
SIZE = (886, 1920)
PRO = {"en-US": "Crown Prix Pro · In-app purchase", "ko": "Crown Prix Pro · 앱 내 구입"}
SCENES = [
    ("suzuka", 4.0, 6.0, {"en-US": ("Steer with the Crown.", "Real racing on your wrist"),
                          "ko": ("크라운을 돌려 코너를 공략하세요", "손목 위에서 펼쳐지는 진짜 레이스")}),
    ("suzuka", 12.5, 4.8, {"en-US": ("24 circuits at real length.", "The full 2027 calendar, corner by corner"),
                           "ko": ("실제 길이 그대로, 24개 서킷", "2027 시즌 캘린더를 코너 하나까지")}),
    ("sepang", 10.5, 4.8, {"en-US": ("4 more circuits.", PRO["en-US"]), "ko": ("4개의 추가 서킷", PRO["ko"])}),
    ("analysis", 0, 6.2, {"en-US": ("See where you gained time.", PRO["en-US"]), "ko": ("어디서 빨랐는지 한눈에", PRO["ko"])}),
    ("garage", 3, 5.0, {"en-US": ("Make the car yours.", PRO["en-US"]), "ko": ("나만의 차로 달리세요", PRO["ko"])}),
]


def plate(text: tuple[str, str], fonts, hole: tuple[int, int, int, int], path: Path) -> None:
    """Background and caption, with a rounded window where the recording shows."""
    img = Image.new("RGBA", SIZE, (*GROUND, 255))
    draw = ImageDraw.Draw(img)
    draw.text((SIZE[0] / 2, 190), text[0], font=fonts[0], fill=WHITE, anchor="mt")
    draw.text((SIZE[0] / 2, 305), text[1], font=fonts[1], fill=RED, anchor="mt")
    mask = Image.new("L", (SIZE[0] * 2, SIZE[1] * 2), 255)
    ImageDraw.Draw(mask).rounded_rectangle([v * 2 for v in hole], radius=180, fill=0)
    img.putalpha(mask.resize(SIZE, Image.LANCZOS))
    img.save(path)


def preview(locale: str, tmp: Path) -> None:
    heads, subs = zip(*(s[3][locale] for s in SCENES))
    fonts = (fit(heads, "ExtraBold", 84, 800), fit(subs, "SemiBold", 44, 800))
    inputs, graph = [], []
    for i, (name, start, length, text) in enumerate(SCENES):
        phone = name == "analysis"
        w, h = (780, 1400) if phone else (800, 954)
        x, y = (SIZE[0] - w) // 2, 440 if phone else 560
        plate(text[locale], fonts, (x, y, x + w, y + h), tmp / f"{i}.png")
        source = ["-loop", 1, "-t", length, "-i", CLIPS / "analysis.png"] if phone else \
                 ["-ss", start, "-t", length, "-i", CLIPS / f"{name}.mov"]
        inputs += [*source, "-loop", 1, "-t", length, "-i", tmp / f"{i}.png"]
        look = pan(2165, 170, 287) if phone else "fps=30"
        graph.append(f"[{2 * i}]{look},scale={w}:{h}:flags=lanczos,setsar=1,pad={SIZE[0]}:{SIZE[1]}:{x}:{y},"
                     f"tpad=stop_mode=clone:stop_duration=1,trim=duration={length}[c{i}];"
                     f"[{2 * i + 1}]fps=30,format=rgba[p{i}];[c{i}][p{i}]overlay=shortest=1,setsar=1,settb=AVTB,format=yuv420p[v{i}]")
    out = STORE / "previews" / f"{locale}.mp4"
    out.parent.mkdir(exist_ok=True)
    # App Store Connect wants a stereo track even when the video is silent.
    silent = ["-f", "lavfi", "-i", "anullsrc=r=48000:cl=stereo"]
    ffmpeg(*inputs, *silent, "-filter_complex", ";".join(graph) + ";" + crossfade([s[2] for s in SCENES]),
           "-map", "[out]", "-map", f"{2 * len(SCENES)}:a", "-shortest", *X264, "-profile:v", "high", "-level", "4.0",
           "-r", 30, "-b:v", "11M", "-maxrate", "12M", "-bufsize", "24M", "-c:a", "aac", "-b:a", "256k", out)
    print(out.relative_to(ROOT))


if __name__ == "__main__":
    wanted = sys.argv[1:] or ["app", "preview", "banner"]
    if "app" in wanted:
        app_clips()
    if "preview" in wanted:
        with tempfile.TemporaryDirectory() as d:
            for loc in ("en-US", "ko"):
                preview(loc, Path(d))
    if "banner" in wanted:
        with tempfile.TemporaryDirectory() as d:
            for banner_name in BANNERS:
                for loc in BANNER_TEXT:
                    banner(banner_name, loc, Path(d))
