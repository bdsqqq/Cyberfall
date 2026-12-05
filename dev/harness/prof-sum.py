#!/usr/bin/env python3
# prof-sum.py [--skip S] FILE.csv ...  -> one row per profile written by prof-run.lua / prof-ground.lua, PASS/FAIL against the
# asset-route thresholds (dev/asset-proto/README.md). Stdlib only; run with python3 -I.
#
# Columns (prof-run.lua): dt, hips_z, L x.z, L y.z, L z.z, R x.z, R y.z, R z.z, Lfoot-hips z, Rfoot-hips z, L x.x, R x.x.
# Rows are separated by ';' or newlines (the harness returns one ';'-joined line).
#
# Metrics, after dropping the first --skip seconds (default 0.10 s: the IK blend-in, docs/pose.md):
#   hips_p2p   peak-to-peak of the hips slot's world Z (raw, as the 0.144 m baseline in docs/pose.md); hips_dt is the same
#              after removing a straight-line trend (capsule lift/sink), shown for reference, not judged
#   hips_hz    dominant frequency of the detrended hips Z, 0.3-6 Hz (DFT on the real, uneven frame times)
#   L/R rel    range of each foot's world Z minus the hips' world Z
#   axisZ      largest range, over both feet, of the world Z of the foot bone's local X axis (the docs/pose.md "foot axis")
# Thresholds: hips_p2p < 0.03 m, L and R rel < 0.10 m, axisZ < 0.5. Runs under 0.8 s are marked SHORT (docs/method.md).
import math
import sys

HIPS_MAX, REL_MAX, AXIS_MAX, MIN_DUR = 0.03, 0.10, 0.5, 0.8


def load(path):
    with open(path) as f:
        text = f.read().strip()
    if text.startswith("OK "):
        text = text[3:]
    rows = []
    for chunk in text.replace("\n", ";").split(";"):
        chunk = chunk.strip()
        if not chunk:
            continue
        try:
            vals = [float(x) for x in chunk.split(",")]
        except ValueError:
            continue
        if len(vals) >= 10:
            rows.append(vals)
    return rows


def rng(xs):
    return max(xs) - min(xs) if xs else float("nan")


def detrend(t, y):
    n = len(t)
    mt, my = sum(t) / n, sum(y) / n
    var = sum((a - mt) ** 2 for a in t)
    b = sum((a - mt) * (c - my) for a, c in zip(t, y)) / var if var > 0 else 0.0
    return [c - my - b * (a - mt) for a, c in zip(t, y)]


def dominant_hz(t, y):
    span = t[-1] - t[0]
    if len(t) < 8 or span <= 0:
        return float("nan")
    best, best_p = float("nan"), -1.0
    f = 0.3
    while f <= 6.0:
        w = 2 * math.pi * f
        re = sum(v * math.cos(w * a) for a, v in zip(t, y))
        im = sum(v * math.sin(w * a) for a, v in zip(t, y))
        p = re * re + im * im
        if p > best_p:
            best, best_p = f, p
        f += 0.05
    return best


def summarise(path, skip):
    rows = load(path)
    t, acc = [], 0.0
    for r in rows:
        acc += r[0]
        t.append(acc)
    dur = acc
    keep = [(a, r) for a, r in zip(t, rows) if a > skip]
    if len(keep) < 4:
        return {"file": path, "frames": len(rows), "dur": dur, "ok": False}
    tt = [a for a, _ in keep]
    rr = [r for _, r in keep]
    hips = [r[1] for r in rr]
    hd = detrend(tt, hips)
    out = {
        "file": path, "frames": len(rows), "dur": dur, "ok": True,
        "hips_p2p": rng(hips), "hips_dt": rng(hd), "hips_hz": dominant_hz(tt, hd),
        "lrel": rng([r[8] for r in rr]), "rrel": rng([r[9] for r in rr]),
        "axis": max(rng([r[2] for r in rr]), rng([r[5] for r in rr])),
    }
    checks = [out["hips_p2p"] < HIPS_MAX, out["lrel"] < REL_MAX, out["rrel"] < REL_MAX, out["axis"] < AXIS_MAX]
    out["verdict"] = "PASS" if all(checks) else "FAIL"
    if dur < MIN_DUR:
        out["verdict"] += " SHORT"
    return out


def main(argv):
    skip = 0.10
    files = []
    i = 0
    while i < len(argv):
        if argv[i] == "--skip":
            skip = float(argv[i + 1])
            i += 2
            continue
        files.append(argv[i])
        i += 1
    if not files:
        print(__doc__ or "usage: prof-sum.py [--skip S] FILE.csv ...", file=sys.stderr)
        return 2
    print(f"skip {skip:.2f} s; thresholds hips_p2p<{HIPS_MAX} rel<{REL_MAX} axisZ<{AXIS_MAX}; dur<{MIN_DUR} s is SHORT")
    print(f"{'file':<28}{'frames':>7}{'dur_s':>7}{'hips_p2p':>9}{'hips_dt':>8}{'hips_hz':>8}{'L_rel':>7}{'R_rel':>7}{'axisZ':>7}  verdict")
    bad = 0
    for path in files:
        try:
            s = summarise(path, skip)
        except OSError as e:
            print(f"{path:<28} unreadable: {e}")
            bad += 1
            continue
        name = path.rsplit("/", 1)[-1]
        if not s["ok"]:
            print(f"{name:<28}{s['frames']:>7}{s['dur']:>7.2f}  too few frames  NO DATA")
            bad += 1
            continue
        print(f"{name:<28}{s['frames']:>7}{s['dur']:>7.2f}{s['hips_p2p']:>9.3f}{s['hips_dt']:>8.3f}{s['hips_hz']:>8.2f}"
              f"{s['lrel']:>7.3f}{s['rrel']:>7.3f}{s['axis']:>7.2f}  {s['verdict']}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
