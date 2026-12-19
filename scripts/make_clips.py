#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.10"
# dependencies = ["pillow", "numpy"]
# ///
"""Cut the recordings in store/captures/clips/ into the Pro tab's looping clips
and the App Store preview (store/previews/<locale>.mp4). Needs ffmpeg.

  make_clips.py [app] [preview]
"""

import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw

from make_store_shots import GROUND, RED, ROOT, STORE, WHITE, fit

CLIPS = STORE / "captures/clips"
APP = ROOT / "CrownPrix/CrownPrix/Resources"
X264 = ["-c:v", "libx264", "-preset", "slow", "-pix_fmt", "yuv420p", "-movflags", "+faststart"]
FADE = 0.3

# recording, start, length: the four Pro circuits
PRO_LAPS = [("catalunya", 11, 3.2), ("zandvoort", 7, 3.2), ("sepang", 10.5, 3.2), ("imola", 13, 3.2)]


def ffmpeg(*args) -> None:
    subprocess.run(["ffmpeg", "-v", "error", "-y", *map(str, args)], check=True)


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


def hero() -> None:
    """Render twice as large as an iPhone needs (440 pt at 3x) and scale down, for smooth edges."""
    watch = ROOT / "CrownPrix/CrownPrix Watch App"
    sources = [watch / "Sources" / f for f in (
        "Config/GameConfig.swift", "Game/CameraController.swift", "Game/CarNode.swift", "Game/CollisionSystem.swift",
        "Game/PhysicsEngine.swift", "Game/TrackRenderer.swift", "Models/CarColor.swift", "Models/CarStyle.swift",
        "Models/TrackData.swift", "Models/TrackPoint.swift")]
    w, h = 2640, 1524
    with tempfile.TemporaryDirectory() as d:
        tool = Path(d) / "render_hero"
        subprocess.run(["swiftc", "-O", "-parse-as-library", "-default-isolation", "MainActor",
                        *sources, ROOT / "scripts/render_hero.swift", "-o", tool], check=True)
        frames = subprocess.Popen([tool, watch / "Resources/PreprocessedTracks/zandvoort.json", "zandvoort", "6.9", "9",
                                   str(w), str(h)], stdout=subprocess.PIPE)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "bgra", "-s", f"{w}x{h}", "-r", "60",
                        "-i", "-", "-vf", "scale=1320:762:flags=area", *X264, "-crf", "20", str(APP / "pro-hero.mp4")],
                       stdin=frames.stdout, check=True)
        frames.stdout.close()
        if frames.wait():
            raise SystemExit("render_hero failed")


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
                          "ko": ("크라운으로 조향하세요", "손목 위에서 펼쳐지는 진짜 레이스")}),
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
    wanted = sys.argv[1:] or ["app", "preview"]
    if "app" in wanted:
        app_clips()
    if "preview" in wanted:
        with tempfile.TemporaryDirectory() as d:
            for loc in ("en-US", "ko"):
                preview(loc, Path(d))
