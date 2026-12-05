#!/usr/bin/env python3
"""prof-sum.py [--skip S] [--mode MODE] FILE.csv ... [--mode MODE FILE.csv ...]

One row per profile written by prof-run.lua / prof-ground.lua, judged against the asset-route criteria for its pose mode
(dev/asset-proto/README.md). Stdlib only; run with python3 -I.

Mode: --mode applies to the files after it; without one, the mode comes from the file name (prof-<MODE>.csv,
prof-<MODE>-p70.csv). A file with no known mode is a usage error. Modes and what they are judged on:
  Off and the other pre-asset modes (Cycle Fall Step Orient Sink Hide SlidePose): BASE, metrics only, never judged
  Clip, ClipIK, ClipHold, Glide:  hips_p2p < 0.03 m, L and R rel < 0.10 m, axisZ < 0.5
  ClipLegs:                       L and R rel < 0.10 m, axisZ < 0.5 (the hips keep the vanilla bob by design: hips_p2p is
                                  reported, not judged; rel is foot Z minus hips Z, so it is the hips-relative foot motion)

Columns (prof-run.lua): dt, hips_z, L x.z, L y.z, L z.z, R x.z, R y.z, R z.z, Lfoot-hips z, Rfoot-hips z, L x.x, R x.x,
and (since 5 Dec) hips_x, hips_y. Rows are separated by ';' or newlines (the harness returns one ';'-joined line).

Moving interval: with hips_x/y present, the hips' horizontal speed (0.1 s smoothed) marks frames above 1.0 m/s as moving;
the longest moving interval is kept and --skip counts from ITS start (so the time before input starts, and any settling
after release, is never measured). Old files without hips_x/y use the whole file from t=0. The table shows the interval
(mv_from-mv_to, seconds from the file start).

Metrics, after dropping the first --skip seconds (default 0.10 s: the IK blend-in, docs/pose.md):
  hips_p2p   peak-to-peak of the hips slot's world Z (raw, as the 0.144 m baseline in docs/pose.md); hips_dt is the same
             after removing a straight-line trend (capsule lift/sink), shown for reference, not judged
  hips_hz    dominant frequency of the detrended hips Z, 0.3-6 Hz (DFT on the real, uneven frame times)
  L/R rel    range of each foot's world Z minus the hips' world Z
  axisZ      largest range, over both feet, of the world Z of the foot bone's local X axis (the docs/pose.md "foot axis")
A measured span under 0.8 s is SHORT (inconclusive, docs/method.md), never PASS or FAIL.

Exit status: 0 every file PASS or BASE; 1 any FAIL; 3 no FAIL but something SHORT or NO DATA (inconclusive);
2 usage error, unknown mode or unreadable file.
"""
import math
import sys

HIPS_MAX, REL_MAX, AXIS_MAX, MIN_DUR = 0.03, 0.10, 0.5, 0.8
MOVE_SPEED, SMOOTH_S = 1.0, 0.1
BASE_MODES = {"Off", "Cycle", "Fall", "Step", "Orient", "Sink", "Hide", "SlidePose"}
FULL_MODES = {"Clip", "ClipIK", "ClipHold", "Glide"}
LEGS_MODES = {"ClipLegs"}
MODES = BASE_MODES | FULL_MODES | LEGS_MODES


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


def moving_interval(t, rows):
    """(start, end) times of the longest run of frames whose smoothed horizontal hips speed is above MOVE_SPEED,
    or None when the rows carry no hips_x/y."""
    if not rows or any(len(r) < 14 for r in rows):
        return None
    n = len(rows)
    speed = [0.0] * n
    j = 0
    for i in range(n):
        while t[i] - t[j] > SMOOTH_S:
            j += 1
        dt = t[i] - t[j]
        if dt > 0:
            speed[i] = math.hypot(rows[i][12] - rows[j][12], rows[i][13] - rows[j][13]) / dt
    best, cur = None, None
    for i in range(n):
        if speed[i] > MOVE_SPEED:
            cur = (cur[0], t[i]) if cur else (t[i], t[i])
            if best is None or cur[1] - cur[0] > best[1] - best[0]:
                best = cur
        else:
            cur = None
    return best if best else (float("nan"), float("nan"))


def summarise(path, skip, mode):
    rows = load(path)
    t, acc = [], 0.0
    for r in rows:
        acc += r[0]
        t.append(acc)
    out = {"file": path, "frames": len(rows), "dur": acc, "mode": mode, "ok": False, "mv": None}
    mv = moving_interval(t, rows)
    out["mv"] = mv
    if mv is None:
        lo, hi = skip, float("inf")
    elif math.isnan(mv[0]):
        out["verdict"] = "NO DATA (never moving)"
        return out
    else:
        lo, hi = mv[0] + skip, mv[1]
    keep = [(a, r) for a, r in zip(t, rows) if lo < a <= hi]
    if len(keep) < 4:
        out["verdict"] = "NO DATA (too few frames)"
        return out
    tt = [a for a, _ in keep]
    rr = [r for _, r in keep]
    hips = [r[1] for r in rr]
    hd = detrend(tt, hips)
    span = tt[-1] - tt[0]
    out.update({
        "ok": True, "span": span,
        "hips_p2p": rng(hips), "hips_dt": rng(hd), "hips_hz": dominant_hz(tt, hd),
        "lrel": rng([r[8] for r in rr]), "rrel": rng([r[9] for r in rr]),
        "axis": max(rng([r[2] for r in rr]), rng([r[5] for r in rr])),
    })
    legs = [out["lrel"] < REL_MAX, out["rrel"] < REL_MAX, out["axis"] < AXIS_MAX]
    if mode in BASE_MODES:
        verdict = "BASE"
    elif span < MIN_DUR:
        verdict = "SHORT"
    elif mode in LEGS_MODES:
        verdict = "PASS" if all(legs) else "FAIL"
    else:
        verdict = "PASS" if all(legs) and out["hips_p2p"] < HIPS_MAX else "FAIL"
    out["verdict"] = verdict
    return out


def mode_from_name(path):
    name = path.rsplit("/", 1)[-1]
    if not name.startswith("prof-") or not name.endswith(".csv"):
        return None
    stem = name[len("prof-"):-len(".csv")]
    if stem.endswith("-p70"):
        stem = stem[:-len("-p70")]
    return stem if stem in MODES else None


def fmt_mv(mv):
    if mv is None:
        return "    (no xy)"
    if math.isnan(mv[0]):
        return "       none"
    return f"{mv[0]:5.2f}-{mv[1]:<5.2f}"


def main(argv):
    skip = 0.10
    mode = None
    jobs = []
    i = 0
    while i < len(argv):
        a = argv[i]
        if a in ("--skip", "--mode"):
            if i + 1 >= len(argv):
                print(f"prof-sum.py: {a} needs a value", file=sys.stderr)
                return 2
            v = argv[i + 1]
            if a == "--skip":
                try:
                    skip = float(v)
                except ValueError:
                    print(f"prof-sum.py: --skip {v!r} is not a number", file=sys.stderr)
                    return 2
                if skip < 0:
                    print("prof-sum.py: --skip must be >= 0", file=sys.stderr)
                    return 2
            else:
                if v not in MODES:
                    print(f"prof-sum.py: unknown mode {v!r} (known: {' '.join(sorted(MODES))})", file=sys.stderr)
                    return 2
                mode = v
            i += 2
            continue
        if a.startswith("-"):
            print(f"prof-sum.py: unknown option {a!r}", file=sys.stderr)
            return 2
        m = mode or mode_from_name(a)
        if m is None:
            print(f"prof-sum.py: no mode for {a!r}: name it prof-<MODE>.csv or pass --mode before it", file=sys.stderr)
            return 2
        jobs.append((a, m))
        i += 1
    if not jobs:
        print(__doc__, file=sys.stderr)
        return 2
    print(f"skip {skip:.2f} s after motion start; Clip/ClipIK/ClipHold/Glide: hips_p2p<{HIPS_MAX} rel<{REL_MAX} axisZ<{AXIS_MAX}; "
          f"ClipLegs: rel<{REL_MAX} axisZ<{AXIS_MAX} (hips not judged); Off etc: BASE; span<{MIN_DUR} s is SHORT")
    print(f"{'file':<26}{'mode':<9}{'frames':>7}{'dur_s':>7} {'moving_s':<11}{'span':>6}{'hips_p2p':>9}{'hips_dt':>8}{'hips_hz':>8}"
          f"{'L_rel':>7}{'R_rel':>7}{'axisZ':>7}  verdict")
    fail = inconclusive = unreadable = 0
    for path, m in jobs:
        try:
            s = summarise(path, skip, m)
        except OSError as e:
            print(f"{path:<26} unreadable: {e}")
            unreadable += 1
            continue
        name = path.rsplit("/", 1)[-1]
        head = f"{name:<26}{m:<9}{s['frames']:>7}{s['dur']:>7.2f} {fmt_mv(s['mv']):<11}"
        if not s["ok"]:
            print(f"{head}  {s['verdict']}")
            inconclusive += 1
            continue
        print(f"{head}{s['span']:>6.2f}{s['hips_p2p']:>9.3f}{s['hips_dt']:>8.3f}{s['hips_hz']:>8.2f}"
              f"{s['lrel']:>7.3f}{s['rrel']:>7.3f}{s['axis']:>7.2f}  {s['verdict']}")
        if s["verdict"] == "FAIL":
            fail += 1
        elif s["verdict"] == "SHORT":
            inconclusive += 1
    if unreadable:
        return 2
    if fail:
        return 1
    if inconclusive:
        return 3
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
