#!/usr/bin/env python3
"""prof2-sum.py [--judge still|moving|switch|base] [--pinned L|R|LR] [--skip S] [--export-run OUT.csv] FILE.csv ...

Judges prof2.lua profiles against the f1 plan's criteria (/tmp/cf-research/f1/plan.md, "measurement fixes first"). Stdlib
only; run with python3 -I. Options apply to every file after them (later options override earlier ones).

Columns (prof2.lua), one row per frame, ';' or newline separated:
   0 dt   1 t (s since load)   2 running (1 = Cyberfall wallrun frame)   3 air (CyberfallSystem.airborne: 1/0, -1 unreadable)
   4 mark (1 from the frame an experiment flagged, e3a.lua)   5 hips_x  6 hips_y  7 hips_z   8 player origin z
   9 vz (origin z per frame, m/s)   10 horizontal speed (origin, m/s)   11 Lfoot-hips z   12 Rfoot-hips z
  13 L hip-joint->foot distance   14 R same   15 L knee flexion deg   16 R knee flexion deg   17 L foot X-axis world z   18 R same
Derived: hipsRel = hips_z - origin_z (the capsule's own arc removed).

--judge still (default; wallrun runs). Windows from the first frame of the longest running=1 block ("run start"):
  early  0.30-0.60 s after run start          (SHORT if under 0.25 s of frames)
  late   >0.60 s after run start to run end   (SHORT if under 0.80 s, i.e. a run under ~1.4 s)
  air    airborne frames outside the run (air=1, running=0): the vanilla jump/fall clips around it (SHORT under 0.25 s)
  Each window: PASS when all hold, else FAIL:
    hipsRel p2p <= 0.03 m
    foot-hips z range <= 0.08 m per foot, feet named in --pinned excluded (IK-pinned feet follow the wall, not the clip)
    hip->foot distance range <= 0.05 m per foot, and knee flexion inside 20-70 deg over the window (same exclusion)
    foot X-axis world z range <= 0.2 per foot (same exclusion)
  File verdict: FAIL if early or late FAIL; SHORT if neither FAILs and either is SHORT; else PASS. air is reported only.
--judge moving (E2b standing speed probe: does a playerLocomotion write make standing legs walk?). Whole file after --skip:
  max foot-hips z range over both feet: >= 0.15 m PASS (the write wins), 0.02-0.15 FLICKER, <= 0.02 FAIL (never).
--judge switch (E3a: does a mid-stride wrapper switch change the clip?). pre = up to 1.0 s before the first mark=1 frame,
  post = the first 0.30 s from it, late = 0.30-1.30 s after it. PASS (swapped mid-clip) when within post the mean hipsRel
  shifts >= 0.01 m or either foot's mean foot-hips z shifts >= 0.02 m against pre; FAIL otherwise; SHORT if pre < 0.5 s or
  post < 0.25 s, or when pre's mean speed is over 2.5 m/s (not the slow walk sickLocomotion replaces). late's cadence (dominant 0.3-6 Hz of Lfoot-hips z) is printed beside pre's. Thresholds are provisional.
--judge sprint (E1a ground probe): the last 2.0 s of frames with horizontal speed > 3 m/s. PASS when both feet's foot-hips z
  range <= 0.15 m (the thrusters loop holds the legs; sprint control >= 0.40 m), else FAIL; SHORT under 1.5 s of sprint.
--judge base: metrics of the whole file, never judged (controls, e.g. E1a without the feature).
--export-run OUT.csv: write the running frames of the (last) file in prof-run.lua's column layout (dt, hips_z, six zeros,
  Lrel, Rrel) for fingerprint.py.

Exit status (as prof-sum.py): 0 every file PASS or BASE; 1 any FAIL; 3 no FAIL but something SHORT, FLICKER or NO DATA;
2 usage error or unreadable file.
"""
import math
import sys

HIPS_MAX, REL_MAX, DIST_MAX, AXIS_MAX = 0.03, 0.08, 0.05, 0.2
FLEX_LO, FLEX_HI = 20.0, 70.0
EARLY, LATE0 = (0.30, 0.60), 0.60
MIN_EARLY, MIN_LATE, MIN_AIR = 0.25, 0.80, 0.25
MOVE_WIN, MOVE_NEVER = 0.15, 0.02
SW_PRE, SW_POST, SW_LATE = 1.0, 0.30, 1.30
SW_HIPS, SW_FOOT = 0.01, 0.02
NCOL = 19
SPRINT_SPEED, SPRINT_WIN, SPRINT_MAX, SPRINT_MIN = 3.0, 2.0, 0.15, 1.5
WALK_MAX = 2.5
JUDGES = ("still", "moving", "switch", "sprint", "base")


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
        if len(vals) >= NCOL:
            rows.append(vals)
    return rows


def rng(xs):
    return max(xs) - min(xs) if xs else float("nan")


def mean(xs):
    return sum(xs) / len(xs) if xs else float("nan")


def dominant_hz(t, y):
    if len(t) < 8 or t[-1] <= t[0]:
        return float("nan")
    m = mean(y)
    y = [v - m for v in y]
    best, best_p, f = float("nan"), -1.0, 0.3
    while f <= 6.0:
        w = 2 * math.pi * f
        re = sum(v * math.cos(w * a) for a, v in zip(t, y))
        im = sum(v * math.sin(w * a) for a, v in zip(t, y))
        p = re * re + im * im
        if p > best_p:
            best, best_p = f, p
        f += 0.05
    return best


def longest_block(rows, pred):
    """(first, last) indices of the longest run of consecutive rows where pred holds, or None."""
    best, cur = None, None
    for i, r in enumerate(rows):
        if pred(r):
            cur = (cur[0], i) if cur else (i, i)
            if best is None or cur[1] - cur[0] > best[1] - best[0]:
                best = cur
        else:
            cur = None
    return best


def metrics(rows, pinned):
    """The four criteria over rows. Returns a dict with values and the list of failed criteria."""
    hr = [r[7] - r[8] for r in rows]
    m = {"n": len(rows), "span": rows[-1][1] - rows[0][1] if rows else 0.0, "hips_rel": rng(hr), "hips_rel_mean": mean(hr)}
    fails = []
    if m["hips_rel"] > HIPS_MAX:
        fails.append("hips")
    for side, rel, dist, flex, ax in (("L", 11, 13, 15, 17), ("R", 12, 14, 16, 18)):
        m[side + "rel"] = rng([r[rel] for r in rows])
        m[side + "dist"] = rng([r[dist] for r in rows])
        fl = [r[flex] for r in rows]
        m[side + "flex"] = (min(fl), max(fl))
        m[side + "ax"] = rng([r[ax] for r in rows])
        if side in pinned:
            continue
        if m[side + "rel"] > REL_MAX:
            fails.append(side + "rel")
        if m[side + "dist"] > DIST_MAX or min(fl) < FLEX_LO or max(fl) > FLEX_HI:
            fails.append(side + "knee")
        if m[side + "ax"] > AXIS_MAX:
            fails.append(side + "axis")
    m["fails"] = fails
    return m


def fmt_m(name, m, verdict):
    if m is None:
        return f"  {name:<6}{'':>5}  {verdict}"
    return (f"  {name:<6}{m['n']:>5}{m['span']:>6.2f}{m['hips_rel']:>8.3f}{m['Lrel']:>7.3f}{m['Rrel']:>7.3f}"
            f"{m['Ldist']:>7.3f}{m['Rdist']:>7.3f}{m['Lflex'][0]:>5.0f}-{m['Lflex'][1]:<4.0f}{m['Rflex'][0]:>4.0f}-{m['Rflex'][1]:<4.0f}"
            f"{m['Lax']:>6.2f}{m['Rax']:>6.2f}  {verdict}" + (f" ({','.join(m['fails'])})" if m["fails"] else ""))


HEAD = (f"  {'window':<6}{'n':>5}{'span':>6}{'hipsRel':>8}{'L_rel':>7}{'R_rel':>7}{'L_dist':>7}{'R_dist':>7}"
        f"{'L_flex':>10}{'R_flex':>9}{'L_ax':>6}{'R_ax':>6}  verdict")


def judge_still(rows, pinned, skip):
    blk = longest_block(rows, lambda r: r[2] >= 0.5)
    if blk is None:
        return "NO DATA", ["  no running=1 frame (no wallrun in this profile)"], None
    t0, t1 = rows[blk[0]][1], rows[blk[1]][1]
    run = rows[blk[0]:blk[1] + 1]
    lines = [f"  run {t1 - t0:.2f} s ({blk[1] - blk[0] + 1} frames) from t={t0:.2f}; max vz {max(r[9] for r in run):.2f}, "
             f"min vz {min(r[9] for r in run):.2f}, mean speed {mean([r[10] for r in run]):.2f} m/s", HEAD]
    out = {}
    for name, lo, hi, mind in (("early", EARLY[0], EARLY[1], MIN_EARLY), ("late", LATE0, float("inf"), MIN_LATE)):
        w = [r for r in run if lo <= r[1] - t0 < hi]
        if len(w) < 4 or w[-1][1] - w[0][1] < mind:
            out[name] = "SHORT"
            lines.append(fmt_m(name, metrics(w, pinned) if len(w) >= 2 else None, "SHORT"))
            continue
        m = metrics(w, pinned)
        out[name] = "FAIL" if m["fails"] else "PASS"
        lines.append(fmt_m(name, m, out[name]))
    air = [r for r in rows if r[3] >= 0.5 and r[2] < 0.5 and r[1] >= rows[0][1] + skip]
    if len(air) >= 4 and air[-1][1] - air[0][1] >= MIN_AIR:
        m = metrics(air, pinned)
        lines.append(fmt_m("air", m, ("fail" if m["fails"] else "pass") + " (reported, not judged)"))
    else:
        lines.append(fmt_m("air", None, "SHORT (no airborne frames outside the run, or air column unreadable)"))
    if "FAIL" in out.values():
        v = "FAIL"
    elif "SHORT" in out.values():
        v = "SHORT"
    else:
        v = "PASS"
    return v, lines, run


def after_skip(rows, skip):
    return [r for r in rows if r[1] - rows[0][1] >= skip]


def judge_moving(rows, pinned, skip):
    w = after_skip(rows, skip)
    if len(w) < 4:
        return "NO DATA", ["  too few frames"], None
    m = metrics(w, pinned)
    top = max(m["Lrel"], m["Rrel"])
    v = "PASS" if top >= MOVE_WIN else ("FAIL" if top <= MOVE_NEVER else "FLICKER")
    return v, [HEAD, fmt_m("all", m, v + f" (max foot-hips z range {top:.3f}; win >= {MOVE_WIN}, never <= {MOVE_NEVER})")], None


def judge_switch(rows, pinned, skip):
    k = next((i for i, r in enumerate(rows) if r[4] >= 0.5), None)
    if k is None:
        return "NO DATA", ["  no mark=1 frame (e3a.lua never flagged the switch)"], None
    ts = rows[k][1]
    pre = [r for r in rows[:k] if ts - r[1] <= SW_PRE and r[1] - rows[0][1] >= skip]
    post = [r for r in rows[k:] if r[1] - ts < SW_POST]
    late = [r for r in rows[k:] if SW_POST <= r[1] - ts < SW_LATE]
    lines = [HEAD]
    for name, w in (("pre", pre), ("post", post), ("late", late)):
        lines.append(fmt_m(name, metrics(w, pinned) if len(w) >= 2 else None, ""))
    if len(pre) < 4 or pre[-1][1] - pre[0][1] < 0.5 or len(post) < 3 or post[-1][1] - post[0][1] < 0.25 - 1e-9:
        return "SHORT", lines + ["  SHORT: need >= 0.5 s before the mark and >= 0.25 s after it"], None
    pre_speed = mean([r[10] for r in pre])
    if pre_speed > WALK_MAX:
        return "SHORT", lines + [f"  SHORT: mean speed before the mark {pre_speed:.2f} m/s > {WALK_MAX}: not a slow walk"], None
    dh = mean([r[7] - r[8] for r in post]) - mean([r[7] - r[8] for r in pre])
    dl = mean([r[11] for r in post]) - mean([r[11] for r in pre])
    dr = mean([r[12] for r in post]) - mean([r[12] for r in pre])
    hz_pre = dominant_hz([r[1] for r in pre], [r[11] for r in pre])
    hz_late = dominant_hz([r[1] for r in late], [r[11] for r in late]) if len(late) >= 8 else float("nan")
    changed = abs(dh) >= SW_HIPS or abs(dl) >= SW_FOOT or abs(dr) >= SW_FOOT
    v = "PASS" if changed else "FAIL"
    lines.append(f"  within {SW_POST:.2f} s: d hipsRel mean {dh:+.3f} (>= {SW_HIPS}), d Lrel mean {dl:+.3f}, d Rrel mean {dr:+.3f} "
                 f"(>= {SW_FOOT}); cadence pre {hz_pre:.2f} Hz, late {hz_late:.2f} Hz -> {v}")
    return v, lines, None


def judge_sprint(rows, pinned, skip):
    fast = [r for r in after_skip(rows, skip) if r[10] > SPRINT_SPEED]
    if len(fast) < 4:
        return "NO DATA", ["  no frame above 3 m/s"], None
    w = [r for r in fast if fast[-1][1] - r[1] <= SPRINT_WIN]
    m = metrics(w, pinned)
    top = max(m["Lrel"], m["Rrel"])
    if w[-1][1] - w[0][1] < SPRINT_MIN:
        v = "SHORT"
    else:
        v = "PASS" if top <= SPRINT_MAX else "FAIL"
    return v, [HEAD, fmt_m("sprint", m, v + f" (max foot-hips z range {top:.3f}; pass <= {SPRINT_MAX})")], None


def judge_base(rows, pinned, skip):
    w = after_skip(rows, skip)
    if len(w) < 2:
        return "NO DATA", ["  too few frames"], None
    m = metrics(w, pinned)
    blk = longest_block(rows, lambda r: r[2] >= 0.5)
    extra = f"  running block {rows[blk[1]][1] - rows[blk[0]][1]:.2f} s" if blk else "  no running frames"
    return "BASE", [HEAD, fmt_m("all", m, "BASE"), extra], None


def main(argv):
    judge, pinned, skip, export = "still", "", 0.0, None
    jobs = []
    i = 0
    while i < len(argv):
        a = argv[i]
        if a in ("--judge", "--pinned", "--skip", "--export-run"):
            if i + 1 >= len(argv):
                print(f"prof2-sum.py: {a} needs a value", file=sys.stderr)
                return 2
            v = argv[i + 1]
            if a == "--judge":
                if v not in JUDGES:
                    print(f"prof2-sum.py: unknown judge {v!r} (known: {' '.join(JUDGES)})", file=sys.stderr)
                    return 2
                judge = v
            elif a == "--pinned":
                if v not in ("L", "R", "LR", "RL", "none"):
                    print("prof2-sum.py: --pinned takes L, R, LR or none", file=sys.stderr)
                    return 2
                pinned = "" if v == "none" else v
            elif a == "--skip":
                try:
                    skip = float(v)
                except ValueError:
                    skip = -1.0
                if skip < 0:
                    print(f"prof2-sum.py: --skip {v!r} must be a number >= 0", file=sys.stderr)
                    return 2
            else:
                export = v
            i += 2
            continue
        if a.startswith("-"):
            print(f"prof2-sum.py: unknown option {a!r}", file=sys.stderr)
            return 2
        jobs.append((a, judge, pinned, skip))
        i += 1
    if not jobs:
        print(__doc__, file=sys.stderr)
        return 2
    print(f"criteria: hipsRel p2p<={HIPS_MAX} foot-hips<={REL_MAX} hip-foot dist<={DIST_MAX} flex {FLEX_LO:.0f}-{FLEX_HI:.0f} "
          f"axisZ<={AXIS_MAX}; windows early {EARLY[0]}-{EARLY[1]} s, late >{LATE0} s after run start")
    fail = inconclusive = unreadable = 0
    fns = {"still": judge_still, "moving": judge_moving, "switch": judge_switch, "sprint": judge_sprint, "base": judge_base}
    for path, j, pin, sk in jobs:
        try:
            rows = load(path)
        except OSError as e:
            print(f"{path}: unreadable: {e}")
            unreadable += 1
            continue
        name = path.rsplit("/", 1)[-1]
        if not rows:
            print(f"{name} [{j}] 0 frames  NO DATA")
            inconclusive += 1
            continue
        v, lines, run = fns[j](rows, pin, sk)
        print(f"{name} [{j}{' pinned=' + pin if pin else ''}] {len(rows)} frames {rows[-1][1] - rows[0][1]:.2f} s  {v}")
        for line in lines:
            print(line)
        if export and run:
            with open(export, "w") as f:
                for r in run:
                    f.write(f"{r[0]:.4f},{r[7]:.4f},0,0,0,0,0,0,{r[11]:.4f},{r[12]:.4f}\n")
            print(f"  exported {len(run)} running frames to {export}")
        if v == "FAIL":
            fail += 1
        elif v not in ("PASS", "BASE"):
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
