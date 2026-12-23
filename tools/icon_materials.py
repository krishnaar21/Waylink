"""Leather, Wool, Chrome, Road and Carbon app icons, built as lit height maps so the grain, plies and stitches catch real light.

Called by tools/app_icons.mjs: python3 tools/icon_materials.py <out dir>
Writes one PNG per material, each covering -190..702 of the 512 tile at 2 px per unit
(the larger area is Android's adaptive layer; iOS uses the middle 1024 px).
"""
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

S, OFF, N = 2, 190, 1784
rng = np.random.default_rng(7)
yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
U, V = (xx + .5) / S - OFF, (yy + .5) / S - OFF
D = [(2.5, 44), (3, 64, 12, 80, 25, 80), (37, 80, 42, 64, 46, 50), (48.8, 40.5, 54.5, 31, 54, 22), (53.6, 13.5, 39, 12.5, 38.6, 22),
     (38.2, 31, 43.4, 40.5, 46.8, 50), (51, 64, 58, 80, 71, 80), (84, 80, 90, 56, 91.5, 26), (91.5, 22, 91.5, 18, 91.5, 14)]


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def blur(a, s):
    """Gaussian blur, s in units."""
    s *= S
    r = int(s * 3) + 1
    k = np.exp(-.5 * (np.arange(-r, r + 1) / s) ** 2)
    k /= k.sum()
    n = N + 2 * r
    f = np.fft.rfft(k, n)
    for ax in (0, 1):
        p = np.pad(a, [(r, r) if i == ax else (0, 0) for i in (0, 1)], 'edge')
        g = f[:, None] if ax == 0 else f[None, :]
        c = np.fft.irfft(np.fft.rfft(p, n, axis=ax) * g, n, axis=ax)
        a = np.take(c, np.arange(2 * r, 2 * r + N), axis=ax)
    return a.astype(np.float32)


def shift(a, dx, dy):
    dx, dy = int(dx * S), int(dy * S)
    return np.roll(np.roll(a, dy, 0), dx, 1)


TEX = rng.random((512, 512)).astype(np.float32)


def noise(x, y):
    """Smooth value noise, one lattice step per unit of x and y. 0..1"""
    xi, yi = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = x - xi, y - yi
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    g = lambda i, j: TEX[(yi + j) % 512, (xi + i) % 512]
    return (g(0, 0) * (1 - fx) + g(1, 0) * fx) * (1 - fy) + (g(0, 1) * (1 - fx) + g(1, 1) * fx) * fy


def fbm(x, y, o=4):
    return sum(noise(x * 2 ** i + 17 * i, y * 2 ** i + 31 * i) / 2 ** (i + 1) for i in range(o)) / (1 - .5 ** o)


JX, JY = rng.random((256, 256)).astype(np.float32), rng.random((256, 256)).astype(np.float32)


def worley(x, y):
    """Distance to the nearest and second nearest scattered point."""
    xi, yi = np.floor(x).astype(int), np.floor(y).astype(int)
    a = np.full(x.shape, 9., np.float32)
    b = a.copy()
    for j in (-1, 0, 1):
        for i in (-1, 0, 1):
            cx, cy = xi + i, yi + j
            d = np.hypot(cx + JX[cy % 256, cx % 256] - x, cy + JY[cy % 256, cx % 256] - y)
            b = np.minimum(b, np.maximum(a, d))
            a = np.minimum(a, d)
    return a, b


def light(h, amb=.42, L=(-.42, -.72, .75)):
    """Lambert light from the upper left for a height map in units. 1 = flat surface."""
    gy, gx = np.gradient(h, 1 / S)
    L = np.array(L) / np.linalg.norm(L)
    n = np.sqrt(gx * gx + gy * gy + 1)
    lam = np.clip((-gx * L[0] - gy * L[1] + L[2]) / n, 0, None) / L[2]
    H = L + np.array([0, 0, 1])
    H /= np.linalg.norm(H)
    spec = np.clip((-gx * H[0] - gy * H[1] + H[2]) / n, 0, None)
    return amb + (1 - amb) * lam, spec


def path():
    """The W as points one half unit apart: x, y, distance along, split where the loop turns over."""
    pts, cur, split = [np.array(D[0], float)], np.array(D[0], float), 0
    t = np.linspace(0, 1, 400)[1:, None]
    for i, c in enumerate(D[1:]):
        p1, p2, p3 = (np.array(c[k:k + 2], float) for k in (0, 2, 4))
        pts += list((1 - t) ** 3 * cur + 3 * (1 - t) ** 2 * t * p1 + 3 * (1 - t) * t * t * p2 + t ** 3 * p3)
        cur = p3
        if i == 3:
            split = len(pts)
    p = (np.array(pts) - [47, 48]) * 3.6 + [256, 262]
    s = np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]
    q = np.arange(0, s[-1], .5)
    return np.interp(q, s, p[:, 0]), np.interp(q, s, p[:, 1]), q, s[split]


PX, PY, PS, SPLIT = path()
LEN = PS[-1]


def strand(lo, hi, reach):
    """For the part of the W between lo and hi: signed side distance, distance along, and which pixels are near."""
    k = (PS >= lo - 24) & (PS <= hi + 24)                   # a little extra, so the two halves meet without a seam
    x, y, s = PX[k], PY[k], PS[k]
    tx, ty = np.gradient(x), np.gradient(y)
    n = np.hypot(tx, ty)
    tx, ty = tx / n, ty / n
    m = Image.new('L', (N, N))
    ImageDraw.Draw(m).line([((a + OFF) * S, (b + OFF) * S) for a, b in zip(x, y)], fill=255, width=int(reach * 2 * S), joint='curve')
    for a, b in ((x[0], y[0]), (x[-1], y[-1])):
        ImageDraw.Draw(m).ellipse([(a - reach + OFF) * S, (b - reach + OFF) * S, (a + reach + OFF) * S, (b + reach + OFF) * S], fill=255)
    near = np.asarray(m.filter(ImageFilter.MaxFilter(5))) > 0
    pu, pv = U[near], V[near]
    side, along = np.empty(len(pu), np.float32), np.empty(len(pu), np.float32)
    for i in range(0, len(pu), 20000):
        dx, dy = pu[i:i + 20000, None] - x, pv[i:i + 20000, None] - y
        j = np.argmin(dx * dx + dy * dy, 1)
        r = np.arange(len(j))
        ax, ay = dx[r, j], dy[r, j]
        side[i:i + 20000] = ax * -ty[j] + ay * tx[j]
        over = ax * tx[j] + ay * ty[j]                     # past the ends this keeps growing
        along[i:i + 20000] = s[j] + over
    A, B = np.full((N, N), 1e3, np.float32), np.zeros((N, N), np.float32)
    A[near], B[near] = side, along
    return A, B


def rgb(h):
    return np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], np.float32) / 255


def ramp(t, *stops):
    t = np.clip(t, 0, 1)[..., None]
    out = np.broadcast_to(rgb(stops[0][1]), t.shape[:2] + (3,)).copy()
    for (a, ca), (b, cb) in zip(stops, stops[1:]):
        k = np.clip((t - a) / (b - a), 0, 1)
        out = out * (1 - k) + rgb(cb) * k
    return out


def over(base, top, a):
    return base * (1 - a[..., None]) + top * a[..., None]


def shade(base, a, color='#000000'):
    return over(base, rgb(color), np.clip(a, 0, 1))


def save(img, f):
    Image.fromarray((np.clip(img, 0, 1) * 255 + rng.random(img.shape) * .8).astype(np.uint8)).save(f)


# ---------- leather ----------
def hide(x, y, cell):
    """Full-grain leather: uneven pebbles parted by creases, with fine pores. Height 0..1."""
    wx, wy = fbm(x / 26, y / 26, 3) - .5, fbm(x / 26 + 90, y / 26 + 40, 3) - .5
    qx, qy = x + wx * 11, y * 1.1 + wy * 11
    a, b = worley(qx / cell, qy / cell)
    big = smooth(0, .5, b - a) * (.8 + .2 * smooth(.9, .1, a))
    a2, b2 = worley(qx / cell * 2.3 + 50, qy / cell * 2.3 + 9)
    small = smooth(0, .6, b2 - a2)
    pores = smooth(.12, .3, worley(x / cell * 1.7 + 7, y / cell * 1.7)[0])
    return .6 * big + .2 * small + .12 * pores + .14 * fbm(x / 1.6, y / 1.6, 2)


def thread(h, col, cx, cy, ang, ln, w, c0, c1):
    """One sewn stitch: a twisted thread that dips into the leather at both ends."""
    x0, x1 = (int((c + OFF - ln) * S) for c in (cx, cx + 2 * ln))
    y0, y1 = (int((c + OFF - ln) * S) for c in (cy, cy + 2 * ln))
    sl = np.s_[max(y0, 0):y1, max(x0, 0):x1]
    dx, dy = U[sl] - cx, V[sl] - cy
    a, b = dx * np.cos(ang) + dy * np.sin(ang), -dx * np.sin(ang) + dy * np.cos(ang)
    e = np.clip(np.abs(a) / (ln / 2), 0, 1.2)
    r = w / 2 * np.sqrt(np.clip(1 - e ** 4, 0, 1))
    k = np.clip((r - np.abs(b)) * S + .5, 0, 1)
    prof = np.sqrt(np.clip(1 - (b / np.maximum(r, .01)) ** 2, 0, 1))
    ply = np.abs(np.sin((a * 1.05 + b * .9)))
    H = prof * w * .42 * (1 - .55 * e ** 3) + ply * .38 * prof
    h[sl] = np.where(k > .5, H + .3, h[sl])
    col[sl] = over(col[sl], ramp(.45 + .55 * ply * prof, (0, c0), (1, c1)), k)


def pits(shape_pts, depth):
    """Needle holes and the pull they put on the leather."""
    m = np.zeros((N, N), np.float32)
    im = Image.new('L', (N, N))
    d = ImageDraw.Draw(im)
    for x, y in shape_pts:
        d.ellipse([(x + OFF - 2.1) * S, (y + OFF - 2.1) * S, (x + OFF + 2.1) * S, (y + OFF + 2.1) * S], fill=255)
    m = np.asarray(im, np.float32) / 255
    return blur(m, .7), blur(m, 3.2) * depth


def frame_stitches(inset=42, r=86, pitch=17):
    a = 512 - 2 * inset - 2 * r
    q, total = np.pi * r / 2, 4 * (a + np.pi * r / 2)
    n = int(total // pitch)
    out = []
    for i in range(n):
        s = i * total / n + pitch / 2
        for turn in range(4):
            if s < a + q:
                break
            s -= a + q
        if s < a:
            x, y, t = inset + r + s, inset, 0.
        else:
            t = (s - a) / r
            x, y = 512 - inset - r + r * np.sin(t), inset + r - r * np.cos(t)
        for _ in range(turn):
            x, y = 512 - y, x
        out.append((x, y, t + turn * np.pi / 2))
    return out


def leather():
    g = hide(U, V, 8.6)
    tone = fbm(U / 95, V / 95, 4)
    st = frame_stitches()
    ends = lambda st, ln: [(x + d * np.cos(t) * ln / 2, y + d * np.sin(t) * ln / 2) for x, y, t in st for d in (-1, 1)]
    hole, pull = pits(ends(st, 12.5), 1)
    groove = np.zeros((N, N), np.float32)                  # the seam line sits a little lower
    qx, qy = np.abs(U - 256) - (214 - 86), np.abs(V - 256) - (214 - 86)
    fr = np.abs(np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - 86)
    groove = np.exp(-(fr / 5.5) ** 2)
    h = g * 1.15 + tone * 7 - groove * 2.2 - pull * 3
    lit, spec = light(h)
    col = ramp(.22 + .5 * g + .75 * (tone - .5), (0, '#351A0D'), (.45, '#6B381C'), (1, '#8F5230'))
    col = col * lit[..., None]
    col += (np.clip(spec, 0, 1) ** 26 * .10 * (.4 + g))[..., None] * rgb('#FFD9B0')
    fall = 1.16 - .34 * smooth(-60, 560, V) - .16 * smooth(180, 420, np.hypot(U - 220, V - 200))
    col *= fall[..., None]
    col = shade(col, hole * .85, '#160802')
    th, tc = np.zeros((N, N), np.float32), np.zeros((N, N, 3), np.float32)
    for x, y, t in st:
        thread(th, tc, x, y, t, 12.5, 4.6, '#A9793F', '#F2D9AC')
    col = sew(col, th, tc)

    # The W: a padded strap of lighter hide, edges burnished, sewn down both sides.
    R = 20.5
    under = None
    for lo, hi in ((0, SPLIT), (SPLIT, LEN)):
        side, along = strand(lo, hi, 34)
        w = R * (.42 + .58 * smooth(-6, 74, along))        # keeps the logo's tapered start
        end = along if lo == 0 else LEN - along
        joint = (along <= SPLIT + .2) if lo == 0 else (along >= SPLIT - .2)
        q = np.minimum(w - np.abs(side), end + 2)
        q = q - 1.4 * smooth(3.5, 0, end + 2) * smooth(6, 0, w - np.abs(side))  # softened corners
        a = np.clip(q * S + .5, 0, 1) * joint
        e = np.clip(q / np.maximum(w, 1), 0, 1)
        dome = np.sqrt(np.clip(1 - (1 - e) ** 2.3, 0, 1))
        gr = hide(U + 300, V + 200, 5)
        seam = np.exp(-((q - 6.2) / 1.9) ** 2)
        sts = strap_stitches(lo, hi, R)
        hl, pl = pits(ends(sts, 7.4), 1)
        hh = dome * 13 + gr * .38 - seam * 1.1 - pl * 1.4
        lit, spec = light(hh, amb=.42)
        c = ramp(.40 + .22 * gr + .6 * (tone - .5) + .1 * dome, (0, '#8F5C30'), (.5, '#C8935F'), (1, '#E2B585'))
        c = shade(c, 1 - smooth(0, 3.4, q), '#4A2408') * lit[..., None]
        c += (np.clip(spec, 0, 1) ** 14 * .16 * (.5 + .6 * gr))[..., None] * rgb('#FFF0D8')
        c = shade(c, hl * .8, '#2A1204')
        th, tc = np.zeros((N, N), np.float32), np.zeros((N, N, 3), np.float32)
        for x, y, t in sts:
            thread(th, tc, x, y, t, 7.4, 3.3, '#C9A26A', '#FFF3D8')
        c = sew(c, th, tc)
        col = cast(col, a, '#140601', .72, under)
        under = a
        col = over(col, c, a)
    return col


def strap_stitches(lo, hi, R, pitch=10.4, inset=6.2):
    tx, ty = np.gradient(PX), np.gradient(PY)
    n = np.hypot(tx, ty)
    tx, ty = tx / n, ty / n
    out = []
    for sd in (-1, 1):
        w = R * (.42 + .58 * smooth(-6, 74, PS)) - inset
        x, y = PX - sd * ty * w, PY + sd * tx * w
        s = np.r_[0, np.cumsum(np.hypot(np.diff(x), np.diff(y)))]
        for q in np.arange(pitch, s[-1] - pitch * .6, pitch):
            i = np.searchsorted(s, q)
            if PS[i] < 46 or not (lo <= PS[i] <= hi):
                continue
            j, k = max(i - 6, 0), min(i + 6, len(x) - 1)
            out.append((x[i], y[i], np.arctan2(y[k] - y[j], x[k] - x[j])))
    return out


def sew(col, th, tc):
    a = (th > 0).astype(np.float32)
    lit, _ = light(blur(th, .35), amb=.45)
    col = shade(col, np.clip(blur(shift(a, .8, 1.7), 1.1) * 1.1, 0, 1) * .6 * (1 - a), '#120500')
    return over(col, tc * np.clip(lit, 0, 1.35)[..., None], blur(a, .3))


SPOT = int(np.searchsorted(PS, SPLIT))
JOIN = smooth(46, 22, np.hypot(U - PX[SPOT], V - PY[SPOT]))


def cast(col, a, color, k, under=None):
    """Contact shadow plus a wider soft one. No shadow falls on the first half (under) where the two halves join."""
    if under is not None:
        k = k * (1 - under * JOIN)
    col = shade(col, blur(shift(a, .8, 3), 2.4) * k * .75, color)
    return shade(col, blur(shift(a, 2, 10), 9) * k * .75, color)


# ---------- wool ----------
def yarn(along, side, r, twist, plies, seed):
    """A plied yarn lying flat: rounded, with twisted plies and fibres that follow the twist."""
    v = np.clip(side / r, -1, 1)
    th = np.arcsin(v)
    ph = along * twist + th * plies / 2
    ply = np.abs(np.cos(ph))
    f = noise(ph * 7 + seed * 13, (along - side * .6) * .22 + seed * 5)
    f2 = noise(ph * 17 + seed * 7, (along - side * .6) * .4)
    return np.sqrt(np.clip(1 - v * v, 0, 1)), ply ** .6, .6 * f + .4 * f2


def fibres(n, where, ln, bend, seed, width=1):
    """Loose hairs. where() gives a start point and a direction for each."""
    r = np.random.default_rng(seed)
    im = Image.new('L', (N, N))
    d = ImageDraw.Draw(im)
    for _ in range(n):
        x, y, t = where(r)
        l, k = ln * (.4 + r.random()), bend * r.normal()
        pts = []
        for q in np.linspace(0, 1, 7):
            pts.append(((x + OFF) * S, (y + OFF) * S))
            x, y, t = x + np.cos(t) * l / 6, y + np.sin(t) * l / 6, t + k / 6
        d.line(pts, fill=int(90 + 165 * r.random()), width=width)
    return np.asarray(im, np.float32) / 255


def wool():
    # Stocking stitch: columns of V's, every leg its own yarn tucked under the row above.
    cw, rh = 27., 19.
    x, y = U - 256, V - 256
    x = x + (fbm(U / 60, V / 60, 2) - .5) * 5
    y = y + (fbm(U / 60 + 40, V / 60, 2) - .5) * 5
    H, C, F = np.full((N, N), -6., np.float32), np.zeros((N, N), np.float32), np.zeros((N, N), np.float32)
    col0 = np.floor(x / cw)
    lx = x - (col0 + .5) * cw
    sg = np.sign(lx) + (lx == 0)
    ax = np.abs(lx)
    row0 = np.floor(y / rh)
    LEG = 34.
    ang = np.arctan2(-LEG * .86, cw * .44)
    ca, sa = np.cos(ang), np.sin(ang)
    for k in (2, 1, 0, -1):
        row = row0 + k
        jit = noise(col0 * 3.1 + sg * 1.7 + 200, row * 2.3 + 100) - .5
        dx, dy = ax - cw * .265, y - (row + .1) * rh + jit * 1.2
        a, b = dx * ca + dy * sa, -dx * sa + dy * ca
        r = 6.5 * np.sqrt(np.clip(1 - (np.abs(a) / (LEG / 2 + 1)) ** 2.6, 0, 1))
        inside = np.abs(b) < r
        dome, ply, f = yarn(a + jit * 9, b, np.maximum(r, .1), .30, 3, 3)
        f = noise(b * 1.9 + col0 * 7 + sg * 3, a * .16 + row * 5) * .5 + f * .5
        h = dome * 7.2 + ply * 1.0 + f * .9 - a * .05          # the foot of each V sits over the row below
        t = inside & (h > H)
        H[t], C[t], F[t] = h[t], ply[t], f[t]
    H = blur(np.maximum(H, -3), .35)
    lit, _ = light(H * .62, amb=.45)
    ao = np.clip((blur(H, 4.5) - H) / 7, 0, 1)
    c = ramp(.30 + .32 * F + .2 * C + .5 * (fbm(U / 70, V / 70, 3) - .5), (0, '#470F10'), (.5, '#862A29'), (1, '#B34A42'))
    c = c * lit[..., None]
    c = shade(c, ao * .7, '#2A0607')
    fz = fibres(5200, lambda r: (r.uniform(-190, 702), r.uniform(-190, 702), r.uniform(0, 6.3)), 15, 1.6, 5)
    c = over(c, np.broadcast_to(rgb('#DB7068'), c.shape), blur(fz, .3) * .42)
    c *= (1.12 - .26 * smooth(-60, 560, V) - .14 * smooth(180, 420, np.hypot(U - 220, V - 200)))[..., None]

    # The W: one thick cream yarn, plied, laid over itself at the crossing.
    R = 21.5
    tx, ty = np.gradient(PX), np.gradient(PY)
    tang = np.arctan2(ty, tx)
    under = None
    for n, (lo, hi) in enumerate(((0, SPLIT), (SPLIT, LEN))):
        side, along = strand(lo, hi, 36)
        joint = (along <= SPLIT + .2) if n == 0 else (along >= SPLIT - .2)
        end = LEN - along if n else along
        w = R * (.86 + .14 * smooth(0, 40, along)) * np.sqrt(np.clip(1 - (1 - np.clip((end + 5) / 10, 0, 1)) ** 2, 0, 1))
        dome, ply, f = yarn(along, side, np.maximum(w, .1), .15, 4, 11)
        w = w - (1 - ply) * 1.6                                 # the edge follows the plies
        a = np.clip((w - np.abs(side)) * S * .7 + .5, 0, 1) * joint
        h = blur(dome * 14 + ply * 3.4 + f * 2.8, .45)
        lit, _ = light(h, amb=.46)
        k = ramp(.18 + .42 * ply + .42 * f, (0, '#BE9560'), (.5, '#F0D9B2'), (1, '#FFF3DC'))
        k = shade(k, (1 - smooth(0, .4, ply)) * .42, '#7A5228') * np.stack([np.clip(lit, 0, 1.2) ** g for g in (.8, .95, 1.12)], -1)
        c = cast(c, a, '#1A0304', .74, under)
        under = a
        c = over(c, k, a)
        idx = np.flatnonzero((PS >= lo) & (PS <= hi))

        def hair(r, edge):
            i = r.choice(idx)
            o = (r.choice([-1, 1]) * (R - 2.5) if edge else r.uniform(-R, R) * .9)
            t = tang[i]
            return PX[i] - np.sin(t) * o, PY[i] + np.cos(t) * o, t + (np.sign(o) * r.uniform(.1, 1.2) if edge else r.normal() * .9)
        dark = fibres(420, lambda r: hair(r, False), 15, 1.3, 40 + n)
        pale = np.maximum(fibres(1500, lambda r: hair(r, True), 11, 1.8, 50 + n), fibres(1500, lambda r: hair(r, False), 17, 1.4, 60 + n))
        c = shade(c, blur(dark, .3) * .3 * a, '#7A5228')
        c = over(c, np.broadcast_to(rgb('#FFF4DC'), c.shape), blur(pale, .3) * .62)
    return c


# ---------- chrome ----------
def streaks(seed, length, fine):
    """Brush marks: noise drawn out along x."""
    r = np.random.default_rng(seed)
    n = r.random((N, N)).astype(np.float32) - .5
    f = np.fft.rfft(n, axis=1)
    k = np.arange(f.shape[1]) / N * S                      # cycles per unit
    n = np.fft.irfft(f * np.exp(-(k * length) ** 2), N, axis=1).astype(np.float32)
    if fine:
        n = (n + .5 * np.roll(n, 1, 0)) / 1.2
    return n / n.std()


def bolt(col, cx, cy, turn, R=17.):
    """A socket-head bolt: turned rim, chamfer, hex recess."""
    dx, dy = U - cx, V - cy
    d, t = np.hypot(dx, dy), np.arctan2(dy, dx)
    disc = lambda q: np.clip((q - d) * S + .5, 0, 1)
    # Countersunk seat pressed into the plate, then the bolt's shadow.
    seat = np.clip(1 - np.abs(d - R - 2.2) / 2.2, 0, 1)
    col = shade(col, seat * (.5 - .45 * np.sin(t)) * .55, '#07090C')
    col = over(col, np.ones_like(col), seat * np.clip(np.sin(t), 0, 1) * .5)
    col = shade(col, np.clip(1 - np.hypot(dx - .8, dy - 4.5) / (R + 9), 0, 1) ** .7 * .5 * (d > R - 1), '#07090C')
    # Turned steel reflects in two opposite fans of light.
    fan = .5 + .5 * np.cos(2 * (t + 1.0))
    rings = .03 * np.sin(d * 5.2) + .02 * np.sin(d * 11)
    face = ramp(.28 + .62 * fan ** 1.6 + rings, (0, '#4A4F57'), (.5, '#A4AAB2'), (1, '#F7F9FB'))
    side = ramp(.5 - .5 * np.sin(t + .45), (0, '#23262B'), (.55, '#8D939C'), (1, '#FFFFFF'))
    b = over(face, side, np.clip((d - (R - 3.4)) * S + .5, 0, 1))
    b = shade(b, np.exp(-((d - (R - 3.6)) / .6) ** 2) * .5)
    # Hex recess: distance to a rotated hexagon.
    a = (t - turn) % (np.pi / 3) - np.pi / 6
    hx = d * np.cos(a)
    rec = np.clip((7.4 - hx) * S + .5, 0, 1)
    wall = np.clip((hx - 4.6) / 2.8, 0, 1)
    fl = np.floor((t - turn) / (np.pi / 3)) * np.pi / 3 + turn + np.pi / 6   # which wall faces us
    inner = ramp(.10 + wall * (.30 + .42 * np.sin(fl)), (0, '#0B0D10'), (.4, '#3C4149'), (1, '#C9CED6'))
    b = over(b, np.ones_like(b), np.clip(1 - np.abs(hx - 7.9) / .7, 0, 1) * np.clip(.35 + .65 * np.sin(fl), 0, 1) * .8)
    b = over(b, inner, rec)
    return over(col, b, disc(R))


def chrome():
    # Brushed steel: long and short brush marks, with the broad soft reflections steel shows across the grain.
    long, short = streaks(3, 90, False), streaks(4, 14, True)
    x = (U + (V - 256) * .16) / 512
    glow = .40 + .32 * np.exp(-((x - .30) / .20) ** 2) + .20 * np.exp(-((x - .98) / .16) ** 2) - .13 * np.exp(-((x - .70) / .14) ** 2)
    glow += .10 * (1 - V / 256)
    tone = glow + long * .026 + short * .020 * (.6 + glow)
    col = ramp(tone, (0, '#23272D'), (.35, '#535962'), (.65, '#8F96A0'), (1, '#E4E8ED'))
    scr = fibres(90, lambda r: (r.uniform(-190, 702), r.uniform(-190, 702), r.normal() * .03), 120, .01, 9)
    col = over(col, np.ones_like(col), blur(scr, .25) * .16)
    col = shade(col, smooth(250, 520, np.hypot(U - 256, V - 236)) * .38, '#0B0D11')
    for i, (cx, cy) in enumerate(((76, 76), (436, 76), (76, 436), (436, 436))):
        col = bolt(col, cx, cy, (.2, .75, .5, .05)[i])

    # The W: polished chrome tube mirroring a bright sky, a dark horizon and the ground.
    R = 20.5
    soft = np.ones(61) / 61                                # smooth the tangent, so the reflection never jumps
    tx, ty = (np.convolve(np.pad(np.gradient(q), 30, 'edge'), soft, 'valid') for q in (PX, PY))
    k = np.hypot(tx, ty)
    under = None
    for lo, hi in ((0, SPLIT), (SPLIT, LEN)):
        side, along = strand(lo, hi, 34)
        i = np.clip((along * 2).astype(int), 0, len(PS) - 1)
        w = R * (.42 + .58 * smooth(-6, 74, along))
        end = along if lo == 0 else LEN - along
        joint = (along <= SPLIT + .2) if lo == 0 else (along >= SPLIT - .2)
        q = np.minimum(w - np.abs(side), end + 2)
        a = np.clip(q * S + .5, 0, 1) * joint
        v = np.clip(side / w, -1, 1)
        nx, ny = -(ty / k)[i] * v, (tx / k)[i] * v
        up = nx * -.5 + ny * -.86                           # 1 faces the light, -1 faces away
        up = up + .035 * np.sin(along / 34) + (end < 4) * .0
        m = ramp((up + 1) / 2, (0, '#6F7680'), (.10, '#C7CDD5'), (.24, '#8A919B'), (.40, '#15181D'), (.47, '#2A2F37'),
                 (.53, '#AEB6C0'), (.66, '#F4F7FA'), (.80, '#FFFFFF'), (.92, '#B9C2CD'), (1, '#7D8691'))
        m = shade(m, 1 - smooth(0, 2.2, q), '#0E1116')
        m = over(m, np.ones_like(m), np.exp(-((end - .6) / 1.3) ** 2) * .55 * (hi == LEN))
        col = cast(col, a, '#07090C', .8, under)
        under = a
        col = over(col, m, a)
    return col


def halves(R, taper, reach):
    """The two halves of the W, lower one first: side, along, half width, distance to the end, edge distance, mask."""
    for n, (lo, hi) in enumerate(((0, SPLIT), (SPLIT, LEN))):
        side, along = strand(lo, hi, reach)
        w = R * (.42 + .58 * smooth(-6, 74, along)) if taper else np.full_like(along, R)
        end = LEN - along if n else along
        joint = (along >= SPLIT - .2) if n else (along <= SPLIT + .2)
        q = np.minimum(w - np.abs(side), end + 2)
        yield n, side, along, w, end, q, np.clip(q * S + .5, 0, 1) * joint, joint


# ---------- road ----------
def crossing():
    """How far along the upper half the W crosses itself."""
    a, b = np.flatnonzero(PS < SPLIT - 60), np.flatnonzero(PS > SPLIT + 60)
    d = np.hypot(PX[b][:, None] - PX[a], PY[b][:, None] - PY[a])
    return PS[b[np.unravel_index(d.argmin(), d.shape)[0]]]


def sunlight(h, elev=.62, reach=46):
    """Shadows cast by a height map, sun from the upper left. 1 = lit."""
    lit = np.ones((N, N), np.float32)
    d = 1.0
    while d < reach:
        lit = np.minimum(lit, np.clip(1 - (shift(h, d * .55, d * .83) - h - d * elev) / (.6 + d * .05), 0, 1))
        d *= 1.09
        d += .35
    return lit


def forest(road_d, h, col):
    """A closed canopy photographed from above: thousands of crowns of mixed kinds, sizes and greens."""
    r = np.random.default_rng(33)
    clump = 1 - np.minimum(worley(U / 2.7 + 40, V / 2.7 + 11)[0], 1)        # leaf clusters
    twig = 1 - np.minimum(worley(U / 1.15 + 3, V / 1.15 + 70)[0], 1)
    warp = fbm(U / 5, V / 5, 3) - .5
    kinds = [rgb(c) for c in ('#42542B', '#4B5A2E', '#3A4C2A', '#56602F', '#37492D', '#626334', '#46522D')]
    # Candidate spots on a jittered grid, big crowns first.
    g = 5.4
    q = np.mgrid[-196:708:g, -196:708:g].reshape(2, -1).T + r.uniform(-g * .6, g * .6, (len(np.arange(-196, 708, g)) ** 2, 2))
    size = 4.2 + 7.2 * r.random(len(q)) ** 2.2
    stand = fbm(q[:, 0] / 70 + 4, q[:, 1] / 70 + 2, 2)      # stands of older and younger trees
    size *= .72 + .75 * stand
    order = np.argsort(-size)
    kept = np.empty((0, 3))
    for (x, y), c in zip(q[order], size[order]):
        d, i = (lambda e: (e.min(), e.argmin()))(np.hypot(PX - x, PY - y))
        gap = 18.5 + c * .50 + 3.5 * float(noise(np.array([x / 16]), np.array([y / 16]))[0])
        if i < 2 or i > len(PX) - 3:
            gap = c * .55                                  # let the road run in under the trees at both ends
        if d < gap:
            continue
        if len(kept) and (np.hypot(kept[:, 0] - x, kept[:, 1] - y) < (kept[:, 2] + c) * .56).any():
            continue
        kept = np.vstack([kept, (x, y, c)])
    for x, y, c in kept[np.argsort(kept[:, 2])]:
        m = c * 1.35
        a0, a1, b0, b1 = (int(np.clip((v + OFF) * S, 0, N)) for v in (y - m, y + m, x - m, x + m))
        if a1 <= a0 or b1 <= b0:
            continue
        sl = np.s_[a0:a1, b0:b1]
        sq, an = r.uniform(.82, 1.18), r.uniform(0, 3.1)
        dx, dy = U[sl] - x, V[sl] - y
        ex, ey = (dx * np.cos(an) + dy * np.sin(an)) * sq, (dy * np.cos(an) - dx * np.sin(an)) / sq
        d = np.hypot(ex, ey) / c + warp[sl] * .95
        fir = r.random() < .22
        top = c * (1.5 if fir else .95) + r.uniform(4, 9)
        if fir:
            ray = np.abs(np.cos(np.arctan2(ey, ex) * 4.5 + x)) * .22
            z = top - np.clip(d + ray * d, 0, 2) * c * 1.35 + twig[sl] * 1.3
        else:
            z = top - np.clip(d, 0, 2) ** 2.3 * c * .95 + clump[sl] * 1.5 + twig[sl] * 1.0
        t = (d < 1) & (z > h[sl])
        h[sl] = np.where(t, z, h[sl])
        k = kinds[r.integers(len(kinds))] * (.7 if fir else 1) * r.uniform(.82, 1.2)
        k = k * (.72 + .36 * clump[sl] + .26 * twig[sl])[..., None]
        col[sl] = np.where(t[..., None], k, col[sl])
    return h, col


def road():
    R, X = 17.5, crossing()
    fine, mid, slow = fbm(U / 1.3, V / 1.3, 3), fbm(U / 9, V / 9, 3), fbm(U / 60, V / 60, 3)
    # Forest floor and a ragged verge of dry grass and dust.
    d = np.full((N, N), 1e3, np.float32)
    parts = list(halves(R, False, 60))
    for p in parts:
        d = np.where(p[7] & (np.abs(p[1]) < d), np.abs(p[1]), d)
    col = ramp(.25 + .5 * mid + .4 * (fine - .5), (0, '#1C2115'), (.5, '#333620'), (1, '#5A5233'))
    verge = np.clip((R + 6.5 + 13 * (fbm(U / 13, V / 13, 3) - .5) - d) / 5 + (fine - .5) * 1.4, 0, 1)
    col = over(col, ramp(.2 + .6 * mid + .5 * (fine - .5), (0, '#5F5B36'), (.5, '#8B7F52'), (1, '#B7A67A')), verge)
    h = fine * 1.2 + mid * 1.5
    h, col = forest(d, h, col)
    gloss = np.zeros((N, N), np.float32)
    ragged = (fbm(U / 3.2, V / 3.2, 3) - .5) * 2.6
    for n, side, along, w, end, q, a, joint in parts:
        span = smooth(40, 34, np.abs(along - X)) if n else np.zeros_like(along)
        e = q + ragged * (1 - span) - .4
        m = np.clip(e * S * .8 + .5, 0, 1) * joint
        # Sun-bleached tarmac: dark wheel tracks, repairs, cracks and dust creeping in from the sides.
        track = np.exp(-((np.abs(np.abs(side) - 8.2) - 3.1) / 1.5) ** 2)
        streak = noise(side * 1.5 + 30, along * .035) - .5
        patch = smooth(.60, .62, noise(along / 27 + 5, np.floor(side / 8.75) * 3.3 + 8)) * (np.abs(side) < 16)
        crack = np.exp(-((worley(U / 15 + warpx(U, V), V / 15 + warpx(V, U))[1] - worley(U / 15 + warpx(U, V), V / 15 + warpx(V, U))[0]) / .022) ** 2) * smooth(.45, .6, slow)
        t = .52 + .26 * (fine - .5) + .30 * (slow - .5) + .22 * streak - .13 * track - .13 * patch - .16 * crack
        tar = ramp(t, (0, '#55575A'), (.5, '#8B8C8C'), (1, '#B4B2AC'))
        dust = smooth(5.5, 0, e) * (.25 + .75 * mid) * (1 - span)
        tar = over(tar, ramp(fine, (0, '#8F825C'), (1, '#BDAD84')), np.clip(dust, 0, 1) * .75)
        worn = smooth(.30, .56, fine * .55 + mid * .5)
        paint = np.clip((.75 - np.abs(np.abs(side) - (w - 2.7))) * S + .5, 0, 1) * .9
        ph = (along - X + 11) % 22
        dash = np.clip((.95 - np.abs(side)) * S + .5, 0, 1) * np.clip((6.2 - np.abs(ph - 11)) * S + .5, 0, 1)
        tar = over(tar, np.broadcast_to(rgb('#EDEBE2'), tar.shape), np.maximum(paint, dash) * (.45 + .55 * worn) * .92)
        z = 1.2 + 12 * smooth(100, 30, np.abs(along - X)) if n else np.full_like(h, 1.2)
        low = m * (h < 9.5 if n == 0 else np.maximum(h < 9.5, smooth(100, 30, np.abs(along - X)) > .25))   # crowns that lean over the road stay on top
        if n:
            rail = np.clip(blur(np.clip((q + 1.7) * S + .5, 0, 1) * joint, .5) * 1.6 - .3, 0, 1) * smooth(.3, .6, span) * (1 - m)
            col = over(col, ramp(.5 + fine - .5, (0, '#A19E94'), (1, '#D8D4C8')), rail)
            h = h * (1 - rail) + 13.9 * rail
        col = over(col, tar, low)
        h = np.where(low > .5, z + fine * .25, h)
    for s0, lane, body, ln, wd in ((118, 5.2, '#E9E9E6', 9.4, 4.3), (438, -5.0, '#A8281F', 8.8, 4.2), (612, 5.0, '#2B3138', 9.4, 4.3), (690, -5.2, '#D9DADA', 13.5, 5.0)):
        col, h, gloss = car(col, h, gloss, s0, lane, body, ln, wd, 13.2 if abs(s0 - X) < 34 else 1.2)
    sun = blur(sunlight(blur(h, .3)), .3)
    lam, _ = light(blur(h, .28), amb=0, L=(-.44, -.66, .62))
    ao = np.exp(-np.clip(blur(h, 3) - h, 0, None) / 5) * .55 + np.exp(-np.clip(blur(h, 10) - h, 0, None) / 9) * .45
    # Warm sun, cool sky fill in the shade, worked out in linear light like a camera sees it.
    c = np.clip(col, 0, 1) ** 2.2
    flat = .62 / np.sqrt(.44 ** 2 + .66 ** 2 + .62 ** 2)
    c = c * (np.clip(lam / flat, 0, 1.8) * sun)[..., None] * np.array([1.16, 1.06, .90]) + c * (ao * .30)[..., None] * np.array([.80, .97, 1.2])
    c += (gloss * sun)[..., None] * .5
    # What a lens and some air do to it.
    haze = .012 + .02 * smooth(560, -80, V)
    c = over(c, np.broadcast_to(rgb('#C3CFD2'), c.shape), haze)
    c = np.clip(c, 0, None)
    c = np.clip(c * (1 + c / 1.5) / (1 + c), 0, 1) ** (1 / 2.2)     # soft highlight roll-off
    c = np.stack([blur(c[..., k], .28) for k in range(3)], -1)
    c *= (1.05 - .22 * smooth(230, 470, np.hypot(U - 240, V - 236)))[..., None]
    return c + (rng.normal(size=(N, N, 1)) * .012).astype(np.float32)


def warpx(x, y):
    return (fbm(x / 9 + 60, y / 9, 3) - .5) * 1.1


def car(col, h, gloss, s0, lane, body, ln, wd, z):
    i = min(int(np.searchsorted(PS, s0)), len(PS) - 4)
    tx, ty = PX[i + 3] - PX[i - 3], PY[i + 3] - PY[i - 3]
    k = np.hypot(tx, ty)
    tx, ty = tx / k, ty / k
    cx, cy = PX[i] - ty * lane, PY[i] + tx * lane
    a, b = (U - cx) * tx + (V - cy) * ty, -(U - cx) * ty + (V - cy) * tx
    box = lambda x0, hl, hw, r: np.hypot(np.maximum(np.abs(a - x0) - hl + r, 0), np.maximum(np.abs(b) - hw + r, 0)) - r
    shell, cabin, roof = box(0, ln / 2, wd / 2, 1.2), box(-.4, ln * .31, wd * .42, .9), box(-.6, ln * .18, wd * .36, .7)
    m = lambda q: np.clip(-q * S + .5, 0, 1)
    col = over(col, np.broadcast_to(rgb(body) * .95, col.shape), m(shell))
    col = over(col, np.broadcast_to(rgb('#15191D'), col.shape), m(cabin))
    col = over(col, np.broadcast_to(rgb(body), col.shape), m(roof))
    h = np.where(shell < 0, z + 1.9, h)
    h = np.where(cabin < 0, z + 1.9 + np.clip(-cabin * 1.4, 0, 1.4), h)
    return col, h, np.maximum(gloss, m(roof) * .18)


# ---------- carbon ----------
def carbon():
    # 2x2 twill: every tow runs over two and under two, one step along on each row.
    p = 11.5
    i, j = np.floor(U / p), np.floor(V / p)
    fx, fy, k = U / p - i, V / p - j, (i + j) % 4
    up = k < 2                                             # the upright tow is on top here
    along = np.where(up, (k + fy) / 2, (k - 2 + fx) / 2)
    across = np.where(up, fx, fy)
    lane = np.where(up, i, j)
    bow = np.sin(np.pi * np.clip(along, 0, 1)) ** .55
    fib = .6 * noise(np.where(up, U, V) * 1.9, np.where(up, V, U) * .05 + lane * 9) + .4 * noise(np.where(up, U, V) * 4.3, np.where(up, V, U) * .08 + lane * 5)
    # Fibres mirror light across themselves, so the two directions brighten in different places.
    t = (U * .62 + V * .78) / 512
    a1 = np.exp(-((t - .30 + (along - .5) * .20) / .30) ** 2)
    a2 = np.exp(-((t - .92 + (along - .5) * .20) / .30) ** 2)
    sheen = np.where(up, .20 + .74 * a1 + .16 * a2, .10 + .16 * a1 + .62 * a2)
    gap = (.45 + .55 * smooth(0, .12, np.minimum(across, 1 - across))) * (.45 + .55 * bow)
    b = sheen * gap * (.74 + .52 * (fib - .1))
    col = ramp(b, (0, '#06070A'), (.25, '#1D2025'), (.55, '#4B5058'), (1, '#B9C0CA'))
    # Lacquer: a soft window reflected across the top, and a darker rim.
    arc = V + (U - 200) ** 2 / 1500 - 150
    gloss = smooth(34, -34, arc) * (.10 + .10 * smooth(200, -120, V))
    col = 1 - (1 - np.clip(col, 0, 1)) * (1 - gloss[..., None] * rgb('#DDE8FF'))
    col = col * (1.06 - .42 * smooth(210, 470, np.hypot(U - 230, V - 220)))[..., None]

    # The W: cut from a red anodised plate. Brushed top, bright chamfers, and a visible thickness.
    soft = np.ones(61) / 61
    tx, ty = (np.convolve(np.pad(np.gradient(q), 30, 'edge'), soft, 'valid') for q in (PX, PY))
    m = np.hypot(tx, ty)
    under = None
    for n, side, along, w, end, q, a, joint in halves(21.5, True, 40):
        ix = np.clip((along * 2).astype(int), 0, len(PS) - 1)
        nx, ny = -(ty / m)[ix] * np.sign(side), (tx / m)[ix] * np.sign(side)
        cut = end + 2 < w - np.abs(side)                   # the square ends have their own chamfer
        dirn = 1 if n else -1
        nx, ny = np.where(cut, (tx / m)[ix] * dirn, nx), np.where(cut, (ty / m)[ix] * dirn, ny)
        face = nx * -.5 + ny * -.86
        keep = 1 if under is None else 1 - under * JOIN
        body = a.copy()
        for d in range(1, 15):
            body = np.maximum(body, shift(a, d * .10, d * .5))
        col = cast(col, body, '#000000', .95, under)
        depth = np.clip(body - a, 0, 1) * keep
        col = over(col, ramp(.62 - .5 * blur(1 - a, 2), (0, '#2C0206'), (1, '#8E0C16')), depth)
        # Brushed along its length: the top flares where the brushing turns square to the light.
        ang = np.arctan2(ty, tx)[ix]
        flare = np.abs(np.cos(ang - 2.45)) ** 5
        brush = noise(side * 3.4 + 40, along * .035) * .6 + noise(side * 7 + 9, along * .06) * .4
        top = ramp(.30 + .46 * flare + .20 * (brush - .5) - .10 * side / w, (0, '#7A0710'), (.35, '#C4101C'), (.65, '#F0353A'), (1, '#FFA79A'))
        cham = ramp((face + 1) / 2, (0, '#4A0308'), (.35, '#8C0A14'), (.6, '#E8343A'), (.82, '#FFB9AC'), (1, '#FFF1EA'))
        c = np.clip(np.minimum(w * .30, 5.2), 1.5, 9)
        top = over(top, cham, np.clip((c - q) * S + .5, 0, 1))
        top = shade(top, np.exp(-((q - c) / .55) ** 2) * .28, '#3A0206')
        col = over(col, top, a)
        under = a
    return col


if __name__ == '__main__':
    made = {'leather': leather, 'wool': wool, 'chrome': chrome, 'road': road, 'carbon': carbon}
    for name in sys.argv[2:] or made:
        save(made[name](), f'{sys.argv[1]}/{name}.png')
