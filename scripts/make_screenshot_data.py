#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.10"
# dependencies = ["numpy"]
# ///
"""Write store/captures/dataset.json, the made-up records the SCREENSHOTS build shows.

Player names are invented. Lap times follow the game's speeds on each track and
the pace of past leaderboard records, so they are times a player can really set. Same output every run.
"""

import json
import math
import random
import re
import uuid
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
WATCH = ROOT / "CrownPrix/CrownPrix Watch App"
OUT = ROOT / "store/captures/dataset.json"

LOCAL = "CrownChaser"
# Fastest first; the order sets how strong each player is.
PLAYERS = [
    "ApexMira", "夜行列車", LOCAL, "LunaRacer", "박하사탕", "TurnFourTom", "VelvetGrip", "SoraDrift",
    "도토리 레이서", "PitLaneCat", "KiwiCorner", "Marisol", "BrakeLate", "小熊快跑", "TinyTorque", "NeonPaddock",
    "Juniper9", "感觉良好", "SlipstreamSue", "OldTownGT",
]
CAR = {"body": "red", "helmet": "yellow", "livery": "stripe", "accent": "white", "number": 71}
ANALYSIS_TRACK = "spa"

# GameConfig values
VMAX, VMIN, ACCEL = 228.0, 89.0, 190.0
RECORD_PACE = 0.80


def const(name: str) -> float:
    src = (WATCH / "Sources/Config/GameConfig.swift").read_text()
    return float(re.search(rf"static let {name}: CGFloat = ([\d.]+)", src).group(1))


assert (const("maxSpeed"), const("minSpeedAtMaxSteer"), const("accelerationRate")) == (VMAX, VMIN, ACCEL), \
    "GameConfig speeds changed: update VMAX, VMIN and ACCEL"


def cornering_speed(curvature: float) -> float:
    """Speed the physics settles at while the crown holds this curvature."""
    v = VMAX
    for _ in range(40):
        effort = min(max((v * curvature / 0.15 / 1.5 - 0.3) / 0.7, 0), 1)
        v = 0.5 * v + 0.5 * (VMIN + (1 - effort**5) * (VMAX - VMIN))
    return v


def segment_times(points: np.ndarray) -> np.ndarray:
    """Seconds spent on each stretch between track points on a clean lap."""
    n = len(points)
    before, after = np.roll(points, 1, 0), np.roll(points, -1, 0)
    ds = np.linalg.norm(after - points, axis=1)
    h1 = np.arctan2(*(points - before).T[::-1])
    h2 = np.arctan2(*(after - points).T[::-1])
    turn = np.abs((h2 - h1 + np.pi) % (2 * np.pi) - np.pi)
    curvature = turn / np.maximum((np.linalg.norm(points - before, axis=1) + ds) / 2, 1e-9)
    v = np.array([cornering_speed(k) for k in curvature])
    for _ in range(3):
        for i in range(2 * n):
            j = i % n
            v[j] = min(v[j], math.sqrt(v[j - 1] ** 2 + 2 * ACCEL * ds[j - 1]))
        for i in range(2 * n, 0, -1):
            j = i % n
            v[j - 1] = min(v[j - 1], math.sqrt(v[j] ** 2 + 2 * ACCEL * ds[j - 1]))
    # Real players cut corners the centre line does not, so scale the lap to the
    # average speed of past leaderboard records (80% of top speed, 10 circuits).
    t = ds / v
    return t * (ds.sum() / (VMAX * RECORD_PACE) / t.sum())


def registry() -> tuple[list[str], set[str], set[str]]:
    src = (WATCH / "Sources/Data/TrackRegistry.swift").read_text()
    rows = re.findall(r'TrackMetadata\(id: "(\w+)"(.*?)\)(?=,?\s*\n)', src, re.S)
    ids = [i for i, _ in rows if i != "dev"]
    return ids, {i for i, r in rows if "isPro: true" in r}, {i for i, r in rows if "racingDirectionReversed: true" in r}


def layouts() -> dict[str, tuple[float, float, float]]:
    src = (WATCH / "Sources/Config/SectorConfig.swift").read_text()
    found = re.findall(r'case "(\w+)":\s*return TrackLayout\(startOffset: ([\d.]+), sector1End: ([\d.]+), sector2End: ([\d.]+)\)', src)
    return {i: (float(a), float(b), float(c)) for i, a, b, c in found}


def load_track(track: str, reversed_: bool, start: float) -> np.ndarray:
    raw = json.loads((WATCH / f"Resources/PreprocessedTracks/{track}.json").read_text())
    p = np.array([[q["x"], q["y"]] for q in raw["points"]])
    if reversed_:
        p = p[::-1]
    return np.roll(p, -int(len(p) * start), axis=0)


def smooth_noise(rng: random.Random, n: int, size: float) -> np.ndarray:
    """A gentle wave around 1, different pace in different corners."""
    waves = [(rng.uniform(0.4, 1), rng.randint(2, 9), rng.uniform(0, 2 * math.pi)) for _ in range(4)]
    x = np.linspace(0, 2 * math.pi, n, endpoint=False)
    return 1 + size * sum(a * np.sin(k * x + ph) for a, k, ph in waves)


def main() -> None:
    rng = random.Random(2027)
    ids, pro, reversed_ = registry()
    layout = layouts()
    boards, sector_best, seg = {}, {}, {}
    for track in ids:
        p = load_track(track, track in reversed_, layout[track][0])
        seg[track] = (p, segment_times(p))
        record = float(seg[track][1].sum()) * 1.012
        # Slower players sit further down on average, but boards still differ.
        order = sorted(range(len(PLAYERS)), key=lambda i: i + rng.gauss(0, 3.2))
        # Everyone outside the top names skips a few circuits.
        order = [i for i in order if i < 4 or rng.random() > i * 0.025]
        t, entries = record, []
        for i in order:
            entries.append({"name": PLAYERS[i], "time": round(t, 3)})
            t += rng.uniform(0.04, 0.42)
        n = len(p)
        cuts = [0, int(n * layout[track][1]), int(n * layout[track][2]), n]
        split = [float(seg[track][1][a:b].sum()) * 1.012 * rng.uniform(0.988, 0.998) for a, b in zip(cuts, cuts[1:])]
        holders = rng.choices(order[:6], weights=[6, 5, 4, 3, 2, 1], k=3)
        boards[track] = {
            "totalCount": rng.randint(180, 900) if track not in pro else rng.randint(60, 160),
            "entries": entries,
            "sectors": [{"name": PLAYERS[h], "time": round(s, 3)} for h, s in zip(holders, split)],
        }
        sector_best[track] = split

    def mine(track: str) -> tuple[int, float]:
        rank = next(i for i, e in enumerate(boards[track]["entries"]) if e["name"] == LOCAL)
        return rank + 1, boards[track]["entries"][rank]["time"]

    # Laps for the analysis screen: the best one matches my leaderboard time.
    p, clean = seg[ANALYSIS_TRACK]
    n = len(p)
    cuts = [0, int(n * layout[ANALYSIS_TRACK][1]), int(n * layout[ANALYSIS_TRACK][2]), n]
    best = mine(ANALYSIS_TRACK)[1]
    laps = []
    for k, gap in enumerate([0.0, 0.387, 1.204, 0.951, 2.318, 1.766]):
        pace = clean * smooth_noise(rng, n, 0.03)
        pace *= (best + gap) / pace.sum()
        times = np.cumsum(pace)
        ends = [0.0] + [float(times[c - 1]) for c in cuts[1:]]
        reached = np.roll(p, -1, axis=0)
        laps.append({
            "version": 1,
            "id": str(uuid.UUID(int=rng.getrandbits(128), version=4)).upper(),
            "trackId": ANALYSIS_TRACK,
            "date": 819_000_000 - k * 47_000,  # seconds since 2001, mid-December 2026
            "lapTime": round(best + gap, 3),
            "sectorTimes": [round(b - a, 3) for a, b in zip(ends, ends[1:])],
            "times": [round(float(t), 3) for t in times],
            "xs": [round(float(x), 1) for x in reached[:, 0]],
            "ys": [round(float(y), 1) for y in reached[:, 1]],
            "car": CAR,
        })

    # Result screen: a lap that has just taken the record on this circuit.
    res = "silverstone"
    record = boards[res]["entries"][0]["time"]
    lap = round(record - 0.214, 3)
    s1, s2 = round(sector_best[res][0] - 0.041, 3), round(sector_best[res][1] - 0.063, 3)
    holder = next(e["name"] for e in boards[res]["entries"] if e["name"] != LOCAL)

    def race(track: str, progress: float, offset: float, yaw: float, kmh: float, colors: list[str]) -> dict:
        _, c = seg[track]
        cut = [0, int(len(c) * layout[track][1]), int(len(c) * layout[track][2])]
        full = 1.013
        sectors = [{"time": round(float(c[a:b].sum()) * full, 3), "color": col}
                   for a, b, col in zip(cut, cut[1:], colors)]
        return {"trackId": track, "progress": progress, "offset": offset, "yaw": yaw, "kmh": kmh,
                "time": round(float(c[: int(progress * len(c))].sum()) * full, 3), "sectors": sectors}

    grid = race("monza", 0, 0, 0, 0, [])
    grid["lights"] = 3  # the camera is still close to the car
    watch = {
        "recent": ["monaco", "silverstone", "suzuka"],
        "bestTimes": {t: mine(t)[1] for t in ids},
        "ranks": {t: mine(t)[0] for t in ids},
        "car": CAR,
        "result": {
            "trackId": res, "lapTime": lap, "sectorTimes": [s1, s2, round(lap - s1 - s2, 3)],
            "sectorColors": ["purple", "purple", "green"],
            "previousBest": max(mine(res)[1], round(record + 0.1, 3)), "recordHolder": holder, "record": record,
        },
        "races": {
            "race-a": race("suzuka", 0.16, 3, 6, 287, []),
            "race-b": race("silverstone", 0.80, -3, -5, 301, ["purple", "green"]),
            "race-c": race("monaco", 0.47, 2, 8, 176, ["green"]),
            "race-d": race("spa", 0.76, -3, 6, 265, ["purple", "green"]),
            "race-e": race("suzuka", 0.83, 3, 5, 265, ["purple", "green"]),
            "race-f": race("interlagos", 0.75, 3, 6, 248, ["green", "purple"]),
            "grid": grid,
        },
    }
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps({"localPlayer": LOCAL, "boards": boards, "laps": laps, "watch": watch},
                              ensure_ascii=False, separators=(",", ":")) + "\n")

    points = [25, 18, 15, 12, 10, 8, 6, 4, 2, 1]
    total: dict[str, int] = {}
    for t in ids:
        if t in pro:
            continue
        for pts, e in zip(points, boards[t]["entries"]):
            total[e["name"]] = total.get(e["name"], 0) + pts
    print(sorted(total.items(), key=lambda x: -x[1])[:8])
    print({t: mine(t) for t in ids})
    print(watch["result"])


if __name__ == "__main__":
    main()
