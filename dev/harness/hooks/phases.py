#!/usr/bin/env python3
"""phases.py CSV MARKS [--cut NAME OUT.csv] -> per-phase leg ranges of one prof2.lua capture (f1 E1a / E1b hooks).

MARKS is a file of "NAME=ROW" lines written by the hooks: ROW is prof2's PF2_N (frames stored so far) read in the same Lua
call that did the phase's action, so phase NAME covers rows ROW .. next ROW - 1 (the last phase runs to the end). Marks with
ROW < 0 (profiler not loaded) are skipped. Columns as prof2-sum.py (0 dt, 1 t, 7 hips_z, 8 origin z, 10 horizontal speed,
11/12 L/R foot-hips z, 15/16 knee flexion).

Per phase, over all its rows and over its last 1.0 s ("tail", the steady state after any blend): frames, span, mean
horizontal speed, hipsRel p2p (hips_z - origin_z), L/R foot-hips z range, L/R knee flexion range, L/R foot-hips z mean. Informational, never judged:
run-f1.sh judges the hook's OUT.csv. --cut NAME OUT.csv writes phase NAME's rows to OUT.csv (same row format) so a judge
sees that phase alone. --entered BASE PHASE prints whether PHASE's tail moved the feet off BASE's tail (a state change
seen in the legs): "likely" when either foot's foot-hips z mean shifts by more than ENTER_DZ (0.08 m, UNCALIBRATED: the
stock thruster tuck should lift the feet far more; the held fall_loop stance less), else "unclear". Stdlib only; run with python3 -I. Exit 0, or 2 on a usage or read error / unknown --cut phase.
"""
import sys

TAIL = 1.0
ENTER_DZ = 0.08


def load(path):
    with open(path) as f:
        text = f.read().strip()
    if text.startswith("OK "):
        text = text[3:]
    raw, rows = [], []
    for chunk in text.replace("\n", ";").split(";"):
        chunk = chunk.strip()
        if not chunk:
            continue
        try:
            vals = [float(x) for x in chunk.split(",")]
        except ValueError:
            continue
        if len(vals) >= 19:
            raw.append(chunk)
            rows.append(vals)
    return raw, rows


def rng(xs):
    xs = [x for x in xs if x == x]
    return max(xs) - min(xs) if xs else float("nan")


def mean(xs):
    xs = [x for x in xs if x == x]
    return sum(xs) / len(xs) if xs else float("nan")


def stats(rows):
    if not rows:
        return "     0 frames"
    span = rows[-1][1] - rows[0][1]
    return (f"{len(rows):>6} {span:>6.2f} {mean([r[10] for r in rows]):>6.2f} {rng([r[7] - r[8] for r in rows]):>8.3f}"
            f" {rng([r[11] for r in rows]):>6.3f} {rng([r[12] for r in rows]):>6.3f} {rng([r[15] for r in rows]):>7.1f}"
            f" {rng([r[16] for r in rows]):>7.1f} {mean([r[11] for r in rows]):>7.3f} {mean([r[12] for r in rows]):>7.3f}")


def tail_of(rows):
    return [r for r in rows if rows and rows[-1][1] - r[1] <= TAIL]


def main(argv):
    cut = None
    entered = None
    if "--entered" in argv:
        i = argv.index("--entered")
        if len(argv) < i + 3:
            print("phases.py: --entered needs BASE PHASE", file=sys.stderr)
            return 2
        entered = (argv[i + 1], argv[i + 2])
        argv = argv[:i] + argv[i + 3:]
    if "--cut" in argv:
        i = argv.index("--cut")
        if len(argv) < i + 3:
            print("phases.py: --cut needs NAME OUT.csv", file=sys.stderr)
            return 2
        cut = (argv[i + 1], argv[i + 2])
        argv = argv[:i] + argv[i + 3:]
    if len(argv) != 2:
        print(__doc__.splitlines()[0], file=sys.stderr)
        return 2
    try:
        raw, rows = load(argv[0])
        marks = []
        with open(argv[1]) as f:
            for line in f:
                line = line.strip()
                if "=" not in line:
                    continue
                name, _, n = line.rpartition("=")
                try:
                    n = int(n)
                except ValueError:
                    continue
                if n >= 0:
                    marks.append((name, n))
    except OSError as e:
        print(f"phases.py: {e}", file=sys.stderr)
        return 2
    marks.sort(key=lambda m: m[1])
    print(f"{argv[0]}: {len(rows)} rows, {len(marks)} phases")
    print(f"  {'phase':<18}{'part':<5}{'n':>6} {'span':>6} {'speed':>6} {'hipsRel':>8} {'L_rel':>6} {'R_rel':>6} {'L_flex':>7} {'R_flex':>7} {'L_mean':>7} {'R_mean':>7}")
    seg = {}
    for i, (name, a) in enumerate(marks):
        b = marks[i + 1][1] if i + 1 < len(marks) else len(rows)
        part = rows[a:b]
        seg[name] = (a, b)
        tail = [r for r in part if part and part[-1][1] - r[1] <= TAIL]
        print(f"  {name:<18}{'all':<5}{stats(part)}")
        print(f"  {'':<18}{'tail':<5}{stats(tail)}")
    if entered:
        for n in entered:
            if n not in seg:
                print(f"phases.py: no phase {n!r} (have: {' '.join(seg)})", file=sys.stderr)
                return 2
        a = tail_of(rows[seg[entered[0]][0]:seg[entered[0]][1]])
        b = tail_of(rows[seg[entered[1]][0]:seg[entered[1]][1]])
        dl = mean([r[11] for r in b]) - mean([r[11] for r in a])
        dr = mean([r[12] for r in b]) - mean([r[12] for r in a])
        dh = mean([r[7] - r[8] for r in b]) - mean([r[7] - r[8] for r in a])
        verdict = "likely" if max(abs(dl), abs(dr)) > ENTER_DZ else "unclear"
        print(f"  entered {entered[0]}->{entered[1]}: foot-hips z mean shift L {dl:+.3f} R {dr:+.3f}, hipsRel {dh:+.3f} -> {verdict}"
              f" (threshold {ENTER_DZ} m, uncalibrated)")
    if cut:
        if cut[0] not in seg:
            print(f"phases.py: no phase {cut[0]!r} (have: {' '.join(seg)})", file=sys.stderr)
            return 2
        a, b = seg[cut[0]]
        with open(cut[1], "w") as f:
            f.write(";".join(raw[a:b]) + "\n")
        print(f"  cut {cut[0]} rows {a}..{b - 1} -> {cut[1]}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
