import math
import os
import sys

from PIL import Image, ImageDraw

SEGMENTS = 36
GREY = (163 / 255, 162 / 255, 165 / 255)


class Mesh:
    def __init__(self):
        self.v = []
        self.vt = []
        self.vn = []
        self.groups = []

    def group(self, name, material):
        self.groups.append((name, material, []))

    def face(self, verts):
        self.groups[-1][2].append(verts)

    def add_v(self, p):
        self.v.append(p)
        return len(self.v)

    def add_vt(self, uv):
        self.vt.append(uv)
        return len(self.vt)

    def add_vn(self, n):
        self.vn.append(n)
        return len(self.vn)


def box(m, name, center, size):
    m.group(name, "Grey")
    cx, cy, cz = center
    hx, hy, hz = size[0] / 2, size[1] / 2, size[2] / 2
    faces = [
        ((0, 0, 1), [(-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)]),
        ((0, 0, -1), [(1, -1, -1), (-1, -1, -1), (-1, 1, -1), (1, 1, -1)]),
        ((1, 0, 0), [(1, -1, 1), (1, -1, -1), (1, 1, -1), (1, 1, 1)]),
        ((-1, 0, 0), [(-1, -1, -1), (-1, -1, 1), (-1, 1, 1), (-1, 1, -1)]),
        ((0, 1, 0), [(-1, 1, 1), (1, 1, 1), (1, 1, -1), (-1, 1, -1)]),
        ((0, -1, 0), [(-1, -1, -1), (1, -1, -1), (1, -1, 1), (-1, -1, 1)]),
    ]
    uvs = [(0, 0), (1, 0), (1, 1), (0, 1)]
    for normal, corners in faces:
        n = m.add_vn(normal)
        idx = []
        for (sx, sy, sz), uv in zip(corners, uvs):
            vi = m.add_v((cx + sx * hx, cy + sy * hy, cz + sz * hz))
            ti = m.add_vt(uv)
            idx.append((vi, ti, n))
        m.face(idx)


def head(m, center, diameter, height):
    m.group("Head", "Grey")
    cx, cy, cz = center
    r = diameter / 2
    cap = min(height * 0.22, r)
    body = height - cap * 2
    cap_scale = cap / r

    rings = []
    for i in range(SEGMENTS // 2 + 1):
        phi = math.pi / 2 - math.pi * i / (SEGMENTS // 2)
        y = math.sin(phi) * r * cap_scale
        rr = math.cos(phi) * r
        if phi >= 0:
            y += body / 2
        else:
            y -= body / 2
        ny = math.sin(phi) / cap_scale
        nr = math.cos(phi)
        rings.append((y, rr, ny, nr))
        if abs(phi) < 1e-9:
            rings.append((y - body, rr, 0.0, 1.0))

    grid = []
    for ri, (y, rr, ny, nr) in enumerate(rings):
        row = []
        for s in range(SEGMENTS + 1):
            theta = 2 * math.pi * s / SEGMENTS
            x = math.sin(theta) * rr
            z = math.cos(theta) * rr
            length = math.sqrt((math.sin(theta) * nr) ** 2 + ny ** 2 + (math.cos(theta) * nr) ** 2) or 1
            vi = m.add_v((cx + x, cy + y, cz + z))
            ti = m.add_vt((s / SEGMENTS, 1 - ri / (len(rings) - 1)))
            ni = m.add_vn((math.sin(theta) * nr / length, ny / length, math.cos(theta) * nr / length))
            row.append((vi, ti, ni))
        grid.append(row)

    for a in range(len(grid) - 1):
        for s in range(SEGMENTS):
            p1, p2 = grid[a][s], grid[a][s + 1]
            p3, p4 = grid[a + 1][s + 1], grid[a + 1][s]
            m.face([p1, p4, p3, p2])

    m.group("Face", "Face")
    fr = r + 0.012
    span = diameter / fr
    columns = 24
    cols = []
    for i in range(columns + 1):
        u = i / columns
        ang = span / 2 - span * u
        x, z = math.sin(ang), -math.cos(ang)
        n = m.add_vn((x, 0, z))
        top = (m.add_v((cx + x * fr, cy + height / 2, cz + z * fr)), m.add_vt((u, 1)), n)
        bottom = (m.add_v((cx + x * fr, cy - height / 2, cz + z * fr)), m.add_vt((u, 0)), n)
        cols.append((top, bottom))
    for i in range(columns):
        (ta, ba), (tb, bb) = cols[i], cols[i + 1]
        m.face([ta, ba, bb, tb])


def smile_points(count=48):
    cx, top, depth, half = 359, 438, 122, 131
    pts = []
    for i in range(count + 1):
        t = -1 + 2 * i / count
        y = top + depth * max(0.0, 1 - abs(t) ** 1.7) ** (1 / 1.7)
        pts.append((cx + t * half, y))
    return pts


def face_png(path):
    side = 512
    k = side / 720
    img = Image.new("RGBA", (side * 2, side * 2), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    s2 = k * 2
    d.ellipse((272 * s2, 160 * s2, 320 * s2, 258 * s2), fill=(0, 0, 0, 255))
    d.ellipse((398 * s2, 160 * s2, 444 * s2, 258 * s2), fill=(0, 0, 0, 255))
    pts = [(x * s2, y * s2) for x, y in smile_points()]
    w = 20 * s2
    d.line(pts, fill=(0, 0, 0, 255), width=int(w), joint="curve")
    for x, y in (pts[0], pts[-1]):
        d.ellipse((x - w / 2, y - w / 2, x + w / 2, y + w / 2), fill=(0, 0, 0, 255))
    img.resize((side, side), Image.LANCZOS).save(path)


def main(out_dir):
    os.makedirs(out_dir, exist_ok=True)
    m = Mesh()
    box(m, "Torso", (0, 3, 0), (2, 2, 1))
    box(m, "Left_Arm", (-1.5, 3, 0), (1, 2, 1))
    box(m, "Right_Arm", (1.5, 3, 0), (1, 2, 1))
    box(m, "Left_Leg", (-0.5, 1, 0), (1, 2, 1))
    box(m, "Right_Leg", (0.5, 1, 0), (1, 2, 1))
    head(m, (0, 4.6, 0), 1.25, 1.25)

    with open(os.path.join(out_dir, "iblox_dummy.obj"), "w", encoding="utf-8") as f:
        f.write("mtllib iblox_dummy.mtl\n")
        for p in m.v:
            f.write("v %.5f %.5f %.5f\n" % p)
        for t in m.vt:
            f.write("vt %.5f %.5f\n" % t)
        for n in m.vn:
            f.write("vn %.5f %.5f %.5f\n" % n)
        for name, material, faces in m.groups:
            f.write("o %s\nusemtl %s\ns off\n" % (name, material))
            for verts in faces:
                f.write("f " + " ".join("%d/%d/%d" % v for v in verts) + "\n")

    with open(os.path.join(out_dir, "iblox_dummy.mtl"), "w", encoding="utf-8") as f:
        f.write("newmtl Grey\nKd %.4f %.4f %.4f\nKs 0.08 0.08 0.08\nNs 20\nd 1\nillum 2\n\n" % GREY)
        f.write("newmtl Face\nKd 1 1 1\nmap_Kd face.png\nmap_d face.png\nd 1\nillum 1\n")

    face_png(os.path.join(out_dir, "face.png"))
    print("vertices:", len(m.v), "faces:", sum(len(g[2]) for g in m.groups))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "blender")
