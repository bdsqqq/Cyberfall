"""model-space FK over raw local channels. quats are (x,y,z,w)."""
import math, json
import animbuf as AB

def qmul(a, b):
    ax, ay, az, aw = a; bx, by, bz, bw = b
    return (aw*bx + ax*bw + ay*bz - az*by, aw*by - ax*bz + ay*bw + az*bx, aw*bz + ax*by - ay*bx + az*bw, aw*bw - ax*bx - ay*by - az*bz)
def qconj(q): return (-q[0], -q[1], -q[2], q[3])
def qrot(q, v):
    x, y, z, w = q; vx, vy, vz = v
    tx, ty, tz = 2*(y*vz - z*vy), 2*(z*vx - x*vz), 2*(x*vy - y*vx)
    return (vx + w*tx + y*tz - z*ty, vy + w*ty + z*tx - x*tz, vz + w*tz + x*ty - y*tx)
def qnorm(q):
    n = math.sqrt(sum(c*c for c in q)) or 1.0
    return tuple(c/n for c in q)
def qang(a, b):
    return math.degrees(2*math.acos(min(1.0, abs(sum(x*y for x, y in zip(a, b))))))

class Rig:
    def __init__(self, path):
        r = json.load(open(path))['Data']['RootChunk']
        self.names = [b['$value'] for b in r['boneNames']]
        self.parents = r['boneParentIndexes']
        self.refT = [(b['Translation']['X'], b['Translation']['Y'], b['Translation']['Z']) for b in r['boneTransforms']]
        self.refR = [(b['Rotation']['i'], b['Rotation']['j'], b['Rotation']['k'], b['Rotation']['r']) for b in r['boneTransforms']]
        self.I = {n: i for i, n in enumerate(self.names)}

    def local(self, ch, i, t):
        p = AB.sample(ch[(0, i)], t) if (0, i) in ch else self.refT[i]
        r = AB.sample(ch[(1, i)], t) if (1, i) in ch else self.refR[i]
        return p, qnorm(r)

    def model(self, ch, t, override=None):
        """override: {idx: (pos, rot)} local replacements."""
        ms = [None]*len(self.names)
        for i in range(len(self.names)):
            lt, lr = override[i] if override and i in override else self.local(ch, i, t)
            p = self.parents[i]
            if p < 0: ms[i] = (lt, lr)
            else:
                pt, pr = ms[p]
                v = qrot(pr, lt)
                ms[i] = ((pt[0]+v[0], pt[1]+v[1], pt[2]+v[2]), qnorm(qmul(pr, lr)))
        return ms

    def to_local(self, ms_parent, model_pos, model_rot):
        pt, pr = ms_parent
        inv = qconj(pr)
        d = (model_pos[0]-pt[0], model_pos[1]-pt[1], model_pos[2]-pt[2])
        return qrot(inv, d), qnorm(qmul(inv, model_rot))
