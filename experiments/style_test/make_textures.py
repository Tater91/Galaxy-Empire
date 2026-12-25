"""Draws this test's own textures: metal hull panels and a leaf cluster. Original, no outside files.
Usage: python3 make_textures.py"""
import pathlib
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = pathlib.Path(__file__).parent / "assets"
OUT.mkdir(exist_ok=True)
N = 1024
rng = np.random.default_rng(11)


def noise(power):
    """Smooth noise from 0 to 1 that repeats at the edges."""
    f = np.fft.fftfreq(N) * N
    r = np.hypot(*np.meshgrid(f, f))
    r[0, 0] = 1
    n = np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) / r ** power).real
    order = np.argsort(np.argsort(n[::4, ::4], axis=None)).reshape(N // 4, N // 4) / (N / 4) ** 2
    return np.asarray(Image.fromarray((order * 255).astype(np.uint8)).resize((N, N), Image.BICUBIC), float) / 255


def split(x, y, w, h, out, depth=0):
    """Cuts a square into panels of different sizes."""
    if depth > 1 and (max(w, h) <= 256 or (rng.random() < 0.35 and max(w, h) <= 512)):
        out.append((x, y, w, h))
    elif w > h or (w == h and rng.random() < 0.5):
        cut = w // 2 if w <= 256 or rng.random() < 0.6 else w // 4
        split(x, y, cut, h, out, depth + 1)
        split(x + cut, y, w - cut, h, out, depth + 1)
    else:
        cut = h // 2 if h <= 256 or rng.random() < 0.6 else h // 4
        split(x, y, w, cut, out, depth + 1)
        split(x, y + cut, w, h - cut, out, depth + 1)


def hull():
    panels = []
    split(0, 0, N, N, panels)
    height = np.zeros((N, N))
    tone = np.zeros((N, N))
    seam = np.ones((N, N))
    yy, xx = np.mgrid[0:N, 0:N]
    for number, (x, y, w, h) in enumerate(panels):
        px, py = xx[y:y + h, x:x + w] - x, yy[y:y + h, x:x + w] - y
        edge = np.minimum(np.minimum(px, w - 1 - px), np.minimum(py, h - 1 - py)).astype(float)
        lift = np.clip((edge - 3) / 5, 0, 1)
        kind = rng.random()
        if kind < 0.22 and min(w, h) >= 128:  # vent slats
            inside = np.clip((edge - 26) / 3, 0, 1)
            along = py if h <= w else px
            lift = lift - inside * (0.45 + 0.55 * (np.abs((along % 24) - 12) / 12))
        elif kind < 0.55 and min(w, h) >= 128:  # a plate set into the panel
            lift = lift - 0.4 * np.clip((edge - 24) / 5, 0, 1)
        for bx in (15, w - 16):  # bolts
            for by in (15, h - 16):
                d = np.hypot(px - bx, py - by)
                lift = lift + 0.45 * np.clip((6 - d) / 2, 0, 1)
        height[y:y + h, x:x + w] = lift
        tone[y:y + h, x:x + w] = rng.random()
        seam[y:y + h, x:x + w] = np.clip((edge + 1) / 7, 0, 1)
    dents = noise(1.6)
    height = height + dents * 0.12
    dx = np.roll(height, -1, 1) - np.roll(height, 1, 1)
    dy = np.roll(height, -1, 0) - np.roll(height, 1, 0)
    normal = np.dstack([-dx * 2.2, dy * 2.2, np.ones((N, N))])
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)
    Image.fromarray(((normal * 0.5 + 0.5) * 255).astype(np.uint8)).save(OUT / "hull_normal.png")
    fine, broad = noise(0.7), noise(1.5)
    wear = np.clip(fine * 0.5 + broad * 0.6 + (1 - seam) * 0.35, 0, 1)
    Image.fromarray((np.dstack([seam, wear, tone]) * 255).astype(np.uint8)).save(OUT / "hull_mask.png")


def leaves():
    big = 1024
    picture = Image.new("RGBA", (big, big), (60, 92, 52, 0))
    draw = ImageDraw.Draw(picture)
    for i in range(230):
        angle = rng.random() * 2 * np.pi
        far = np.sqrt(rng.random()) * big * 0.37
        cx, cy = big / 2 + np.cos(angle) * far, big / 2 + np.sin(angle) * far
        turn, long = angle + rng.normal(0, 0.7), rng.uniform(70, 120)
        t = np.linspace(0, 1, 9)
        half = np.sin(t * np.pi) ** 0.8 * long * 0.2
        ax, ay = np.cos(turn), np.sin(turn)
        points = [(cx + ax * (s - 0.5) * long - ay * o, cy + ay * (s - 0.5) * long + ax * o) for s, o in list(zip(t, half)) + list(zip(t[::-1], -half[::-1]))]
        light = 0.45 + 0.55 * i / 230 + rng.normal(0, 0.05)
        draw.polygon(points, fill=(int(105 * light), int(150 * light), int(88 * light), 255))
        draw.line([(cx - ax * long * 0.4, cy - ay * long * 0.4), (cx + ax * long * 0.4, cy + ay * long * 0.4)], fill=(int(140 * light), int(185 * light), int(120 * light), 255), width=3)
    picture.resize((512, 512), Image.LANCZOS).save(OUT / "leaves.png")


hull()
leaves()
