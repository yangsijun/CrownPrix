"""Rebuild the track SVGs from bacinger/f1-circuits (MIT) and carry the start
line and sector boundaries over from the game's current track data.

For each circuit: project the GeoJSON to metres, fit the current game track
onto it (similarity transform, reflection allowed), map the current start
point and sector boundaries onto the new outline, take the racing direction
from the current lap order, push apart non-neighbouring stretches closer than
MIN_GAP_UNITS game units (Baku's old town against the main straight), and
write an SVG that starts on the start line. Prints the sector fractions for
SectorConfig and saves review.png / widened.png / report.json.

Dev tool only, not shipped. Needs numpy, scipy and matplotlib.

  git clone https://github.com/bacinger/f1-circuits /path/to/f1-circuits
  python3 scripts/import_bacinger_tracks.py /path/to/f1-circuits/circuits OUT_DIR [--write]

Run it against the JSON of the *previous* geometry: once the SVGs and JSON
are regenerated, the fit is with the new data itself.
"""
import json, math, sys, os
import numpy as np
from scipy.spatial import cKDTree
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

REPO = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "CrownPrix", "CrownPrix Watch App")
BAC = sys.argv[1]
OUT = sys.argv[2]
WRITE_SVG = "--write" in sys.argv

SRC = dict(albertpark="au-1953", shanghai="cn-2004", suzuka="jp-1962", bahrain="bh-2002",
           jeddah="sa-2021", miami="us-2022", gillesvilleneuve="ca-1978", monaco="mc-1929",
           catalunya="es-1991", redbull="at-1969", silverstone="gb-1948", spa="be-1925",
           hungaroring="hu-1986", zandvoort="nl-1948", monza="it-1922", madring="es-2026",
           baku="az-2016", marinabay="sg-2008", americas="us-2012", hermanosrodriguez="mx-1962",
           interlagos="br-1940", lasvegas="us-2023", losail="qa-2004", abudhabi="ae-2009",
           portimao="pt-2008", istanbul="tr-2005", sepang="my-1999", imola="it-1953")
SVGNAME = dict(albertpark="AlbertPark", shanghai="Shanghai", suzuka="Suzuka", bahrain="Bahrain",
               jeddah="Jeddah", miami="Miami", gillesvilleneuve="GillesVilleneuve", monaco="Monaco",
               catalunya="Catalunya", redbull="RedBull", silverstone="Silverstone", spa="Spa",
               hungaroring="Hungaroring", zandvoort="Zandvoort", monza="Monza", madring="Madring",
               baku="Baku", marinabay="MarinaBay", americas="Americas", hermanosrodriguez="HermanosRodriguez",
               interlagos="Interlagos", lasvegas="LasVegas", losail="Losail", abudhabi="AbuDhabi",
               portimao="Portimao", istanbul="Istanbul", sepang="Sepang", imola="Imola")

# Degrees anticlockwise from north up, so each outline keeps the orientation of
# the official circuit map that the previous layouts followed. Measured by
# fitting the outline to the previous game track; circuits not listed stay
# north up (Istanbul's previous layout was a mirror image).
ROTATION = dict(abudhabi=-101, albertpark=46.5, americas=1.5, bahrain=92, baku=17.5, catalunya=-58, gillesvilleneuve=70, hermanosrodriguez=7, hungaroring=-51.5, interlagos=-90, jeddah=120, lasvegas=90, losail=62.5, madring=-90.5, marinabay=-1, monza=95, portimao=74.5, redbull=21, shanghai=-122, silverstone=-88.5, spa=92, suzuka=2, zandvoort=-178.5)


def sector_config():
    import re
    s = open(f"{REPO}/Sources/Config/SectorConfig.swift").read()
    out = {}
    for m in re.finditer(r'case "(\w+)":\s*return TrackLayout\(startOffset: ([\d.]+), sector1End: ([\d.]+), sector2End: ([\d.]+)\)', s):
        out[m.group(1)] = tuple(float(x) for x in m.group(2, 3, 4))
    return out


def resample(poly, n):
    """Equidistant points along a closed polyline, starting at poly[0]."""
    p = np.vstack([poly, poly[:1]])
    seg = np.linalg.norm(np.diff(p, axis=0), axis=1)
    cum = np.concatenate([[0], np.cumsum(seg)])
    t = np.linspace(0, cum[-1], n, endpoint=False)
    x = np.interp(t, cum, p[:, 0]); y = np.interp(t, cum, p[:, 1])
    return np.column_stack([x, y]), cum[-1]


def project(coords):
    lon0, lat0 = coords[0]
    k = math.cos(math.radians(lat0))
    R = 6371008.8
    pts = np.array([[math.radians(lo - lon0) * R * k, math.radians(la - lat0) * R] for lo, la in coords])
    if np.linalg.norm(pts[0] - pts[-1]) < 1e-6:
        pts = pts[:-1]
    return pts


def umeyama(src, dst):
    """Similarity (no reflection) mapping src->dst."""
    mu_s, mu_d = src.mean(0), dst.mean(0)
    a, b = src - mu_s, dst - mu_d
    U, S, Vt = np.linalg.svd(b.T @ a / len(src))
    D = np.eye(2)
    if np.linalg.det(U) * np.linalg.det(Vt) < 0:
        D[1, 1] = -1
    R = U @ D @ Vt
    scale = np.trace(np.diag(S) @ D) / a.var(0).sum()
    t = mu_d - scale * R @ mu_s
    return scale, R, t


def fit(old, new):
    tree = cKDTree(new)
    best = None
    for refl in (1, -1):
        o = old * np.array([refl, 1.0])
        oc = o - o.mean(0); nc = new - new.mean(0)
        s0 = math.sqrt((nc ** 2).sum(1).mean() / (oc ** 2).sum(1).mean())
        for deg in range(0, 360, 2):
            th = math.radians(deg)
            R = np.array([[math.cos(th), -math.sin(th)], [math.sin(th), math.cos(th)]])
            tr = (oc @ R.T) * s0 + new.mean(0)
            d = tree.query(tr)[0].mean()
            if best is None or d < best[0]:
                best = (d, refl, s0, R, new.mean(0) - s0 * (o.mean(0) @ R.T))
    _, refl, s, R, t = best
    o = old * np.array([refl, 1.0])
    for _ in range(60):
        tr = s * (o @ R.T) + t
        idx = tree.query(tr)[1]
        s, R, t = umeyama(o, new[idx])
    tr = s * (o @ R.T) + t
    d_on = tree.query(tr)[0]
    d_no = cKDTree(tr).query(new)[0]
    return tr, refl, d_on, d_no


MIN_GAP_UNITS = 44.0
UNITS_PER_METRE = 1.65  # GameConfig.unitsPerMetre


def game_gap(poly, tid):
    """Closest approach of non-neighbouring stretches, as the game will see it."""
    p, _ = resample(poly, 800)
    for _ in range(3):
        p = sum(np.roll(p, k, axis=0) for k in range(-2, 3)) / 5
    p = (p - (p.min(0) + p.max(0)) / 2) * UNITS_PER_METRE
    prs = cKDTree(p).query_pairs(120, output_type="ndarray")
    sep = np.abs(prs[:, 0] - prs[:, 1]); sep = np.minimum(sep, 800 - sep)
    prs = prs[sep >= 40]
    if len(prs) == 0:
        return 999.0
    d = np.linalg.norm(p[prs[:, 0]] - p[prs[:, 1]], axis=1)
    if tid == "suzuka":
        d = np.sort(d)[d.size // 50:] if d.size > 50 else d  # skip the crossover itself
        d = d[d > 10] if (d > 10).any() else d
    return float(d.min())


def widen(p, T, skip, crossing=False):
    """Push apart non-neighbouring stretches closer than T, with a smooth falloff."""
    p = p.copy(); m = len(p)
    step = np.linalg.norm(np.diff(p, axis=0), axis=1).mean()
    sigma = max(3, int(1.2 * T / step))
    k = np.arange(m); k = np.minimum(k, m - k)
    kernel = np.exp(-0.5 * (k / sigma) ** 2); kernel /= kernel.max()
    K = np.fft.rfft(kernel)
    protect = None
    if crossing:
        prs = cKDTree(p).query_pairs(T, output_type="ndarray")
        sep = np.abs(prs[:, 0] - prs[:, 1]); sep = np.minimum(sep, m - sep)
        prs = prs[sep >= skip]
        dd = np.linalg.norm(p[prs[:, 0]] - p[prs[:, 1]], axis=1)
        a, b = prs[np.argmin(dd)]
        protect = (p[a] + p[b]) / 2
    orig = p.copy()
    for _ in range(400):
        prs = cKDTree(p).query_pairs(T, output_type="ndarray")
        if len(prs) == 0: break
        sep = np.abs(prs[:, 0] - prs[:, 1]); sep = np.minimum(sep, m - sep)
        prs = prs[sep >= skip]
        if protect is not None and len(prs):
            mid = (p[prs[:, 0]] + p[prs[:, 1]]) / 2
            prs = prs[np.linalg.norm(mid - protect, axis=1) > 3 * T]
        if len(prs) == 0: break
        vec = p[prs[:, 0]] - p[prs[:, 1]]
        d = np.linalg.norm(vec, axis=1, keepdims=True)
        push = vec / d * (T - d) * 0.5
        disp = np.zeros_like(p); cnt = np.zeros(m)
        np.add.at(disp, prs[:, 0], push); np.add.at(disp, prs[:, 1], -push)
        np.add.at(cnt, prs[:, 0], 1); np.add.at(cnt, prs[:, 1], 1)
        disp /= np.maximum(cnt, 1)[:, None]
        sm = np.column_stack([np.fft.irfft(np.fft.rfft(disp[:, c]) * K, m) for c in range(2)])
        peak = np.abs(disp).max()
        if peak > 0:
            sm *= peak / max(np.abs(sm).max(), 1e-9) * 0.5
        p += sm
    return p, float(np.linalg.norm(p - orig, axis=1).max())


def main():
    cfg = sector_config()
    os.makedirs(OUT, exist_ok=True)
    report, panels = [], []
    for tid, src in SRC.items():
        gj = json.load(open(f"{BAC}/{src}.geojson"))
        feat = gj["features"][0]
        geom = feat["geometry"]
        coords = geom["coordinates"] if geom["type"] == "LineString" else geom["coordinates"][0]
        raw = project(coords)
        official = feat["properties"].get("length")
        dense, L = resample(raw, 6000)

        oldj = json.load(open(f"{REPO}/Resources/PreprocessedTracks/{tid}.json"))
        old = np.array([[p["x"], p["y"]] for p in oldj["points"]])
        n = len(old)
        off, s1, s2 = cfg.get(tid, (0.0, 0.333, 0.667))
        o = int(n * off)
        old = np.vstack([old[o:], old[:o]])  # game order: index 0 = start line

        tr, refl, d_on, d_no = fit(old, dense)
        tree = cKDTree(dense)
        idx_all = tree.query(tr)[1]
        # direction: how new indices advance as the old lap advances
        steps = (np.diff(idx_all) + 3000) % 6000 - 3000
        forward = np.median(steps) > 0
        i_start, i_s1, i_s2 = (idx_all[k] for k in (0, int(n * s1), int(n * s2)))

        order = dense if forward else dense[::-1]
        m = len(dense)
        def to_ord(i):
            return i if forward else m - 1 - i
        a0 = to_ord(i_start)
        seq = np.vstack([order[a0:], order[:a0]])
        f1 = ((to_ord(i_s1) - a0) % m) / m
        f2 = ((to_ord(i_s2) - a0) % m) / m

        # Pull apart stretches that sit closer than the game can draw.
        span = (seq.max(0) - seq.min(0)).max()
        T = MIN_GAP_UNITS / UNITS_PER_METRE
        seqw, moved = widen(seq, T, skip=int(m * 40 / 800), crossing=(tid == "suzuka"))
        cum = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(np.vstack([seqw, seqw[:1]]), axis=0), axis=1))])
        Lw = cum[-1]
        f1 = cum[int(round(f1 * m)) % m] / Lw
        f2 = cum[int(round(f2 * m)) % m] / Lw
        rv = seqw[::4]
        rv_l = Lw

        # signed area > 0 means anti-clockwise with y north
        area = 0.5 * np.sum(seq[:, 0] * np.roll(seq[:, 1], -1) - np.roll(seq[:, 0], -1) * seq[:, 1])
        rec = dict(id=tid, src=src, length_m=round(L), official_m=official,
                   fit_mean_m=round(float((d_on.mean() + d_no.mean()) / 2), 1),
                   fit_p95_m=round(float(np.percentile(np.concatenate([d_on, d_no]), 95)), 1),
                   fit_max_m=round(float(max(d_on.max(), d_no.max())), 1),
                   mirrored_before=bool(refl < 0), rotation="anticlockwise" if area > 0 else "clockwise",
                   old=(off, s1, s2), new=(0.0, round(float(f1), 4), round(float(f2), 4)),
                   widened_max_m=round(moved, 1), length_after_m=round(Lw),
                   gap_before=round(game_gap(seq[::4], tid), 1), gap_after=round(game_gap(seqw[::4], tid), 1))
        report.append(rec)
        panels.append((tid, seqw, tr, f1, f2, rec, seq))

        if WRITE_SVG:
            th = math.radians(ROTATION.get(tid, 0.0))
            rot = rv @ np.array([[math.cos(th), math.sin(th)], [-math.sin(th), math.cos(th)]])
            # SVG y points down; the pipeline flips it back.
            flip = rot * np.array([1.0, -1.0])
            mn = flip.min(0); pts = flip - mn; mx = pts.max(0)
            d = "M" + " L".join(f"{x:.2f} {y:.2f}" for x, y in pts) + " Z"
            svg = ('<?xml version="1.0" encoding="UTF-8"?>\n'
                   f'<!-- Source: https://github.com/bacinger/f1-circuits/blob/master/circuits/{src}.geojson (MIT). '
                   'Projected to metres (equirectangular at the first point), north up, '
                   f'then rotated {ROTATION.get(tid, 0.0):g} degrees anticlockwise to match the official circuit map. '
                   'Point order is the racing direction and starts on the start line, '
                   'carried over from the previous track data. -->\n'
                   f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {mx[0]:.2f} {mx[1]:.2f}">\n'
                   f'<path d="{d}" fill="none" stroke="black"/>\n</svg>\n')
            open(f"{REPO}/Resources/Track/RaceCircuit{SVGNAME[tid]}.svg", "w").write(svg)

    json.dump(report, open(f"{OUT}/report.json", "w"), indent=1)
    cols = 7
    rows = math.ceil(len(panels) / cols)
    fig, axes = plt.subplots(rows, cols, figsize=(cols * 4, rows * 4.3))
    for ax in axes.flat:
        ax.axis("off")
    for ax, (tid, seq, tr, f1, f2, rec, orig) in zip(axes.flat, panels):
        if rec['widened_max_m'] > 1:
            ax.plot(*np.vstack([orig, orig[:1]]).T, color='#999', lw=1, ls='--')
        ax.plot(*np.vstack([tr, tr[:1]]).T, color="#e0483e", lw=1, alpha=.6)
        ax.plot(*np.vstack([seq, seq[:1]]).T, color="#222", lw=1.4)
        m = len(seq)
        for f, c, lab in ((0, "#1a9e3f", "START"), (f1, "#2f6fe0", "S1"), (f2, "#e08a00", "S2")):
            p = seq[int(f * m) % m]; q = seq[(int(f * m) + 15) % m]
            ax.plot(*p, "o", color=c, ms=7)
            ax.annotate(lab, p, xytext=(5, 5), textcoords="offset points", color=c, fontsize=8, weight="bold")
        p = seq[0]; q = seq[40]
        ax.annotate("", q, p, arrowprops=dict(arrowstyle="->", color="#1a9e3f", lw=2))
        ax.set_aspect("equal")
        ax.set_title(f"{tid}  fit {rec['fit_mean_m']}m  widened {rec['widened_max_m']}m\n"
                     f"{rec['length_m']}m vs {rec['official_m']}m  S1 {rec['new'][1]:.3f} S2 {rec['new'][2]:.3f}", fontsize=8)
    fig.suptitle("black = new game track (bacinger, north up, close stretches widened), grey dashed = bacinger before widening, red = current game track", fontsize=12)
    fig.tight_layout()
    fig.savefig(f"{OUT}/review.png", dpi=110)
    wid = [pn for pn in panels if pn[5]["widened_max_m"] > 1]
    fig2, ax2 = plt.subplots(1, len(wid), figsize=(len(wid) * 7, 7.5))
    for ax, (tid, seq, tr, f1, f2, rec, orig) in zip(ax2, wid):
        ax.plot(*np.vstack([orig, orig[:1]]).T, color="#999", lw=1.2, ls="--", label="bacinger as is")
        ax.plot(*np.vstack([seq, seq[:1]]).T, color="#222", lw=1.6, label="widened (new game track)")
        ax.set_aspect("equal"); ax.axis("off")
        ax.set_title(f"{tid}: moved up to {rec['widened_max_m']}m, gap {rec['gap_before']} -> {rec['gap_after']} units", fontsize=11)
    ax2[0].legend(loc="lower left")
    fig2.tight_layout(); fig2.savefig(f"{OUT}/widened.png", dpi=110)
    for r in report:
        print(f"{r["id"]:18} gap {r["gap_before"]:6}->{r["gap_after"]:6} widened {r["widened_max_m"]:5}m fit mean {r['fit_mean_m']:6} p95 {r['fit_p95_m']:6} max {r['fit_max_m']:7}  "
              f"len {r['length_m']:5}/{r['official_m']}  {r['rotation']:13} mir={int(r['mirrored_before'])}  "
              f"old {r['old']} -> new {r['new']}")


main()
