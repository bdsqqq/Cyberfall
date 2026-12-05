"""decode/encode animAnimationBufferCompressed tempBuffer bytes.
layout from WolvenKit WolvenKit.RED4/Types/ClassesExt/CustomData/animAnimationBufferCompressed.cs
(ReadBuffer/WriteBuffer). keys: (kind, idx, tnorm_u16, (x,y,z[,w])) ; kind 0 pos, 1 rot, 2 scale."""
import base64, struct, math

def dq(u): return u / 65535.0 * 2 - 1
def q16(f):
    v = int((f + 1) / 2 * 65535 + 0.5)  # WolvenKit uses Convert.ToUInt16 (banker's rounding); fine
    return max(0, min(65535, v))

def unpack_rot(x, y, z, ws):
    d = x*x + y*y + z*z
    s = math.sqrt(max(2.0 - d, 0.0))
    w = 1.0 - d
    return (x*s, y*s, z*s, -w if ws else w)

def pack_rot(q):
    x, y, z, w = q
    n = math.sqrt(x*x+y*y+z*z+w*w) or 1.0
    x, y, z, w = x/n, y/n, z/n, w/n
    ws = w < 0
    aw = -w if ws else w
    d = 1.0 - aw
    s = math.sqrt(2.0 - d)
    return (x/s, y/s, z/s, ws)

def decode(buf, raw):
    o = 0
    out = {'anim': [], 'raw': [], 'const': [], 'track': [], 'ctrack': []}
    for _ in range(buf['numAnimKeys']):
        pk = raw[o:o+10]
        t, bits, x, y, z = struct.unpack_from('<HHHHH', raw, o); o += 10
        c, idx, ws = (bits >> 13) & 3, bits & 0x1FFF, bits >> 15
        v = unpack_rot(dq(x), dq(y), dq(z), ws) if c == 1 else (dq(x), dq(y), dq(z))
        out['anim'].append((c, idx, t, v, pk))
    for _ in range(buf['numAnimKeysRaw']):
        pk = raw[o:o+16]
        t, bits, x, y, z = struct.unpack_from('<HHfff', raw, o); o += 16
        c, idx, ws = (bits >> 13) & 3, bits & 0x1FFF, bits >> 15
        v = unpack_rot(x, y, z, ws) if c == 1 else (x, y, z)
        out['raw'].append((c, idx, t, v, pk))
    for _ in range(buf['numConstAnimKeys']):
        pk = raw[o:o+16]
        bits, t, x, y, z = struct.unpack_from('<HHfff', raw, o); o += 16
        c, idx, ws = (bits >> 13) & 3, bits & 0x1FFF, bits >> 15
        v = unpack_rot(x, y, z, ws) if c == 1 else (x, y, z)
        out['const'].append((c, idx, t, v, pk))
    for _ in range(buf['numTrackKeys']):
        t, idx, val = struct.unpack_from('<HHf', raw, o); o += 8
        out['track'].append((idx, t, val))
    for _ in range(buf['numConstTrackKeys']):
        idx, t, val = struct.unpack_from('<HHf', raw, o); o += 8
        out['ctrack'].append((idx, t, val))
    if o != len(raw):
        raise ValueError(f'decoded {o} of {len(raw)} bytes')
    return out

def encode(k):
    b = bytearray()
    for c, idx, t, v, *pk in k['anim']:
        if pk and pk[0] is not None:
            b += pk[0]; continue
        if c == 1:
            x, y, z, ws = pack_rot(v)
        else:
            (x, y, z), ws = v, False
        b += struct.pack('<HHHHH', t, (int(ws) << 15) | (c << 13) | idx, q16(x), q16(y), q16(z))
    for c, idx, t, v, *pk in k['raw']:
        if pk and pk[0] is not None:
            b += pk[0]; continue
        if c == 1:
            x, y, z, ws = pack_rot(v)
        else:
            (x, y, z), ws = v, False
        b += struct.pack('<HHfff', t, (int(ws) << 15) | (c << 13) | idx, x, y, z)
    for c, idx, t, v, *pk in k['const']:
        if pk and pk[0] is not None:
            b += pk[0]; continue
        if c == 1:
            x, y, z, ws = pack_rot(v)
        else:
            (x, y, z), ws = v, False
        b += struct.pack('<HHfff', (int(ws) << 15) | (c << 13) | idx, t, x, y, z)
    for idx, t, val in k['track']:
        b += struct.pack('<HHf', t, idx, val)
    for idx, t, val in k['ctrack']:
        b += struct.pack('<HHf', idx, t, val)
    return bytes(b)

def raw_bytes(buf):
    return base64.b64decode(buf['tempBuffer']['Bytes'])

def nlerp(a, b, u):
    if sum(x*y for x, y in zip(a, b)) < 0: b = tuple(-c for c in b)
    q = tuple(x + (y - x)*u for x, y in zip(a, b))
    n = math.sqrt(sum(c*c for c in q)) or 1.0
    return tuple(c/n for c in q)

def channels(k):
    """{(c, idx): sorted [(tnorm, value)]} merged over anim/raw/const."""
    ch = {}
    for src in ('anim', 'raw', 'const'):
        for c, idx, t, v, *_ in k[src]:
            ch.setdefault((c, idx), []).append((t/65535.0, v, src))
    for key in ch: ch[key].sort(key=lambda e: e[0])
    return ch

def sample(keys, t):
    isq = len(keys[0][1]) == 4
    if len(keys) == 1 or t <= keys[0][0]: return keys[0][1]
    if t >= keys[-1][0]: return keys[-1][1]
    for i in range(1, len(keys)):
        if keys[i][0] >= t:
            a, b = keys[i-1], keys[i]
            u = (t - a[0]) / ((b[0] - a[0]) or 1.0)
            return nlerp(a[1], b[1], u) if isq else tuple(x + (y - x)*u for x, y in zip(a[1], b[1]))
