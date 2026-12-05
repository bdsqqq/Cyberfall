#!/usr/bin/env python3
"""prof2-sum.py [--judge still|moving|switch|sprint|gait|base] [--pinned L|R|LR|none] [--skip S] [--qualify S] [--writes N]
              [--sham SHAM.csv] [--export-run OUT.csv] FILE.csv ...

Judges prof2.lua profiles against the f1 plan's criteria (/tmp/cf-research/f1/plan.md, "measurement fixes first"). Stdlib
only; run with python3 -I. Options apply to every file after them (later options override earlier ones).

Columns (prof2.lua), one row per frame, ';' or newline separated:
   0 dt   1 t (s since load)   2 running (1 = Cyberfall wallrun frame)   3 air (CyberfallSystem.airborne: 1/0, -1 unreadable)
   4 mark (1 from the frame an experiment flagged, e3a.lua)   5 hips_x  6 hips_y  7 hips_z   8 player origin z
   9 vz (origin, m/s; nan across a gap)   10 horizontal speed (origin, m/s; nan across a gap)   11 Lfoot-hips z
  12 Rfoot-hips z   13 L hip-joint->foot distance   14 R same   15 L knee flexion deg   16 R same   17 L foot X-axis world z
  18 R same   19 flags (1 L triangle clamped, 2 R clamped, 4 gap before this row, 8 first row)   20 frames missed before
  21 sampler self-cost us. Columns 19-21 are optional (older files: flags 0).
Derived: hipsRel = hips_z - origin_z (the capsule's own arc removed).
Contiguity: a block is broken where consecutive rows are more than GAP_MAX (0.1 s) apart or a row has the gap flag; every
"block" below is such a contiguous block, chosen by ELAPSED time (last t - first t), not by row count.

Two outputs per file, never mixed: COVERAGE (did the trial produce the frames the criterion needs) and the CRITERION verdict
(what those frames show). The file verdict is the criterion verdict when coverage is OK, else NO COVERAGE.

--judge still (default; wallrun runs). Run = the longest contiguous running=1 block by elapsed time.
  coverage  OK when the run lasts >= --qualify seconds (default 1.5; 0 disables), else NO COVERAGE
  early  0.30-0.60 s after run start          (SHORT if under 0.25 s elapsed)
  late   >0.60 s after run start to run end   (SHORT if under 0.80 s elapsed)
  air    the longest contiguous airborne block outside the run (air=1, running=0, after --skip): reported, not judged
  Each window: PASS when all hold, else FAIL:
    hipsRel p2p <= 0.03 m
    foot-hips z range <= 0.08 m per foot, feet named in --pinned excluded (IK-pinned feet follow the wall, not the clip)
    hip->foot distance range <= 0.05 m AND knee flexion range <= 10 deg AND inside 20-70 deg per foot (same exclusion)
    foot X-axis world z range <= 0.2 per foot (same exclusion)
    a window where more than 10% of an unpinned foot's frames have a clamped knee triangle is INVALID (knee unmeasurable)
  Criterion: FAIL if early or late FAIL; else INVALID if either is INVALID; else SHORT if either is SHORT; else PASS.
--judge moving (E2b standing speed probe: does a playerLocomotion write make standing legs walk?). Frames after --skip.
  standing check: no airborne frame, median horizontal speed < 0.3 m/s, hips x/y drift < 0.3 m, else NOT STANDING.
  coverage: >= 20 frames and >= 1.5 s contiguous, else NO COVERAGE. --writes N (the probe's write count): 0 -> INVALID.
  The block is cut into 0.5 s sub-windows; per sub-window the max foot-hips z range over both feet.
  PASS (steady win) when >= 80% of sub-windows reach 0.15 m; FAIL (never) when the whole block's range <= 0.02 m;
  else FLICKER (some movement, not sustained). The fraction is printed.
--judge switch (E3a: does a mid-stride wrapper switch change the gait?). Needs --sham SHAM.csv (same protocol, mark set,
  no wrapper toggle) for a PASS; without it the verdict is EXPLORATORY at best.
  walk check (each file): every frame from PRE_NEED before the first mark=1 frame to POST_NEED after it is contiguous, on
  the ground, and >= 95% of them have horizontal speed in 0.3-2.5 m/s (floor AND ceiling, before AND after), else
  NOT WALKING. Gait period P from the autocorrelation of Lfoot-hips z before the mark (0.4-2.0 s).
  score: for post offsets 0, 0.1, 0.2, 0.3 s after the mark, the RMS difference (hipsRel, Lrel, Rrel) between the 0.6 s
  window there and the same window one period earlier, minus the same measure for the last 0.6 s before the mark against
  one period before it. Phase-matched: an unchanged periodic gait scores ~0 whatever the window phase.
  PASS when the real mean score exceeds the sham's mean by more than max(0.01 m, 3 x the sham's spread over offsets);
  FAIL otherwise. The mark is when CET queued the event, not when the graph applied it; the offsets cover ~0.3 s of delay.
--judge sprint (E1a ground probe): the last 2.0 s of the longest contiguous block with horizontal speed > 3 m/s. PASS when
  both feet's foot-hips z range <= 0.15 m, else FAIL; NO COVERAGE when that block is under 1.5 s.
--judge gait (recovery check after a writer step: do the legs walk normally on the ground again?). The longest contiguous
  grounded block (air != 1) with horizontal speed 1.0-8.0 m/s; NO COVERAGE under 1.0 s. PASS when both feet's foot-hips z
  range >= 0.15 m (a normal stride; standing/held pose stays under it), else FAIL.
--judge base: metrics of the whole file, never judged (controls).
--skip S: drop the first S seconds for air/moving/sprint/base/switch. It does NOT move the still run windows (they are
  anchored at run start).
--export-run OUT.csv: write the run frames of the (last) file in prof-run.lua's column layout (dt, hips_z, six zeros,
  Lrel, Rrel) for fingerprint.py.

Exit status: 0 every file PASS or BASE; 1 any FAIL; 3 no FAIL but something SHORT, FLICKER, INVALID, NO COVERAGE,
NOT STANDING, NOT WALKING, EXPLORATORY or NO DATA; 2 usage error or unreadable file. Line 2 of the output ends with the file
verdict; "  coverage ..." and "  criterion ..." lines follow for scripts.
"""
import math
import sys

HIPS_MAX, REL_MAX, DIST_MAX, AXIS_MAX, FLEXR_MAX = 0.03, 0.08, 0.05, 0.2, 10.0
FLEX_LO, FLEX_HI = 20.0, 70.0
EARLY, LATE0 = (0.30, 0.60), 0.60
MIN_EARLY, MIN_LATE, MIN_AIR = 0.25, 0.80, 0.25
QUALIFY = 1.5
CLAMP_MAX = 0.10
GAP_MAX = 0.10
MOVE_WIN, MOVE_NEVER, MOVE_SUB, MOVE_FRAC, MOVE_N, MOVE_SPAN = 0.15, 0.02, 0.5, 0.8, 20, 1.5
STAND_HS, STAND_DRIFT = 0.3, 0.3
SW_W, SW_OFFS, SW_MIN, SW_K = 0.6, (0.0, 0.1, 0.2, 0.3), 0.01, 3.0
SW_PMIN, SW_PMAX = 0.4, 2.0
WALK_LO, WALK_HI, WALK_FRAC = 0.3, 2.5, 0.95
NCOL = 19
SPRINT_SPEED, SPRINT_WIN, SPRINT_MAX, SPRINT_MIN = 3.0, 2.0, 0.15, 1.5
JUDGES = ("still", "moving", "switch", "sprint", "gait", "base")
GAIT_LO, GAIT_HI, GAIT_MIN, GAIT_REL = 1.0, 8.0, 1.0, 0.15
INCONCLUSIVE = ("SHORT", "FLICKER", "INVALID", "NO COVERAGE", "NOT STANDING", "NOT WALKING", "EXPLORATORY", "NO DATA")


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
            while len(vals) < 22:
                vals.append(0.0)
            rows.append(vals)
    return rows


def fin(xs):
    return [x for x in xs if x == x and abs(x) != float("inf")]


def rng(xs):
    xs = fin(xs)
    return max(xs) - min(xs) if xs else float("nan")


def mean(xs):
    xs = fin(xs)
    return sum(xs) / len(xs) if xs else float("nan")


def median(xs):
    xs = sorted(fin(xs))
    if not xs:
        return float("nan")
    n = len(xs)
    return xs[n // 2] if n % 2 else 0.5 * (xs[n // 2 - 1] + xs[n // 2])


def sd(xs):
    xs = fin(xs)
    if len(xs) < 2:
        return 0.0
    m = sum(xs) / len(xs)
    return math.sqrt(sum((x - m) ** 2 for x in xs) / (len(xs) - 1))


def span(rows):
    return rows[-1][1] - rows[0][1] if len(rows) >= 2 else 0.0


def gap(a, b):
    return b[1] - a[1] > GAP_MAX or (int(b[19]) & 4) != 0


def blocks(rows, pred):
    """Contiguous blocks (lists of rows) where pred holds."""
    out, cur = [], []
    for r in rows:
        if pred(r) and (not cur or not gap(cur[-1], r)):
            cur.append(r)
        else:
            if cur:
                out.append(cur)
            cur = [r] if pred(r) else []
    if cur:
        out.append(cur)
    return out


def longest(rows, pred):
    bl = blocks(rows, pred)
    return max(bl, key=span) if bl else None


def metrics(rows, pinned):
    """The criteria over rows. Returns a dict with values, failed criteria and invalid feet."""
    hr = [r[7] - r[8] for r in rows]
    m = {"n": len(rows), "span": span(rows), "hips_rel": rng(hr), "hips_rel_mean": mean(hr)}
    fails, invalid = [], []
    if m["hips_rel"] > HIPS_MAX:
        fails.append("hips")
    for side, rel, dist, flex, ax, bit in (("L", 11, 13, 15, 17, 1), ("R", 12, 14, 16, 18, 2)):
        m[side + "rel"] = rng([r[rel] for r in rows])
        good = [r for r in rows if not (int(r[19]) & bit)]
        m[side + "clamp"] = len(rows) - len(good)
        m[side + "dist"] = rng([r[dist] for r in good])
        fl = fin([r[flex] for r in good]) or [float("nan")]
        m[side + "flex"] = (min(fl), max(fl))
        m[side + "ax"] = rng([r[ax] for r in rows])
        if side in pinned:
            continue
        if m[side + "rel"] > REL_MAX:
            fails.append(side + "rel")
        if rows and m[side + "clamp"] > CLAMP_MAX * len(rows):
            invalid.append(side + "clamp")
        elif m[side + "dist"] > DIST_MAX or min(fl) < FLEX_LO or max(fl) > FLEX_HI or max(fl) - min(fl) > FLEXR_MAX:
            fails.append(side + "knee")
        if m[side + "ax"] > AXIS_MAX:
            fails.append(side + "axis")
    m["fails"] = fails
    m["invalid"] = invalid
    return m


def wverdict(m):
    return "FAIL" if m["fails"] else ("INVALID" if m["invalid"] else "PASS")


def fmt_m(name, m, verdict):
    if m is None:
        return f"  {name:<6}{'':>5}  {verdict}"
    extra = m["fails"] + m["invalid"]
    return (f"  {name:<6}{m['n']:>5}{m['span']:>6.2f}{m['hips_rel']:>8.3f}{m['Lrel']:>7.3f}{m['Rrel']:>7.3f}"
            f"{m['Ldist']:>7.3f}{m['Rdist']:>7.3f}{m['Lflex'][0]:>5.0f}-{m['Lflex'][1]:<4.0f}{m['Rflex'][0]:>4.0f}-{m['Rflex'][1]:<4.0f}"
            f"{m['Lax']:>6.2f}{m['Rax']:>6.2f}{m['Lclamp']:>4d}/{m['Rclamp']:<4d} {verdict}" + (f" ({','.join(extra)})" if extra else ""))


HEAD = (f"  {'window':<6}{'n':>5}{'span':>6}{'hipsRel':>8}{'L_rel':>7}{'R_rel':>7}{'L_dist':>7}{'R_dist':>7}"
        f"{'L_flex':>10}{'R_flex':>9}{'L_ax':>6}{'R_ax':>6} clampL/R verdict")


def after_skip(rows, skip):
    return [r for r in rows if r[1] - rows[0][1] >= skip]


def quality(rows):
    gaps = sum(1 for r in rows if int(r[19]) & 4)
    miss = int(sum(r[20] for r in rows))
    costs = fin([r[21] for r in rows if r[21] > 0])
    c = f", sampler {mean(costs):.0f} us mean / {max(costs):.0f} max" if costs else ""
    return f"  quality: {gaps} gap rows, {miss} missed frames{c}"


# Each judge returns (coverage_ok, coverage_text, criterion, lines, run_rows)

def judge_still(rows, pinned, opt):
    run = longest(rows, lambda r: r[2] >= 0.5)
    if run is None:
        return False, "NO COVERAGE no running=1 frame", "NO DATA", [], None
    t0, d = run[0][1], span(run)
    q = opt["qualify"]
    cov = d >= q
    covtxt = f"{'OK' if cov else 'NO COVERAGE'} run_s={d:.3f} frames={len(run)} need>={q:.2f}"
    nruns = len(blocks(rows, lambda r: r[2] >= 0.5))
    lines = [f"  run {d:.3f} s ({len(run)} frames, {nruns} running block(s)) from t={t0:.2f}; max vz {max(fin([r[9] for r in run]) or [0]):.2f}, "
             f"min vz {min(fin([r[9] for r in run]) or [0]):.2f}, mean speed {mean([r[10] for r in run]):.2f} m/s", HEAD]
    out = {}
    for name, lo, hi, mind in (("early", EARLY[0], EARLY[1], MIN_EARLY), ("late", LATE0, float("inf"), MIN_LATE)):
        w = [r for r in run if lo <= r[1] - t0 < hi]
        if len(w) < 3 or span(w) < mind:
            out[name] = "SHORT"
            lines.append(fmt_m(name, metrics(w, pinned) if len(w) >= 2 else None, "SHORT"))
            continue
        m = metrics(w, pinned)
        out[name] = wverdict(m)
        lines.append(fmt_m(name, m, out[name]))
    sk = rows[0][1] + opt["skip"]
    air = longest(rows, lambda r: r[3] >= 0.5 and r[2] < 0.5 and r[1] >= sk)
    if air and len(air) >= 3 and span(air) >= MIN_AIR:
        m = metrics(air, pinned)
        lines.append(fmt_m("air", m, wverdict(m).lower() + " (contiguous, reported, not judged)"))
    else:
        lines.append(fmt_m("air", None, "SHORT (no contiguous airborne block >= 0.25 s outside the run, or air unreadable)"))
    vals = out.values()
    crit = "FAIL" if "FAIL" in vals else "INVALID" if "INVALID" in vals else "SHORT" if "SHORT" in vals else "PASS"
    return cov, covtxt, crit, lines, run


def judge_moving(rows, pinned, opt):
    w = after_skip(rows, opt["skip"])
    blk = longest(w, lambda r: True) or []
    lines = []
    if opt["writes"] is not None:
        lines.append(f"  probe writes {opt['writes']}")
    hs_med = median([r[10] for r in blk])
    drift = max(rng([r[5] for r in blk]), rng([r[6] for r in blk])) if blk else float("nan")
    nair = sum(1 for r in blk if r[3] >= 0.5)
    lines.append(f"  standing: median speed {hs_med:.3f} m/s (< {STAND_HS}), hips drift {drift:.3f} m (< {STAND_DRIFT}), airborne frames {nair}")
    cov = len(blk) >= MOVE_N and span(blk) >= MOVE_SPAN
    covtxt = f"{'OK' if cov else 'NO COVERAGE'} block_s={span(blk):.3f} frames={len(blk)} need>={MOVE_N} frames, >={MOVE_SPAN} s"
    if not blk or len(blk) < 2:
        return False, covtxt, "NO DATA", lines, None
    m = metrics(blk, pinned)
    top = max(m["Lrel"], m["Rrel"])
    t0, subs = blk[0][1], []
    k = 0
    while t0 + (k + 1) * MOVE_SUB <= blk[-1][1] + 1e-9:
        sw = [r for r in blk if t0 + k * MOVE_SUB <= r[1] < t0 + (k + 1) * MOVE_SUB]
        if len(sw) >= 2:
            subs.append(max(rng([r[11] for r in sw]), rng([r[12] for r in sw])))
        k += 1
    frac = sum(1 for s in subs if s >= MOVE_WIN) / len(subs) if subs else 0.0
    if opt["writes"] == 0:
        crit = "INVALID"
    elif not (nair == 0 and hs_med < STAND_HS and drift < STAND_DRIFT):
        crit = "NOT STANDING"
    elif len(subs) >= 3 and frac >= MOVE_FRAC:
        crit = "PASS"
    elif top <= MOVE_NEVER:
        crit = "FAIL"
    else:
        crit = "FLICKER"
    lines += [HEAD, fmt_m("all", m, crit),
              f"  steady: {sum(1 for s in subs if s >= MOVE_WIN)}/{len(subs)} sub-windows of {MOVE_SUB} s reach {MOVE_WIN} m "
              f"(fraction {frac:.2f}, need {MOVE_FRAC}); whole-block max foot-hips z range {top:.3f} (never <= {MOVE_NEVER})"]
    return cov, covtxt, crit, lines, None


def interp(rows, col, t):
    """Linear interpolation of column col at time t (rows sorted by t); None outside."""
    if not rows or t < rows[0][1] or t > rows[-1][1]:
        return None
    lo, hi = 0, len(rows) - 1
    while hi - lo > 1:
        mid = (lo + hi) // 2
        if rows[mid][1] <= t:
            lo = mid
        else:
            hi = mid
    a, b = rows[lo], rows[hi]
    va = a[7] - a[8] if col == "hr" else a[col]
    vb = b[7] - b[8] if col == "hr" else b[col]
    if b[1] == a[1]:
        return va
    return va + (vb - va) * (t - a[1]) / (b[1] - a[1])


def period(rows, t_lo, t_hi):
    dt = 0.01
    ys = []
    t = t_lo
    while t <= t_hi:
        v = interp(rows, 11, t)
        if v is not None:
            ys.append(v)
        t += dt
    if len(ys) < int(2 * SW_PMIN / dt):
        return float("nan")
    m = sum(ys) / len(ys)
    ys = [y - m for y in ys]
    best, best_c = float("nan"), -2.0
    for lag in range(int(SW_PMIN / dt), min(int(SW_PMAX / dt), len(ys) // 2) + 1):
        a, b = ys[:-lag], ys[lag:]
        na = math.sqrt(sum(x * x for x in a)); nb = math.sqrt(sum(x * x for x in b))
        if na == 0 or nb == 0:
            continue
        c = sum(x * y for x, y in zip(a, b)) / (na * nb)
        if c > best_c:
            best, best_c = lag * dt, c
    return best if best_c > 0.3 else float("nan")


def resid(rows, t_a, t_b, w):
    """RMS over hipsRel, Lrel, Rrel of window [t_a, t_a+w] minus window [t_b, t_b+w], sampled every 10 ms."""
    acc, n = 0.0, 0
    t = 0.0
    while t <= w + 1e-9:
        for col in ("hr", 11, 12):
            a, b = interp(rows, col, t_a + t), interp(rows, col, t_b + t)
            if a is None or b is None:
                return float("nan")
            acc += (a - b) ** 2
            n += 1
        t += 0.01
    return math.sqrt(acc / n) if n else float("nan")


def switch_scores(rows, skip):
    """(status, detail, scores, period) for one E3a-style file."""
    rows = after_skip(rows, skip)
    k = next((i for i, r in enumerate(rows) if r[4] >= 0.5), None)
    if k is None:
        return "NO DATA", "no mark=1 frame", [], float("nan")
    ts = rows[k][1]
    p_est = period(rows, ts - 2.5, ts)
    p_use = p_est if p_est == p_est else SW_PMAX
    pre_need = SW_W + p_use + 0.1
    post_need = max(SW_OFFS) + SW_W + 0.05
    win = [r for r in rows if ts - pre_need <= r[1] <= ts + post_need]
    seg = longest(win, lambda r: True) or []
    contiguous = bool(seg) and len(seg) == len(win) and seg[0][1] <= ts - pre_need + GAP_MAX and seg[-1][1] >= ts + post_need - GAP_MAX
    pre = [r for r in win if r[1] < ts]
    post = [r for r in win if r[1] >= ts]
    def okfrac(ws):
        hs = [r[10] for r in ws]
        good = sum(1 for v in hs if v == v and WALK_LO <= v <= WALK_HI)
        return good / len(hs) if hs else 0.0
    fpre, fpost = okfrac(pre), okfrac(post)
    nair = sum(1 for r in win if r[3] >= 0.5)
    detail = (f"mark t={ts:.2f}; period {p_est:.2f} s; walking pre {fpre:.2f} post {fpost:.2f} of frames in {WALK_LO}-{WALK_HI} m/s "
              f"(need {WALK_FRAC}); speed pre {mean([r[10] for r in pre]):.2f} post {mean([r[10] for r in post]):.2f}; "
              f"airborne {nair}; contiguous {'yes' if contiguous else 'no'} over -{pre_need:.2f}..+{post_need:.2f} s")
    if p_est != p_est:
        return "NOT WALKING", detail + "; no gait period before the mark", [], p_est
    if not contiguous or nair or fpre < WALK_FRAC or fpost < WALK_FRAC:
        return "NOT WALKING", detail, [], p_est
    base = resid(rows, ts - SW_W, ts - SW_W - p_est, SW_W)
    scores = [resid(rows, ts + o, ts + o - p_est, SW_W) - base for o in SW_OFFS]
    if any(s != s for s in scores) or base != base:
        return "NOT WALKING", detail + "; windows out of range", [], p_est
    return "OK", detail + f"; pre-vs-pre residual {base:.4f}", scores, p_est


def judge_switch(rows, pinned, opt):
    st, det, sc, _ = switch_scores(rows, opt["skip"])
    lines = [f"  real: {det}"]
    if st != "OK":
        return st != "NO DATA", f"{st} real trial", st, lines, None
    lines.append("  real scores " + " ".join(f"{s:+.4f}" for s in sc) + f" (mean {mean(sc):+.4f})")
    if not opt["sham"]:
        return True, "OK real walking; no sham", "EXPLORATORY", lines + ["  no --sham: a PASS needs the sham trial"], None
    try:
        srows = load(opt["sham"])
    except OSError as e:
        return False, f"NO COVERAGE sham unreadable: {e}", "NO COVERAGE", lines, None
    sst, sdet, ssc, _ = switch_scores(srows, opt["skip"])
    lines.append(f"  sham: {sdet}")
    if sst != "OK":
        return False, f"NO COVERAGE sham {sst}", "NO COVERAGE", lines, None
    lines.append("  sham scores " + " ".join(f"{s:+.4f}" for s in ssc) + f" (mean {mean(ssc):+.4f}, sd {sd(ssc):.4f})")
    thr = max(SW_MIN, SW_K * sd(ssc))
    diff = mean(sc) - mean(ssc)
    crit = "PASS" if diff > thr else "FAIL"
    lines.append(f"  real - sham {diff:+.4f} m vs threshold {thr:.4f} (max({SW_MIN}, {SW_K:.0f} x sham sd)) -> {crit}")
    return True, "OK real and sham walking", crit, lines, None


def judge_sprint(rows, pinned, opt):
    blk = longest(after_skip(rows, opt["skip"]), lambda r: r[10] == r[10] and r[10] > SPRINT_SPEED)
    if not blk or len(blk) < 2:
        return False, "NO COVERAGE no contiguous frames above 3 m/s", "NO DATA", [], None
    cov = span(blk) >= SPRINT_MIN
    w = [r for r in blk if blk[-1][1] - r[1] <= SPRINT_WIN]
    m = metrics(w, pinned)
    top = max(m["Lrel"], m["Rrel"])
    crit = "PASS" if top <= SPRINT_MAX else "FAIL"
    covtxt = f"{'OK' if cov else 'NO COVERAGE'} sprint_s={span(blk):.3f} frames={len(blk)} need>={SPRINT_MIN}"
    return cov, covtxt, crit, [HEAD, fmt_m("sprint", m, crit + f" (max foot-hips z range {top:.3f}; pass <= {SPRINT_MAX})")], None


def judge_gait(rows, pinned, opt):
    blk = longest(after_skip(rows, opt["skip"]), lambda r: r[3] < 0.5 and r[10] == r[10] and GAIT_LO <= r[10] <= GAIT_HI)
    if not blk or len(blk) < 2:
        return False, "NO COVERAGE no contiguous grounded frames at 1-8 m/s", "NO DATA", [], None
    cov = span(blk) >= GAIT_MIN
    m = metrics(blk, "")
    low = min(m["Lrel"], m["Rrel"])
    crit = "PASS" if low >= GAIT_REL else "FAIL"
    covtxt = f"{'OK' if cov else 'NO COVERAGE'} gait_s={span(blk):.3f} frames={len(blk)} need>={GAIT_MIN}"
    return cov, covtxt, crit, [HEAD, fmt_m("gait", m, crit + f" (min foot-hips z range {low:.3f}; pass >= {GAIT_REL})")], None


def judge_base(rows, pinned, opt):
    w = after_skip(rows, opt["skip"])
    if len(w) < 2:
        return False, "NO COVERAGE too few frames", "NO DATA", [], None
    m = metrics(w, pinned)
    run = longest(rows, lambda r: r[2] >= 0.5)
    extra = f"  longest running block {span(run):.3f} s" if run else "  no running frames"
    return True, "OK", "BASE", [HEAD, fmt_m("all", m, "BASE"), extra], None


def main(argv):
    opt = {"judge": "still", "pinned": "", "skip": 0.0, "qualify": QUALIFY, "writes": None, "sham": None}
    export = None
    jobs = []
    i = 0
    while i < len(argv):
        a = argv[i]
        if a in ("--judge", "--pinned", "--skip", "--export-run", "--qualify", "--writes", "--sham"):
            if i + 1 >= len(argv):
                print(f"prof2-sum.py: {a} needs a value", file=sys.stderr)
                return 2
            v = argv[i + 1]
            if a == "--judge":
                if v not in JUDGES:
                    print(f"prof2-sum.py: unknown judge {v!r} (known: {' '.join(JUDGES)})", file=sys.stderr)
                    return 2
                opt["judge"] = v
            elif a == "--pinned":
                if v not in ("L", "R", "LR", "RL", "none"):
                    print("prof2-sum.py: --pinned takes L, R, LR or none", file=sys.stderr)
                    return 2
                opt["pinned"] = "" if v == "none" else v
            elif a in ("--skip", "--qualify"):
                try:
                    x = float(v)
                except ValueError:
                    x = -1.0
                if x < 0:
                    print(f"prof2-sum.py: {a} {v!r} must be a number >= 0", file=sys.stderr)
                    return 2
                opt[a[2:]] = x
            elif a == "--writes":
                try:
                    opt["writes"] = int(v)
                except ValueError:
                    opt["writes"] = None if v in ("", "none") else -1
                if opt["writes"] is not None and opt["writes"] < 0:
                    print(f"prof2-sum.py: --writes {v!r} must be an integer >= 0 or none", file=sys.stderr)
                    return 2
            elif a == "--sham":
                opt["sham"] = v
            else:
                export = v
            i += 2
            continue
        if a.startswith("-"):
            print(f"prof2-sum.py: unknown option {a!r}", file=sys.stderr)
            return 2
        jobs.append((a, dict(opt)))
        i += 1
    if not jobs:
        print(__doc__, file=sys.stderr)
        return 2
    print(f"criteria: hipsRel p2p<={HIPS_MAX} foot-hips<={REL_MAX} hip-foot dist<={DIST_MAX} flex {FLEX_LO:.0f}-{FLEX_HI:.0f} "
          f"range<={FLEXR_MAX:.0f} axisZ<={AXIS_MAX}; windows early {EARLY[0]}-{EARLY[1]} s, late >{LATE0} s after run start")
    fail = inconclusive = unreadable = 0
    fns = {"still": judge_still, "moving": judge_moving, "switch": judge_switch, "sprint": judge_sprint, "gait": judge_gait, "base": judge_base}
    for path, o in jobs:
        j = o["judge"]
        try:
            rows = load(path)
        except OSError as e:
            print(f"{path}: unreadable: {e}")
            unreadable += 1
            continue
        name = path.rsplit("/", 1)[-1]
        if not rows:
            print(f"{name} [{j}] 0 frames  NO DATA")
            print("  coverage NO COVERAGE 0 frames")
            print("  criterion NO DATA")
            inconclusive += 1
            continue
        cov, covtxt, crit, lines, run = fns[j](rows, o["pinned"], o)
        v = crit if cov else "NO COVERAGE"
        pin = o["pinned"]
        print(f"{name} [{j}{' pinned=' + pin if pin else ''}] {len(rows)} frames {span(rows):.2f} s  {v}")
        print(f"  coverage {covtxt}")
        print(f"  criterion {crit}")
        print(quality(rows))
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
