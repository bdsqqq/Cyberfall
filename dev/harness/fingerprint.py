#!/usr/bin/env python3
"""Fit Cyberfall prof-run CSV to raw first-person body clips (stdlib only).

python3 -I fingerprint.py prof-Off.csv female
Run --help for input paths and the optional two-segment search. Heights in meters.
"""
import argparse
import bisect
import csv
import json
import math
import sys
from pathlib import Path

sys.dont_write_bytecode = True  # importing the repo helpers must not write there
NAMES = '''jump_sprint jump_0 jump_90 jump_180 jump_270 jump_idle fall_jog jump_double
fpp_sprint_0 fpp_sprint_left fpp_sprint_right fpp_jog_0 fpp_walk_fast_0 fpp_walk_slow_0
jump_loop_0 jump_loop_090 jump_loop_180 jump_loop_270 fall_loop
thrusters_start thrusters_loop thrusters_end'''.split()
RATES = [i / 25 for i in range(20, 31)]


def read_prof(path):
    rows = []
    for row in csv.reader(path.read_text().replace(';', '\n').splitlines()):
        if not row or row[0].strip().lower() == 'dt':
            continue
        if row[-1] == '':
            row.pop()
        try:
            dt, h, l, r = (float(row[i]) for i in (0, 1, 8, 9))
            if dt <= 0 or not all(map(math.isfinite, (dt, h, l, r))):
                raise ValueError
        except (IndexError, ValueError):
            raise SystemExit('expected prof-run columns: dt, hips_z, 6 basis axes, Lrel, Rrel, ...')
        rows.append((rows[-1][0]+dt if rows else 0., h, l, r))
    if len(rows) < 3:
        raise SystemExit('need at least 3 frames')
    return tuple(zip(*rows))


def knee(a, b, c):
    u, v = [x-y for x,y in zip(a,b)], [x-y for x,y in zip(c,b)]
    d = sum(x*y for x,y in zip(u,v)) / (math.hypot(*u)*math.hypot(*v))
    return math.degrees(math.acos(max(-1., min(1., d))))


class Clip:
    def __init__(self, name, source, dur, samples):
        self.name, self.source, self.dur, self.rows = name, source, dur, samples
        self.loop = name.startswith(('fpp_', 'jump_loop_')) or name in ('fall_loop', 'thrusters_loop')
        self.scale = (len(samples)-1)/dur

    def sample(self, seconds):
        if self.loop and not 0 <= seconds <= self.dur:
            seconds %= self.dur
        pos = min(len(self.rows)-1, max(0., seconds*self.scale))
        k = min(len(self.rows)-2, int(pos))
        a,b = self.rows[k],self.rows[k+1]
        f = pos-k
        return a[0]+f*(b[0]-a[0]), a[1]+f*(b[1]-a[1]), a[2]+f*(b[2]-a[2])


def load(root, body):
    import fk
    import animbuf as ab
    rig = fk.Rig(root / f'characters/entities/player/player_{dict(male="man", female="woman")[body]}_skeleton.rig.json')
    ids = [rig.I[n] for n in ('Hips', 'LeftUpLeg', 'LeftLeg', 'LeftFoot', 'RightUpLeg', 'RightLeg', 'RightFoot')]
    for aset in ('locomotion', 'exploration'):
        with (root / f'animations/player/{body}/body/player_{aset}.anims.json').open() as fp:
            entries = json.load(fp)['Data']['RootChunk']['animations']
        for e in entries:
            a = e['Data']['animation']['Data']
            name = a['name']['$value']
            if name not in NAMES:
                continue
            b = a['animBuffer']['Data']
            ch = ab.channels(ab.decode(b, ab.raw_bytes(b)))
            dur = a['duration']
            n = math.ceil(120*dur)
            table = []
            for i in range(n+1):
                p = rig.model(ch, i/n)
                h, lu, lk, lf, ru, rk, rf = (p[j][0] for j in ids)
                table.append((h[2], lf[2]-h[2], rf[2]-h[2], knee(lu,lk,lf), knee(ru,rk,rf)))
            yield Clip(name, aset, dur, table)


def span(v):
    return max(v)-min(v)


def centered_sse(sum2, total, n):
    return max(0., sum2-total*total/n)


def offset_grid(lo, hi):
    intervals = max(1, math.ceil((hi-lo)/.016))
    return (lo+(hi-lo)*i/intervals for i in range(intervals+1))


def coarse(clip, t, h, l, r, splits):
    """Sweep absolute time intercept; track both mirrors and every valid split."""
    n = len(t)
    whole = [(math.inf, 0., 0.)]*3
    pre, post = [{}, {}], [{}, {}]
    for rate in RATES:
        offsets = list(offset_grid(0., clip.dur))
        if splits and not clip.loop:
            offsets += list(offset_grid(-rate*t[max(splits)], 0.))[:-1]
        for off in offsets:
            i = bisect.bisect_left(t, (-off-1e-10)/rate) if not clip.loop else 0
            j = bisect.bisect_right(t, (clip.dur-off+1e-10)/rate) if not clip.loop else n
            if i >= j or (i and j < n) or (not splits and (i or j < n)):
                continue
            a,b,c,d = 0.,0.,0.,0.
            prefix = []
            for k in range(i,j):
                hp,x,y = clip.sample(off+rate*t[k])
                a += (x-l[k])**2 + (y-r[k])**2
                b += (y-l[k])**2 + (x-r[k])**2
                if i == 0 and j == n:
                    dz = h[k]-hp
                    c += dz*dz
                    d += dz
                if splits:
                    prefix.append((a,b))
            if i == 0 and j == n:
                for m, value in enumerate((a, b, centered_sse(c,d,n))):
                    if value < whole[m][0]:
                        whole[m] = (value, rate, off)
            for s in splits:
                if s < i or s > j:
                    continue
                for m, (left, total) in enumerate(zip(prefix[s-i-1] if s>i else (0.,0.), (a,b))):
                    if i == 0 and (s not in pre[m] or left < pre[m][s][0]):
                        pre[m][s] = (left, rate, off)
                    if j == n and (s not in post[m] or total-left < post[m][s][0]):
                        post[m][s] = (total-left, rate, off+rate*t[s])
    return whole, pre, post


def refine(clip, t, h, l, r, mode, seed):
    """Local multiresolution search around a grid seed using segment-local time."""
    def cost(rate, off):
        a,b = 0.,0.
        for k, s in enumerate(t):
            hz,x,y = clip.sample(off+rate*s)
            if mode == 2:
                dz = h[k]-hz
                a += dz*dz
                b += dz
            elif mode == 1:
                a += (y-l[k])**2+(x-r[k])**2
            else:
                a += (x-l[k])**2+(y-r[k])**2
        return centered_sse(a,b,len(t)) if mode == 2 else a

    best = seed
    for dr, ds, width in ((.01,.004,5), (.002,.001,5), (.0004,.0002,5), (.00008,.00004,5)):
        _, r0,s0 = best
        for i in range(-width,width+1):
            rate = max(.8, min(1.2, r0+i*dr))
            hi = clip.dur if clip.loop else clip.dur-rate*t[-1]
            if hi < 0:
                continue
            for j in range(-width,width+1):
                off = (s0+j*ds)%clip.dur if clip.loop else max(0.,min(hi,s0+j*ds))
                val = cost(rate,off)
                if val < best[0]:
                    best = val,rate,off
    return best


def hips_residual(clip, fit, t, h):
    _, rate, off = fit
    hz = [clip.sample(off+rate*s)[0] for s in t]
    residual = [a-b for a,b in zip(h,hz)]
    n = len(h)
    err = centered_sse(sum(x*x for x in residual),sum(residual),n)
    return f'hip asset p2p={span(hz)*1000:.1f} mm, hip RMS after Z shift={math.sqrt(err/n)*1000:.1f} mm'


def run(args):
    sys.path.insert(0, str(args.tools.resolve()))
    t,h,l,r = read_prof(args.csv)
    n = len(t)
    hip0 = math.sqrt(centered_sse(sum(x*x for x in h),sum(h),n)/n)*1000
    foot0 = math.sqrt(sum(centered_sse(sum(x*x for x in z),sum(z),n) for z in (l,r))/(2*n))*1000
    print(f'{args.csv.name}, {args.body}: {n} frames, {t[-1]:.4f} s first-to-last; '
          f'hip/L/R p2p {1000*span(h):.1f}/{1000*span(l):.1f}/{1000*span(r):.1f} mm; '
          f'constant baselines: feet {foot0:.2f} mm, hip {hip0:.2f} mm')
    clips = list(load(args.root, args.body))
    missing = set(NAMES) - {clip.name for clip in clips}
    if missing:
        print('missing:', ', '.join(sorted(missing)))
    if args.stats:
        print('clip source seconds hips_p2p_mm Lrel_m Rrel_m Lknee_deg Rknee_deg')
        for c in sorted(clips,key=lambda c:NAMES.index(c.name)):
            hz,lf,rf,lk,rk = zip(*c.rows)
            print(f'{c.name} {c.source} {c.dur:.3f} {1000*span(hz):.1f} '
                  f'{min(lf):.3f}..{max(lf):.3f} {min(rf):.3f}..{max(rf):.3f} '
                  f'{min(lk):.1f}..{max(lk):.1f} {min(rk):.1f}..{max(rk):.1f}')
    splits = {s for s in range(2,n-1) if t[s-1]>=.20 and t[-1]-t[s]>=.20} if args.two else set()
    fits, prefixes, suffixes = [], {}, {}
    for c in clips:
        whole, pre, post = coarse(c,t,h,l,r,splits)
        fits.append((c, [refine(c,t,h,l,r,m,fit) if math.isfinite(fit[0]) else fit for m,fit in enumerate(whole)]))
        for side, dest in ((pre,prefixes),(post,suffixes)):
            for m in (0,1):
                for s, fit in side[m].items():
                    dest.setdefault((m,s),[]).append((fit,c))
    def line(fit, count):
        val,rate,phase = fit
        return f'{1000*math.sqrt(val/count):7.2f} {phase:7.4f} {rate:7.4f}' if math.isfinite(val) else '     --      --      --'
    modes = ('raw','swap','hip')
    print(f'{"clip [L=locomotion E=exploration]":36s} |   raw: mm  off_s    rate |  swap: mm  off_s    rate |   hip: mm  off_s    rate')
    for c, f in sorted(fits,key=lambda v:min(v[1][0][0],v[1][1][0])):
        print(f'{(c.name+" ["+c.source[0].upper()+"]"):36s} | '+' | '.join(line(v,n*(1 if i==2 else 2)) for i,v in enumerate(f)))
    c,m,fit = min(((c,m,f[m]) for c,f in fits for m in (0,1)),key=lambda x:x[2][0])
    if math.isfinite(fit[0]):
        print(f'foot winner {c.name} {modes[m]}: {hips_residual(c,fit,t,h)}')
    hip_clip, hip_fits = min(fits,key=lambda v:v[1][2][0])
    hip_fit = hip_fits[2]
    if math.isfinite(hip_fit[0]):
        print(f'hip winner {hip_clip.name} @ {hip_fit[2]:.4f}s ×{hip_fit[1]:.4f}: {hips_residual(hip_clip,hip_fit,t,h)}')
    if args.two:
        seeds = []
        for (m,s), p in prefixes.items():
            q = suffixes.get((m,s),[])
            for a,c in sorted(p,key=lambda v:v[0])[:2]:
                for b,d in sorted(q,key=lambda v:v[0])[:2]:
                    seeds.append((a[0]+b[0],m,s,c,d,a,b))
        results, seen = [], set()
        budgets = {True: 28, False: 28}  # refine same-clip and distinct-clip hypotheses separately
        for _,m,s,c,d,a,b in sorted(seeds,key=lambda v:v[0]):
            same = c is d
            if not budgets[same]:
                continue
            group = m,c,d,s//3
            if group in seen:
                continue
            seen.add(group)
            sa = refine(c,t[:s],h[:s],l[:s],r[:s],m,a)
            sb = refine(d,[v-t[s] for v in t[s:]],h[s:],l[s:],r[s:],m,b)
            results.append((sa[0]+sb[0],m,s,c,d,sa,sb))
            budgets[same] -= 1
            if not any(budgets.values()):
                break
        print('two segments (hard cut, >=0.20 s each; same left/right mapping):')
        best = sorted(results,key=lambda v:v[0])
        distinct = [x for x in best if x[3] is not x[4]]
        for cost,m,s,c,d,a,b in best[:3]+([distinct[0]] if distinct and distinct[0] not in best[:3] else []):
            print(f'  {math.sqrt(cost/(2*n))*1000:.2f} mm {modes[m]} split={t[s]:.4f}s: '
                  f'{c.name}@{a[2]:.4f}s ×{a[1]:.4f}, {d.name}@{b[2]:.4f}s ×{b[1]:.4f}')


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('csv',type=Path)
    p.add_argument('body',choices=('female','male'))
    p.add_argument('--root',type=Path,default=Path('/tmp/cyberfall-anim-data/json/base'),help='extracted asset JSON base directory')
    p.add_argument('--tools',type=Path,default=Path('/tmp/cyberfall-fork-XVM7aF/repo/dev/asset-proto/tools'),help='repo directory with fk.py and animbuf.py')
    p.add_argument('--two',action='store_true',help='also search independent two-segment feet fits')
    p.add_argument('--stats',action='store_true',help='print whole-clip heights and knee interior angles')
    run(p.parse_args())
