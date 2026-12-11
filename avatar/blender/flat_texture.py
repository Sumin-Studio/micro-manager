"""Image steps for turning a soft, painted texture into big flat regions of a short palette.

Plain numpy on whole images, so it runs inside Blender. Images here are (rows, columns)
arrays in Blender's order: the first row is the bottom of the picture. A label image holds,
for each texel, the index of its colour in the palette. EMPTY marks a texel no facet covers
(the gaps between the UV islands), UNKNOWN one whose colour is to be filled in from round it.

make_cat_real.py uses these for the cat's texture (see `flat_texture` there).
"""

import numpy as np

EMPTY, UNKNOWN = -1, -2


def rasterise(uv_tris, size):
    """Which triangle covers each texel, and where in it.

    uv_tris: (n, 3, 2) UV corners, 0 to 1. Returns `tri`, (size, size) int32, the index of
    the triangle whose surface the texel's middle is on (-1 for none), and `bary`,
    (size, size, 3) float32, the texel's weights on that triangle's three corners."""
    tri = np.full((size, size), -1, np.int32)
    bary = np.zeros((size, size, 3), np.float32)
    corners = np.asarray(uv_tris, dtype=np.float64) * size - 0.5   # texel middles on whole numbers
    for i, (a, b, c) in enumerate(corners):
        lo = np.clip(np.floor(np.minimum(np.minimum(a, b), c)).astype(int), 0, size - 1)
        hi = np.clip(np.ceil(np.maximum(np.maximum(a, b), c)).astype(int), 0, size - 1)
        x, y = np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1))
        e1, e2 = b - a, c - a
        den = e1[0] * e2[1] - e2[0] * e1[1]
        if abs(den) < 1e-12:
            continue
        px, py = x - a[0], y - a[1]
        w1 = (px * e2[1] - e2[0] * py) / den
        w2 = (e1[0] * py - px * e1[1]) / den
        w0 = 1 - w1 - w2
        inside = (w0 >= -1e-6) & (w1 >= -1e-6) & (w2 >= -1e-6)
        if inside.any():
            tri[y[inside], x[inside]] = i
            bary[y[inside], x[inside]] = np.stack([w0[inside], w1[inside], w2[inside]], -1)
    return tri, bary


def shifted(a, dy, dx, fill=0):
    """`a` moved by (dy, dx): out[y, x] = a[y - dy, x - dx], with `fill` coming in at the edge."""
    out = np.full_like(a, fill)
    h, w = a.shape[:2]
    out[max(dy, 0):h + min(dy, 0), max(dx, 0):w + min(dx, 0)] = a[max(-dy, 0):h + min(-dy, 0),
                                                                  max(-dx, 0):w + min(-dx, 0)]
    return out


NEIGHBOURS = [(0, 1), (1, 0), (0, -1), (-1, 0), (1, 1), (-1, -1), (1, -1), (-1, 1)]


def grow(values, known, where=None, steps=None):
    """Fills texels that are not `known` from the known ones round them, a ring at a time,
    until all of `where` (everything, if None) is filled or `steps` rings are done. Each new
    texel takes the value of a known neighbour; the order neighbours are tried in turns
    each ring, so nothing grows further one way than another."""
    values, known = values.copy(), known.copy()
    todo = ~known if where is None else (where & ~known)
    ring = 0
    while todo.any() and (steps is None or ring < steps):
        order = NEIGHBOURS[ring % 4:4] + NEIGHBOURS[:ring % 4] + NEIGHBOURS[4:]
        new = np.zeros_like(known)
        for dy, dx in order:
            take = todo & ~new & shifted(known, dy, dx, False)
            if take.any():
                values[take] = shifted(values, dy, dx)[take]
                new |= take
        if not new.any():
            break
        known |= new
        todo &= ~new
        ring += 1
    return values, known


def resize(image, size):
    """Bilinear resize of an (h, w, c) float image to (size, size, c)."""
    h, w = image.shape[:2]

    def axis(n, to):
        at = (np.arange(to) + 0.5) * n / to - 0.5
        low = np.floor(at)
        frac = (at - low).astype(np.float32)
        low = low.astype(int)
        return np.clip(low, 0, n - 1), np.clip(low + 1, 0, n - 1), frac

    y0, y1, fy = axis(h, size)
    x0, x1, fx = axis(w, size)
    fx = fx[None, :, None]
    top = image[y0][:, x0] * (1 - fx) + image[y0][:, x1] * fx
    bottom = image[y1][:, x0] * (1 - fx) + image[y1][:, x1] * fx
    return top * (1 - fy[:, None, None]) + bottom * fy[:, None, None]


def box_sum(a, r):
    """The sum of `a` over the (2r + 1) square round each texel; outside the image is 0."""
    p = np.pad(a, ((r + 1, r), (r + 1, r))).cumsum(0).cumsum(1)
    n = 2 * r + 1
    return p[n:, n:] - p[:-n, n:] - p[n:, :-n] + p[:-n, :-n]


def majority(labels, count, r, where):
    """Each texel of `where` takes the label most of the square round it has, counting only
    texels of `where`. A texel keeps its own label on a tie. Smooths the edges between
    regions and takes in specks smaller than about the square."""
    best = np.full(labels.shape, -1.0, np.float32)
    out = labels.copy()
    for k in range(count):
        mine = (labels == k) & where
        if not mine.any():
            continue
        votes = box_sum(mine.astype(np.float32), r) + 0.5 * mine
        better = where & (votes > best)
        out[better] = k
        best = np.maximum(best, np.where(where, votes, -1))
    return out


def regions(labels, where):
    """Splits `where` into regions of one label (texels touching side to side). Returns a
    region number per texel (-1 outside `where`) and each region's size in texels."""
    h, w = labels.shape
    parent = []

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    rows = []
    for y in range(h):
        key = np.where(where[y], labels[y].astype(np.int64), -(10 ** 6))
        cuts = np.flatnonzero(np.diff(key)) + 1
        starts = np.concatenate([[0], cuts])
        ends = np.concatenate([cuts, [w]])
        runs = []
        for s, e in zip(starts.tolist(), ends.tolist()):
            if key[s] == -(10 ** 6):
                continue
            parent.append(len(parent))
            runs.append((s, e, int(key[s]), len(parent) - 1))
        if rows:
            above, j = rows[-1], 0
            for s, e, k, me in runs:
                while j < len(above) and above[j][1] <= s:
                    j += 1
                t = j
                while t < len(above) and above[t][0] < e:
                    if above[t][2] == k:
                        a, b = find(me), find(above[t][3])
                        if a != b:
                            parent[max(a, b)] = min(a, b)
                    t += 1
        rows.append(runs)
    roots = np.array([find(i) for i in range(len(parent))], dtype=np.int64)
    _, number = np.unique(roots, return_inverse=True)
    out = np.full((h, w), -1, np.int64)
    for y, runs in enumerate(rows):
        for s, e, _, i in runs:
            out[y, s:e] = number[i]
    sizes = np.bincount(out[out >= 0])
    return out, sizes


def drop_specks(labels, where, smallest, keep=()):
    """Regions smaller than `smallest` texels are filled from the regions round them, except
    regions of the labels in `keep` (small on purpose, like buttons)."""
    found, sizes = regions(labels, where)
    small = where & (found >= 0) & (sizes[np.maximum(found, 0)] < smallest) & ~np.isin(labels, list(keep))
    filled, _ = grow(labels, where & ~small, where=where)
    return filled, len(np.unique(found[small]))
