# Draws the SideMic icon family on a 24 x 24 grid: python3 Tools/make-icons.py
import json, math, pathlib

OUT = pathlib.Path(__file__).resolve().parent.parent / "App/Resources/Assets.xcassets"
STEPS = 24


def arc(cx, cy, r, start, end):
    return [(cx + r * math.cos(math.radians(start + (end - start) * i / STEPS)),
             cy + r * math.sin(math.radians(start + (end - start) * i / STEPS))) for i in range(STEPS + 1)]


def box(x, y, w, h, r):
    return (arc(x + w - r, y + r, r, -90, 0) + arc(x + w - r, y + h - r, r, 0, 90)
            + arc(x + r, y + h - r, r, 90, 180) + arc(x + r, y + r, r, 180, 270))


def circle(cx, cy, r):
    return arc(cx, cy, r, 0, 360)[:-1]


def capsule(x1, y1, x2, y2, width):
    a = math.degrees(math.atan2(y2 - y1, x2 - x1))
    return arc(x2, y2, width / 2, a - 90, a + 90) + arc(x1, y1, width / 2, a + 90, a + 270)


def clip(poly, keep):
    """Keeps the part of a polygon where keep(point) >= 0."""
    result = []
    for p, q in zip(poly, poly[1:] + poly[:1]):
        a, b = keep(p), keep(q)
        if a >= 0:
            result.append(p)
        if (a >= 0) != (b >= 0):
            t = a / (a - b)
            result.append((p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t))
    return result


def path(*rings):
    return " ".join("M" + " L".join(f"{x:.2f} {y:.2f}" for x, y in ring) + " Z" for ring in rings if ring)


# The app icon's Frame mic: a wide mic body held on both sides inside a solid frame.
frame = [box(2, 2, 20, 20, 5.2), box(4.3, 4.3, 15.4, 15.4, 2.9)]
holders = [[box(3.5, 11, 4, 2, 0.1)], [box(16.5, 11, 4, 2, 0.1)]]
body = [box(6.5, 7.2, 11, 9.6, 3.1), box(9, 9.7, 6, 1.5, 0.75), box(9, 12.8, 6, 1.5, 0.75)]
mic = [frame, *holders, body]


def slashed(parts):
    """Cuts a diagonal channel through the icon and lays a capsule in it."""
    side = lambda p: ((p[0] - 12) - (p[1] - 12)) / math.sqrt(2)
    cut = []
    for rings in parts:
        for sign in (1, -1):
            cut.append([clip(ring, lambda p: sign * side(p) - 2.1) for ring in rings])
    return cut + [[capsule(3.5, 3.5, 20.5, 20.5, 2.2)]]


def link_half(direction):
    """Half of a chain link: a thick U on the diagonal, opening toward the centre."""
    outer, inner, near, far = 4.6, 1.9, 2.0, 6.6
    ring = ([(near, -outer)] + arc(far, 0, outer, -90, 90) + [(near, outer), (near, inner)]
            + arc(far, 0, inner, 90, -90) + [(near, -inner)])
    c = math.sqrt(0.5) * direction
    return [(12 + x * c + y * c, 12 - x * c + y * c) for x, y in ring]


icons = {
    "mic": mic,
    "mic-muted": slashed(mic),
    "mac": [[box(2, 3.5, 20, 13.5, 2.5), circle(12, 6.4, 1.15)], [box(10.5, 16.5, 3, 4, 0.2)],
            [box(7, 19.5, 10, 2.5, 1.25)]],
    "stop": [[box(4.5, 4.5, 15, 15, 4)]],
    "unpaired": [[link_half(1)], [link_half(-1)]],
}

for name, parts in icons.items():
    folder = OUT / f"{name}.imageset"
    folder.mkdir(exist_ok=True)
    # Holes are punched with even-odd filling, separate parts may overlap.
    paths = "".join(f'<path fill-rule="evenodd" d="{path(*rings)}"/>' for rings in parts if path(*rings))
    (folder / f"{name}.svg").write_text(
        f'<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">{paths}</svg>\n')
    (folder / "Contents.json").write_text(json.dumps({
        "images": [{"filename": f"{name}.svg", "idiom": "universal"}],
        "info": {"author": "xcode", "version": 1},
        "properties": {"preserves-vector-representation": True, "template-rendering-intent": "template"},
    }, indent=2) + "\n")
